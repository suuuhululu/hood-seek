# vision-node (Pi 5)

카메라 프레임에서 사람·반려동물 후보를 찾아 SafetyCore(Pi 4)로 `vision` 메시지를 보내는 C++17 노드다. **관측만 보고한다.** 재실·고양이 잠금 판정, 디바운스, 점수 기준(`P_person_score`·`P_cat_score`·`P_cat_overlap`·`P_cat_hits`)은 모두 SafetyCore가 `profiles/default.json` 값으로 한다 (`src/vision.hpp` 13-14행, 설계서 §3.4).

- 계약: [`contracts/vision.schema.json`](../contracts/vision.schema.json), [`contracts/README.md`](../contracts/README.md)
- 모델 학습·변환·Pi 5에 넣기·되돌리기: [`tools/train/README.md`](tools/train/README.md)
- 측정 절차와 기대 해시: [`inbox/김병직/2026-10-22-q8-run-sheet.md`](../inbox/김병직/2026-10-22-q8-run-sheet.md)

## 파일

| 경로 | 하는 일 |
|---|---|
| `src/main.cpp` | 명령행, 입력 모드 3가지, 멈춤 감시, 메인 루프 |
| `src/vision.{hpp,cpp}` | Config·ROI 읽기와 검사, 후처리(점수 하한·클래스별 NMS), ROI 겹침, `vision` 메시지 만들기 |
| `src/link.{hpp,cpp}` | SafetyCore TCP 클라이언트 (hello·seq·재접속) |
| `src/ecoai_detector.{hpp,cpp}` | ECO.AI 추론 래퍼 (TFLite, cpu/gpu). `-DHOODSEEK_ECOAI=ON`일 때만 빌드 |
| `src/v4l2_camera.{hpp,cpp}` | V4L2 mmap YUYV 읽기, 가장 새 프레임만 씀, 180° 회전 |
| `src/latest_frame.hpp` | 카메라 읽기 스레드 → 추론 루프. 가장 새 프레임 한 장만 넘긴다(쌓지 않음) |
| `src/preview.{hpp,cpp}` | 카메라 카드 영상: 127.0.0.1 HTTP MJPEG (`--preview-port`일 때만) |
| `config/roi.json` | 시연 박스 범위 다각형(#159, 10/26 — 그 전은 조리면 LED 판 + 한 칸). 기기 사본의 정본 |
| `tests/` | `vision_tests.cpp`(단위), `preview_tests.cpp`(영상 루프백), `cli_test.py`(프로세스·TCP), `detection_table_test.py`, `scene_stats_test.py` |
| `tools/roi_click.py` | 화면을 찍어 `roi.json`을 만든다 (`--points`로 숫자 입력도 됨) |
| `tools/live_view.py` | PC 카메라 또는 Pi 5 영상을 ROI와 함께 본다 |
| `tools/measure.sh`, `tools/detection_table.py` | #49·Q8 측정과 표 만들기 |
| `tools/scene_check.sh`, `tools/scene_stats.py` | #215 현장 점검. 서비스 인자 그대로 N장 기록(사진 없음) → 빈 장면 사람 점수·인형 hit·조리 자리 사람 끊김(`person`)을 Core 판정값으로 셈 |
| `tools/train/` | YOLOX-S 미세조정·변환 파이프라인 |

## 동작

1. 카메라를 먼저 연다. 640×480 YUYV만 받는다(MJPEG 미지원). 버퍼 4개를 돌리며 읽을 때마다 쌓인 옛 프레임은 버리고 가장 새 프레임만 쓴다. 추론이 약 290 ms라 그대로 두면 1.4 s 지난 프레임을 보게 되었기 때문이다 (`src/v4l2_camera.cpp` 129-138행). 카메라는 별도 스레드가 자기 속도로 계속 읽고(카메라 카드 영상용), 추론은 그중 가장 새 프레임만 가져간다(`src/latest_frame.hpp`). 읽기가 실패하면 예전처럼 `camera read failed`로 끝나고 systemd가 다시 띄운다.
2. 카메라가 정한 크기가 ROI의 `frame_w`·`frame_h`와 다르거나, ROI `rotate`가 `--rotate`와 다르면 **시작을 거부한다** (`src/main.cpp`).
3. 모델 입력 하나(NHWC/NCHW, FLOAT32·UINT8·INT8), 출력은 이름으로 `boxes`·`scores`·`class_idx`를 요구한다 (`src/ecoai_detector.cpp`). 전처리는 BGR→RGB, letterbox, /255.
4. 후처리: 점수 0.10 미만 버림 → 원래 좌표로 되돌림 → 클래스별 NMS(IoU 0.45), 최대 300개.
5. 사람(COCO 0)과 반려동물(COCO 15 cat·16 dog — 인형이 dog로 잡혀서 함께 둠)에서 각각 가장 높은 후보 하나씩을 보낸다. 반려동물 후보에는 `roi_overlap`(상자와 ROI 다각형의 겹친 넓이 ÷ 상자 넓이)을 붙인다.

기본 Config (`src/vision.hpp` 15-24행). `--config` 파일로 바꿀 수 있지만 저장소와 기기에는 따로 두지 않는다.

| 키 | 기본 | 규칙 |
|---|---|---|
| `detection_floor` | 0.10 | (0, 0.10] — 낮추기만 된다 |
| `nms_iou` | 0.45 | [0, 1] |
| `watch_classes` | 0, 15, 16, 77 | COCO id 0..79 |
| `cat_classes` | 15, 16 | 같음 |
| `resize_mode` | letterbox | |

모르는 키는 거부한다.

### SafetyCore로 보내는 것

- 봉투 `{"v":1,"type":"vision","src":"vision","seq","t_ms","p"}`, 한 줄 4096바이트 이하.
- 연결마다 `hello`(seq 0, `node:"vision-node"`)를 먼저 보내고 seq는 1부터 다시 센다.
- 추론 한 번에 메시지 하나(약 3 Hz, `contracts/README.md`).
- 끊기면 1 s에 한 번 다시 붙는다. 연결 대기 300 ms, 보내기 대기 200 ms, `TCP_USER_TIMEOUT` 2 s. **끊긴 동안 만든 메시지는 쌓지 않고 버린다.**
- SafetyCore가 보내는 `state` 줄은 읽고 버린다.
- 이 노드가 죽거나 2 s 넘게 안 보내면 SafetyCore가 vision을 만료시켜 presence를 unknown으로 둔다(불변식 ③, 설계서 §2.4).

### 카메라 카드 영상 (UI 설계 v1 §3.2)

Pi 5 앱의 카메라 카드에 vision-node가 이미 읽은 프레임을 보여 준다. 카메라는 한 프로그램만 열 수 있어 앱이 따로 열 수 없기 때문이다. **표시 전용이다.** SafetyCore로 가지 않고 판정에 쓰지 않으며, 저장하지 않는다.

- 켜기: `--preview-port 7431`(카메라 모드만, 1024..65535). 기기에서는 env 파일의 `PREVIEW_ARGS`. 없으면 꺼짐. 포트 값이 틀려도 영상만 꺼진다.
- **배포 순서: 바이너리 → 유닛(`$PREVIEW_ARGS`가 있는 새 유닛) → env의 `PREVIEW_ARGS` 줄.** 이 옵션을 모르는 옛 바이너리는 시작을 거부하고, systemd가 1 s마다 다시 띄우는 동안 presence가 unknown으로 남는다. **되돌릴 때는 거꾸로** env 줄을 먼저 지우고 옛 바이너리로 바꾼다. 명령과 단계별 확인은 [`deploy/README.md` 「vision-node 카메라 카드 영상 켜기」](../deploy/README.md#vision-node-카메라-카드-영상-켜기-144).
- 주소: `http://127.0.0.1:7431/` — 루프백에만 열린다. 경로·요청 내용은 보지 않는다. 동시에 2개까지.
- 응답: `HTTP/1.0 200 OK`, `Content-Type: multipart/x-mixed-replace; boundary=hoodseekframe`. 이어서 프레임마다
  `--hoodseekframe\r\nContent-Type: image/jpeg\r\nContent-Length: N\r\n\r\n` + JPEG N바이트 + `\r\n`.
- 프레임: 480×360 JPEG(품질 70, 640×480 카메라 프레임을 가로세로 3/4로 줄임 — 화질보다 반응성), **카메라 프레임을 60 ms에 한 장까지(최대 약 16 FPS, 30 fps 카메라에서는 한 장 걸러 15 FPS)**. 추론 속도와 상관없다. 카메라 읽기 스레드는 받는 쪽이 있을 때만 프레임을 복사하고, 인코딩·전송은 별도 스레드가 한다. 200 ms 안에 못 받는 쪽은 끊는다.
- 지연: 읽은 프레임을 추론을 기다리지 않고 넘기고, 전송 스레드는 eventfd로 바로 깨어난다(#148). 상한 16 FPS는 같은 Pi 5에서 도는 추론과 앱 디코딩의 CPU를 아끼려는 것이다.
- 화면 시각은 앱이 프레임을 받은 시각으로 쓴다(왼쪽 위 「● 실시간 HH:MM:SS」, #151). 2 s 동안 프레임이 없으면 앱이 「영상 일시 중지」를 덮는다(UI 설계 §3.2).
- JPEG는 기기 이미지의 `libturbojpeg.so.0`을 실행 중에 불러 만든다(SDK에 헤더가 없음). 라이브러리가 없거나 포트를 못 열면 stderr에 `preview off`를 남기고 **영상만 끄고 판정은 계속한다.** PC 빌드는 OpenCV imgcodecs를 쓴다.

### 카메라 관측 설정 (전시 조명 대응, 기본 꺼짐)

후드 카메라 화면은 대부분이 어두운 쿡탑 유리라 카메라 자동 노출이 밝게 잡히고, ROI 위쪽 바닥 띠가 하얗게 날아간다. 가까이 선 사람은 그 띠에 다리만 걸리므로, 밝은 바지는 바닥과 함께 사라진다. 뒤 조명(역광)이 없어도 같다 [실측 2026-12-03, 아래 표]. 판정 기준이 아니라 영상 쪽을 고친다. 옵션을 주지 않으면 노드는 카메라 설정을 건드리지 않고 추론도 한 번만 한다. 다만 사다리를 쓰던 카메라는 옵션을 빼도 수동 노출로 남으므로 아래 「끄거나 되돌릴 때」를 따른다. 판정 · 누적은 여전히 SafetyCore에만 있다.

- `--exposure-steps 156,78,39`: 노출 사다리. 0단은 카메라 자동 노출, 그 뒤는 적은 순서의 수동 노출 시간(긴 것부터). ROI 위쪽 바닥 띠(`roi.json`의 가장 높은 점 위 줄, 시작 기록 `floor_rows`)에서 밝기 250 이상인 화소가 `exposure_clip_share`(기본 0.40)를 넘으면 한 단 어둡게, 띠 평균 밝기가 `exposure_dark_mean`(기본 90) 아래면 한 단 밝게 옮긴다. `exposure_hold_frames`(기본 5)장 연속 같은 판단일 때만 옮긴다. 세 값은 `--config`로 바꾼다. `--roi`가 필요하다.
  - 카메라 설정만 바꾼다. 감지 결과와 점수는 보지 않는다. 옮길 때마다 `event=exposure` 기록과 stderr 한 줄을 남기고, 프레임 기록에는 `strip`(`clipped` · `mean` · `position`)이 붙는다.
  - 시작할 때 카메라를 자동 노출로 되돌린 뒤 출발한다(카메라는 프로세스가 끝나도 마지막 설정을 기억한다). 카메라에 노출 제어가 없거나 거부하면 사다리만 꺼지고 계속 돈다(`camera_set_refused`).
  - LifeCam HD-3000은 39 · 78 · 156 같은 단계만 제대로 먹는다. 110을 주면 거부 없이 받지만 156보다 밝게 찍힌다 [실측 2026-12-03]. 단계 값만 적는다.
- `--top-rows 240`: 프레임 위쪽 N줄만 한 번 더 추론해 사람 후보만 합친다. 발이 박스에 가려 다리 토막만 보이는 경우를 돕는다. 자른 영역이 (0, 0)에서 시작해 상자 좌표는 프레임 좌표 그대로이고, 반려동물 후보는 전체 프레임에서만 본다. 추론이 두 번이라 한 장당 약 0.30 s → 0.55 s가 된다 [실측 2026-12-03].
- `--camera-set key=정수[,key=정수]`: 카메라 제어값을 적은 순서대로 넣는다. 카메라가 모르는 key · 범위 밖 값 · 드라이버 거부는 그 항목만 건너뛰고 계속 돈다(stderr `camera control skipped`와 시작 기록 `camera_set_refused`). 측정용이다.
- 시작 기록(`event=start`)의 `camera_controls`에 카메라가 가진 제어값이 `key: [값, 최소, 최대]`로 나온다. Pi 5에 `v4l2-ctl`이 없어 이것으로 본다. key는 `v4l2-ctl` 이름과 같다(`Backlight Compensation` → `backlight_compensation`).
- 기기에서는 env 파일의 `CAMERA_ARGS`.

**끄거나 되돌릴 때** (#251 리뷰, 임재범 2026-12-07). 카메라는 프로세스가 끝나도 마지막 설정을 기억하고, 자동 노출로 되돌리는 코드는 `--exposure-steps`가 있을 때만 돈다 [문서 `src/main.cpp`의 `set_exposure(0)` 호출]. 그래서 사다리가 39나 78에 머문 상태에서 `CAMERA_ARGS` 줄만 지우고 재시작하면 카메라는 그 수동 노출 그대로 찍고 위쪽 추가 추론도 꺼진다. 이 상태는 아래 실측의 어느 조합과도 다르다. 12/2에 노출만 39로 고정한 기록은 0/80이었다(박스 위치 미확인, 아래 「같이 재서 버린 것」).

1. env의 `CAMERA_ARGS` 줄을 `CAMERA_ARGS=--camera-set auto_exposure=3`으로 바꾸고 `systemctl restart hoodseek-vision-node`. `3`은 이 카메라의 자동 모드다(시작 기록에서 자동일 때 `"auto_exposure": [3, 0, 3]`, 고정일 때 `[1, 0, 3]` [실측 2026-12-04 「끔」 기록 2개 · 「39 고정」 기록]).
2. 자동으로 돌아갔는지 본다. 서비스는 프레임 기록을 `/dev/null`로 보내 시작 기록이 남지 않으므로, `tools/scene_check.sh revert-auto 10`으로 10장을 기록해 첫 줄 `camera_controls.auto_exposure`의 첫 값이 3인지 본다. 카메라가 거부했다면 저널에 `camera control skipped` 줄이 남는다 [문서 `src/main.cpp`].
3. 확인한 뒤 `CAMERA_ARGS` 줄을 지우고 다시 재시작한다. 바이너리를 옛것으로 되돌린다면 그다음에 한다(옛 바이너리는 모르는 옵션이라 시작을 거부한다). 전시 때도 이 순서를 썼다(전시 체크리스트 4.3, 아카이브 · D-073).

[실측 2026-12-08 14:57:12 ~ 14:57:36, Pi 5, 실행본 `79615aae…`, 사람 없음, 서비스를 멈춘 채 세 기록을 잇달아 실행] `--exposure-steps 39`로 20장을 기록해 카메라를 수동 39에 남긴 뒤, 옵션 없이 10장을 기록하면 시작 기록이 `"auto_exposure": [1, 0, 3]`(수동 그대로)이고, 이어서 `--camera-set auto_exposure=3`만 주고 10장을 기록하면 `[3, 0, 3]`(자동) · `camera_set_refused` `[]`다. env 파일을 바꿔 서비스로 재시작하는 1 ~ 3의 순서는 같은 날 따로 돌렸다: `CAMERA_ARGS=--camera-set auto_exposure=3` 뒤 `revert-auto 10` 첫 줄이 `auto_exposure` 3 · `camera_set_refused` `[]`였고, 줄을 지우고 재시작한 뒤에도 3이었으며, 그다음 전시 설정으로 되돌렸다(env 해시 원래와 같음) [실측 2026-12-08 이수현, Pi 5 — Slack 12/8 15:56. 기록은 마스터 PC에 있고 이 문서 작성자는 원본을 보지 않았다]. `auto_exposure`를 3으로 걸면 화면도 실제로 밝아진다: 같은 날 14:50 빈 장면 기록은 수동 39로 돌던 서비스를 멈춘 직후에 시작했는데, 사다리가 시작하면서 같은 제어값(`auto_exposure` 3)을 걸자 띠의 날아간 화소가 첫 장 0.011에서 2 ~ 6장째 0.9842 ~ 0.9907로 뛰었다(78에서는 0.18 안팎) [실측 2026-12-08 14:50:13 Pi 5, PM PC `~/hoodseek-measure/scene-2026-12-08/`의 빈 장면 기록 — 이 기록을 근거로 쓸 수 있다는 것은 임재범 #281 리뷰가 짚음]. ③ 기록 자체의 밝기는 재지 않았다(띠 밝기는 사다리를 켠 기록에만 남는다) [추정: ③도 같다 — 확인: `tools/live_view.py`로 화면을 본다].

켬과 끔을 비교해 잴 때도 같다. 「끔」 기록은 `--camera-set auto_exposure=3`을 함께 주고, 시작 기록에서 `auto_exposure`가 3인지 확인한 것만 쓴다.

권장값은 `--exposure-steps 156,78,39 --top-rows 240`이다. 근거는 아래 12/4 실측이고, 12/2 ~ 12/3 실측은 그 아래에 조건과 함께 남긴다.

[실측 2026-12-04 19:41 ~ 21:14, 사무실 보통 조명, Pi 5 + LifeCam HD-3000, 실행본 sha256 `79615aae…`, 시연 박스를 테이블 제자리에 둔 상태] 사람 칸은 사람 점수 0.50 이상인 장 수다. 「끔」은 옵션 없음(카메라 자동 노출)이고 앞 8장을 뺐다. 사다리를 쓴 기록은 마지막 `event=exposure` 뒤 8장까지 뺐다. 「78 고정」 · 「39 고정」은 `--camera-set auto_exposure=1,exposure_time_absolute=N`과 `--top-rows 240`만 준 것(사다리 없음, 앞 8장 뺌), 「39에 머묾」은 `--exposure-steps 39`로 시작하자마자 39로 내려가게 한 것이다.

| 장면 | 설정 | 사람 | 고양이 hit(점수 ∧ ROI 겹침, Core 기준) |
|---|---|---|---|
| 빈 장면 400장 | `156,78` (78에 머묾) | 0장, 최대 0.2782 | 0 |
| 빈 장면 400장 | `156,78,39` (78에 머묾) | 0장, 최대 0.2592 | 0 |
| 빈 장면 400장 | 39에 머묾 | 0장, 최대 0.2630 | 0 |
| 흰 바지, 정면 30 cm 서 있기 | `156,78` (78에 머묾) | 40/71 (56.3 %), 가장 긴 끊김 4.40 s | 0 |
| 흰 바지, 정면 30 cm 서 있기 | `156,78,39` (39로 내려감) | 70/74 (94.6 %), 가장 긴 끊김 1.10 s | 0 |
| 검은 바지, 정면 30 cm 서 있기 | 78 고정 | 83/90 (92.2 %), 가장 긴 끊김 1.65 s | 0 |
| 검은 바지, 정면 30 cm 서 있기 | 39 고정 | 75/90 (83.3 %), 가장 긴 끊김 3.41 s | 0 |
| 고양이 인형만, 쿡탑 가운데 | 사다리(자동에 머묾) | 0장 | 90/90 |
| 고양이 인형만, 쿡탑 가운데 | 78 고정 | 0장 | 120/120 |
| 고양이 인형만, 쿡탑 가운데 | 39 고정 | 0장 | 90/90 |

- 빈 바닥은 78에서 띠의 날아간 화소가 0.166 ~ 0.206이라 39로 내려가지 않는다. 흰 바지가 띠 안에 서면 78에서도 0.55 ~ 0.80이 되어 39로 내려간다(39에서 0.000, 띠 평균 198.1). 인형이 화면을 크게 차지하면 카메라 자동 노출이 스스로 어두워져(띠 0.002) 사다리는 0단에 머문다.
- 사다리는 39로 내려간 뒤 조명이 켜져 있는 동안에는 사람이 떠나도 올라오지 않는다(올라가는 기준은 띠 평균 90 미만인데 39에서 193 ~ 212). 방이 어두워지면 스스로 자동까지 올라온다(12/7 02:48 띠 평균 2.6 ~ 3.3, 12:35 4.8 ~ 13.8 [실측 2026-12-07 Pi 5 저널]). 그래서 39에 머문 상태의 빈 장면 · 인형 · 검은 바지를 따로 쟀다.
- 검은 바지는 39 고정이 78 고정보다 낮게 나왔다(83.3 % 대 92.2 %). 한 번씩만 잰 값이다.
- 어두운 정장 바지 + 구두(전시 진행 차림)는 39에 머문 상태에서 100/106(94.3 %), 가장 긴 끊김 1.87 s, 고양이 · 개 점수 최대 0.0000이었다 [실측 2026-12-08 14:54:43 ~ 14:55:52, 남현지, 정면 30 cm 손 움직임, `--exposure-steps 39 --top-rows 240` 120장, 박스 제자리]. 한 번 잰 값이다.
- 한 장당 간격은 중앙 547 ~ 576 ms였다(끔 277 ~ 288 ms).

[실측 2026-12-04 21:05:02 ~ 21:08:24, Pi 4 SafetyCore 판정 기록 405줄(0.5 s tick), `156,78,39 --top-rows 240`으로 서비스가 도는 상태, 측정: 이수현] 인형을 쿡탑에 놓았을 때 고양이 첫 검출 21:06:03.703 → `locked_cat` 21:06:11.203(7.5 s, 사람이 사라진 21:06:05.203부터 6.0 s). 그 구간에 `vision_fresh`는 내내 1이고 `presence=unknown`은 0회였다.

박스 가까이를 지나가거나 박스 옆에 서는 사람 [실측 2026-12-04, 같은 조건]. 박스에서 1 m 넘게 떨어지면 화면에 잡히지 않고, 70 cm는 발끝만, 50 cm는 발 전체, 30 cm는 발이 잘리고 다리가 보인다.

| 장면 | 설정 | 사람 | 고양이 점수 ≥ 0.35인 장 → Core 기준 hit |
|---|---|---|---|
| 검은 바지, 70 cm 선을 걸어서 지나감 | `156,78` | 0/120, 최대 0.2439 | 0 → 0 |
| 검은 바지, 50 cm 선을 걸어서 지나감 | `156,78` | 42/120, 가장 긴 연속 3장 | 0 → 0 |
| 검은 바지, 50 cm 선을 걸어서 지나감 | 끔 | 46/120, 가장 긴 연속 7장 | 0 → 0 |
| 흰 바지, 70 cm 선을 걸어서 지나감 | `156,78` | 1/120 | 0 → 0 |
| 흰 바지, 50 cm 선을 걸어서 지나감 | `156,78` | 36/120, 가장 긴 연속 3장 | 2 → 0 |
| 흰 바지, 50 cm 선을 걸어서 지나감 | 끔 | 1/120 | 0 → 0 |
| 흰 바지, 박스 끝 50 cm에 서 있기(발만 보임) | `156,78` | 14/60 | 10 → 0 |
| 흰 바지, 같은 자리 | `156,78,39` (78에 머묾) | 0/61 | 26 → 0 |
| 흰 바지, 같은 자리에서 반 발 다가섬 | `156,78,39` (39로 내려감) | 2/56 | 8 → 0 |
| 흰 바지, 같은 자리에서 한 발 다가섬(발목 위 보임) | `156,78` | 34/60 | 0 → 0 |

- 이 표의 분모는 행마다 다르다. 120장 · 60장 행은 기록한 전체 장 수이고, 0/61 · 2/56 두 행만 위 표와 같은 규칙(마지막 `event=exposure` 뒤 8장까지 뺌)으로 80장에서 뺀 값이다. 사다리를 쓴 나머지 여섯 행을 같은 규칙으로 빼면 0/120 → 0/101, 42/120 → 36/101, 1/120 → 0/101, 36/120 → 33/101, 14/60 → 10/41, 34/60 → 29/41이다 [실측 2026-12-07 PM PC, 12/4 기록을 다시 셈].
- 박스 50 cm 안으로 지나가는 사람은 지나갈 때마다 2 ~ 3장씩 사람으로 잡힌다. 검은 바지는 끔에서도 같다. 켜면 흰 바지도 같아진다.
- 발만 보이는 흰 바지는 사람 대신 고양이 점수가 나오는 장이 있다(최대 0.7738). 모두 같은 자리 `[523, 35, 619, 131]`이고 ROI 겹침이 0.1353이라 `P_cat_overlap` 0.25에 못 미친다. 끔에서는 흰 발이 바닥에 묻혀 사람도 고양이도 나오지 않는다. 이 실측에서 Core 기준 hit는 0장이다.
- 박스 끝자리에 선 흰 바지는 사람으로 거의 잡히지 않는다(가장 긴 끊김 26.60 s ~ 기록 전체).

[실측 2026-12-02 ~ 12-03, 사무실, Pi 5 + LifeCam HD-3000, 박스 앞 30 cm 굳은 자세, **박스 위치 미확인**] 12/4에 시연 박스가 테이블에서 밀려나 있는 것을 발견했고 언제부터인지 알 수 없다. 아래 숫자는 그 조건에서의 값이다. 흰 바지 144/144는 박스 제자리(12/4)에서 `156,78`로 재현되지 않았다(40/71). 끔은 옵션 없음, 켬은 `--exposure-steps 156,78 --top-rows 240`. 같은 자리에서 끔 60장 · 켬 90장을 번갈아 기록했고, 끔은 앞 8장, 켬은 노출이 자리 잡을 때까지(마지막 `event=exposure` 뒤 8장)를 빼고 사람 점수 0.50 이상인 장을 셌다.

| 장면 | 끔 | 켬 |
|---|---|---|
| 흰 바지, 뒤 조명 켬(역광) | 0/104 | 144/144 |
| 흰 바지, 뒤 조명 끔, 정면 | 5/104 | 144/144 |
| 고양이 인형만, 뒤 조명 켬 | 고양이 52/52 | 고양이 82/82, 사람 점수 최대 0.000 |
| 빈 장면 90장 | — | 사람 점수 최대 0.2516 |

- 켬에서는 두 장면 모두 5장째에 156, 10장째에 78로 내려갔다(띠의 날아간 화소 0.82~0.91 → 0.06~0.31).
- 같이 재서 버린 것: 역광 보정(`backlight_compensation=5`)은 20.0 % → 1.7 %로 나빠졌고, 프레임 밝기 보정(CLAHE)과 `brightness=80`은 차이가 없었다. 노출을 39로 고정한 것은 0/80이었다(12/2, 박스 위치 미확인). 12/4에는 사다리로 39까지 내려간 흰 바지가 70/74였다.
- `--top-rows`는 빈 장면에서 0.1~0.28의 낮은 사람 후보를 만든다(끔에서는 0). `P_person_score` 0.50 아래다.
- [추정] `exposure_dark_mean` 90은 실측 근거가 없다(12/4 띠 평균은 78에서 220 ~ 249, 39에서 193 ~ 212) — 확인: 조명을 낮춘 장면에서 `strip.mean`과 사람 감지를 함께 기록한다. 전시 뒤 기기를 분해해 하지 않았다(PM 결정 2026-12-17, #290).
- [추정] 발만 보이는 흰 바지의 고양이 점수가 ROI 겹침 0.25를 넘는 자리가 있을 수 있다(잰 세 자리는 모두 0.1353) — 확인: 박스 끝에서 정면까지 자리를 옮겨 가며 같은 기록을 한다. 흰 바지로는 하지 않았다(PM 결정 2026-12-16, #292).
- 베이지색 치마 + 흰 운동화로 세 자리를 쟀을 때 Core 기준 고양이 hit는 0장이었다(박스 왼쪽 끝 50 cm 점수 최대 0.6404 · 겹침 0.1288, 왼쪽 끝 70 cm 후보 없음, 정면 50 cm 점수 최대 0.4421 · 겹침 0.0) [실측 2026-12-08 15:02 ~ 15:08, 남현지, 가만히 서 있기, 서비스 설정 그대로 120장씩, 박스 제자리]. 흰 바지로는 재지 않았다.

### roi.json

```json
{"frame_w": 640, "frame_h": 480, "rotate": 0, "points": [[x, y], ...], "note": "..."}
```

- 키는 이 다섯 개만. 크기 1..4096, `rotate` 0 또는 180, 점 3..32개, 화면 안, 볼록·넓이 있음·테두리 순서.
- `tools/roi_click.py`의 검사는 같은 규칙이지만 모르는 키와 4096 상한은 보지 않는다. 노드가 거부하면 그 두 가지부터 본다.
- 카메라나 박스를 다시 고정하면 다시 잡는다(#123). 바꾼 뒤 `sha256sum vision_node/config/roi.json`을 Q8 실행 시트에 남긴다.
- 10/26부터 ROI는 **시연 박스 범위**(박스 안쪽 테두리, 화면의 73 %)다. 조리면 밖이라도 박스 안이면 반려동물 잠금 후보가 된다(PM 결정 10/26, 병직·현지). 프레임은 카메라 카드 영상에서 `wget`으로 한 장 받아 `tools/roi_click.py`로 찍었다(BusyBox `nc`는 요청을 다 보내면 쓰기 쪽을 닫아 서버가 끊는다).

## 명령행

```
hoodseek_vision --camera /dev/video0 --model yolox.tflite [--backend cpu|gpu] [--threads 2] [--rotate 0|180]
                [--config config.json] [--output out.jsonl] [--dump-dir DIR --dump-every N]
                [--max-frames N] [--stall-ms 10000] [--core <Pi4 IP>:7420 --roi roi.json] [--preview-port 7431]
                [--camera-set key=int[,key=int]] [--exposure-steps 156,78,39] [--top-rows N]
hoodseek_vision --replay proposals.jsonl|- [--config ...] [--output ...] [--max-frames N] [--core ... --roi ...]   # PC 시험
hoodseek_vision --export-input photo.jpg --input-width 640 --input-height 640 --tensor-output rgb.f32 [--layout nhwc|nchw] [--resize-mode stretch|letterbox]   # PC 전용
```

- 입력 모드는 셋 중 하나만. `--camera`는 ECO.AI 빌드에서만, `--export-input`은 PC 빌드에서만 된다.
- `--core`를 주면 `--roi`가 꼭 있어야 한다. `--core`는 IPv4만 받는다.
- `--threads` 1..16(기본 2), `--stall-ms` 200..120000, `--max-frames` 0이면 끝없이.
- `--dump-dir`·`--dump-every`는 같이 주고 카메라 모드에서만 PPM을 쓴다.
- 환경 변수는 읽지 않는다. 기기 값은 systemd env 파일이 명령행으로 넘긴다.

출력(`--output`, 기본 stdout)은 JSON 한 줄씩: `start` 이벤트 → 프레임마다 기록(`seq`·`t_ms`·`infer_ms`·라벨별 `best`) → `stop` 또는 `fault`.

| 종료 코드 | 뜻 |
|---|---|
| 0 | 정상 종료 (`--max-frames` 도달 등) |
| 2 | 예외 (설정 오류, 카메라·모델 열기 실패 등) |
| 3 | 멈춤 감시: `--stall-ms` 동안 프레임·추론이 진행되지 않음 (`source_stalled`) |

## 빌드와 시험

PC(시험용):

```bash
cmake -S vision_node -B vision_node/build
cmake --build vision_node/build
ctest --test-dir vision_node/build --output-on-failure
```

- 필요: OpenCV 4(pkg-config `opencv4`), nlohmann_json, Python 3 + `cv2`·`numpy`·`jsonschema`(시험용).
- CI에는 vision_node 잡이 없다. 기기 의존이라 atlas-dev에서 확인하고 PR에 남긴다 (`.github/workflows/system.yml` 머리 주석).

Pi 5(기기용) — 마스터 PC `atlas-dev` Docker 안에서:

```bash
source /opt/atlas-sdk-x86_64/environment-setup-armv8a-atlas-linux
cmake -S vision_node -B build-vision -DHOODSEEK_ECOAI=ON -DBUILD_TESTING=OFF -DCMAKE_BUILD_TYPE=Release
cmake --build build-vision
sha256sum build-vision/hoodseek_vision
```

- 기기 이미지에는 OpenCV core·imgproc만 있다(videoio·imgcodecs 없음). 그래서 카메라는 V4L2로 직접 읽는다.
- [실측 2026-12-02 마스터 PC `atlas-dev`] 위 명령 그대로 빌드된다(#251 작업 중인 소스, sha256 `ee80224fb1d7b72a50af2e38b9e69f7ee1438d700575c4c15d6ce2e505bfec23`). 전시에 쓴 실행본은 #251의 `79615aae…`다. #305(노출 유지 카운터)부터는 마스터 PC를 쓸 수 없어 기기용으로 빌드해 보지 않았다.

## Pi 5 배포

유닛: [`deploy/systemd/hoodseek-vision-node.service`](../deploy/systemd/hoodseek-vision-node.service), env 예시: [`deploy/systemd/vision-node.env.example`](../deploy/systemd/vision-node.env.example).

| 기기 경로 | 무엇 |
|---|---|
| `/data/hoodseek/bin/hoodseek_vision` | 실행 파일 |
| `/data/hoodseek/vision-node.env` | `CORE`(Pi 4 주소:7420)·`ROTATE`·`ROI`·`THREADS` |
| `/data/hoodseek/config/roi.json` | 저장소 `config/roi.json` 사본 |
| `/data/ecoai/assets/models/object_detection/yolox.tflite` | 모델 (지금 v3e) |
| `/data/hoodseek/models-test/` | 되돌리기용 모델 사본 |
| `/data/share/usr/lib/systemd/system/hoodseek-vision-node.service` | 유닛 (`/`가 읽기 전용) |

```bash
# Pi 5에서. 바이너리를 바꿀 때
systemctl stop hoodseek-vision-node
cp /data/hoodseek/bin/hoodseek_vision /data/hoodseek/bin/hoodseek_vision.bak-<옛 해시 앞 8자>
cp <새 바이너리> /data/hoodseek/bin/hoodseek_vision
sha256sum /data/hoodseek/bin/hoodseek_vision /data/hoodseek/config/roi.json \
          /data/ecoai/assets/models/object_detection/yolox.tflite
systemctl start hoodseek-vision-node
journalctl -u hoodseek-vision-node -n 20
```

- **부팅 뒤 자동으로 안 뜬다.** `/data`가 늦게 마운트되어 `.wants` 링크가 무시된다. 부팅 뒤 `systemctl start hoodseek-vision-node`를 사람이 한 번 실행한다(#46).
- `Restart=always`라 카메라가 빠지면 다시 꽂힐 때까지 1 s마다 재시작한다.
- root로 돈다(`/dev/video0` 권한, `/etc` 읽기 전용).
- 프레임 기록은 `/dev/null`로 버리고, 고장은 stderr로 journal에 남는다.
- 지금 기기 값: 모델 v3e `31a988c1…` [실측 #67 정인 10/25], ROI `3f51757f…`(시연 박스 범위, PM 결정 10/26 — 이전 `b3eda292…` LED 판 + 한 칸) [실측 10/26 15:41 배포 뒤 Pi 5 `sha256sum /data/hoodseek/config/roi.json`, #67 병직 배포 기록]. 바꾸면 Q8 실행 시트와 #67에 해시를 남긴다.
