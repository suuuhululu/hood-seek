# 12/8 전시 세팅 기기 작업 결과: 앱·Core·음성 배포, 고양이·비전·직결 시험, 후드 케어 화면

- 작성자: 이수현 (Claude Code 작성 보조)
- 작성일: 2026-12-08
- 상태: draft
- 카테고리: deploy · 기기 시험
- 관련 PR: #274 · #275 · #276(앱), #278(Core), #246 · #247 · #253(음성), #251 · #263(비전), #252(네트워크), #270 · #272(후드 케어), #279(앱 자동 재실행)
- 조사 대상: Pi 4(SafetyCore), Pi 5(앱 · vision · voice), 사무실 부스, 마스터 PC 경유 SSH

## 표기 규칙

[실측]은 12/8 기기에서 실행한 명령과 출력이고, [문서]는 저장소 파일과 PR, [추정]은 확인 전 해석입니다. 시각은 각 기기 시계(KST)입니다. 기기 주소와 계정은 `<Pi4>` · `<Pi5>`로 바꿔 적고, 음성 시험 중 잡힌 주변 대화 전사는 적지 않습니다. 쿡탑과 팬은 이 프로젝트의 ESP32 시뮬레이터입니다(CLAUDE.md 불변식 ⑧).

## 이 문서가 답하는 것

- PM 12/8 요청: ① 앱 설치 → ② Core 배포 → ③ 고양이 깜빡임 CSV → ④ 비전 측정 → ⑤ Pi 4 ↔ Pi 5 랜선 직결
- 운영 체크리스트(`inbox/archive/남현지/2026-12-03-exhibition-operations-checklist.md`) 9장 「개선판 묶음 고정」의 기기 확인 항목: 4.3 카메라 되돌리기 · 후드 케어, 4.5(39 고정 바지), 4.6, 4.7
- 같은 체크리스트 9장 「음성 `VOICE_VAD_ARGS` · `VOICE_BOOTH_ARGS` 켬(12/3)」의 기기 반영

## 요약

| 항목 | 결과 | 근거 |
|---|---|---|
| ① Pi 5 앱 main `80b2ef9` | 설치함. 설치 전 후드 케어 **2 %**, 음원 5개 해시가 main과 같음 | [①](#-pi-5-앱-설치) |
| ② Pi 4 Core `4aa25c8`(#278) | 교체함. 새 sha256 `67063a3c…`, ui · voice · vision 2초 안에 재접속 | [②](#-pi-4-safetycore-교체) |
| ③ 고양이 깜빡임 | **통과.** `vision_msgs=0`인 틱 25줄(검출 뒤) 모두 `cat=1` | [③](#-고양이-깜빡임-csv) |
| ④ 정장 바지 정면 30 cm 120장 | **통과.** 119/120(99.2 %), 끊김 1.17 s. 노출 39 구간만 104/104(100 %), 0.58 s | [④](#-비전-측정) |
| ④ 4.3 자동 노출 되돌리기 | **기기에서 됨.** 줄을 지운 뒤에도 `auto_exposure` 3 유지. 전시 설정으로 복구 | [④](#-비전-측정) |
| ⑤ 랜선 직결 | **통과.** 링크 1.5초 안에 3개 연결, 사람 · 음성 반영. 운영 중 공유기 고장 대비용이고 콜드 부팅은 안 됨 | [⑤](#-pi-4--pi-5-랜선-직결) |
| 음성 #246 · #247 | 기기에 없던 것을 넣음(10/25 판 → `9c1f23a0…`). 조용한 150 s 송신 0, 명령 송신 5 = Core 처리 5 | [음성](#음성-246--247-배포) |
| 후드 케어 네 화면(4.3) | 시험 파일로 확인 뒤 실제 기록으로 되돌림 | [후드 케어](#후드-케어-네-화면) |
| 4.7 기록 받기 | 명령은 됨. **Pi 5 저널은 약 11분 분량만 남음** | [4.7](#47-기록-받기) |

## 확인된 사실

### ① Pi 5 앱 설치

- [실측 15:13 Pi 5 `cat /data/hoodseek/app/hood-care.json`] 설치 전 `level_seconds` 6140.5 → 후드 케어 2 %(216000 단·초 기준, 내림)
- [실측] main `80b2ef9`를 마스터 PC `atlas-dev`에서 빌드해 `arc install`로 설치함. libapp.so `63210a351386fa4ce75691a9f88e89ac03758ffcb972f7294d195f887e71dd2a`, ipk `0658cee5d1368aa346952c4c6725a9a1ac252af80a79afd1ce5bfc763b88a965`
- [실측] 빌드 스크립트 시험 단계는 204개 중 203개 통과. 실패 1개는 `history_db_test.dart:48`로, 빌드 컨테이너가 root라 읽기 전용 파일(chmod 444) 시험이 성립하지 않아서임. 같은 소스의 PR #279 CI `flutter_verify`는 통과 [문서 #279 checks]
- [실측 15:18] 새 앱(uid 5017)이 같은 `hood-care.json`에 이어서 저장(6320.5)
- [실측] 설치된 음원 해시가 main과 같음: CARE_CLEAN `7346236dc88ca873`, DANGER `de83bb5dc313b735`, CAT_LOCK `5c90b39e3db48701`, CMD_REJECTED `604db0500c1edc95`, OFFLINE `4f7f2bf1c4286da7`
- [실측] `ActiveOutputDevice`는 `usb_speaker` 유지
- 이전 앱 백업: Pi 5 `/data/hoodseek/app-bak-e24d6a0b-20261208/`(앱 디렉터리, hood-care.json, hoodseek.db)

### ② Pi 4 SafetyCore 교체

- [실측] `~/hoodseek/s4aa25c8`(main `4aa25c8`)에서 `arc build ./safety_core` 후 strip. 새 실행본 sha256 `67063a3c68a6db454a244a18a4b4f881273cce8f51200e9474040cef6b4bce46`
- [실측] 직전 실행본 `ea02e9501eeb6cc1…`은 `72de1d7`을 같은 방법으로 빌드 · strip한 것과 같은 해시. `safetycore.bak-ea02e950`으로 백업
- [실측] 11/6 Core `5e03b224…` 위치: `/data/share/usr/atlas/services/com.atlas.HoodSeekSafetyCore1/safetycore.bak-5e03b224`, `/data/hoodseek/safetycore.bak-5e03b224`
- [실측 15:20:08] 쿡탑 0단 확인 뒤 tmp → mv로 바꾸고 재시작. `active`, 저널 `hello (ui)` 15:20:09.342, `hello (voice)` 15:20:09.352, `hello (vision)` 15:20:10.046
- [실측] 재시작 직후 30초 동안 `presence` `unknown`, 15:20:46부터 `absent`(`P_absent_s` 30). 음성으로 올려 둔 팬 3단은 재시작 뒤 0단(요청값을 이어받지 않음)

### ③ 고양이 깜빡임 CSV

- [실측 15:23 Pi 4 `/data/hoodseek/log/20261208-152008.csv` 헤더 + `tail -n 240`] seq 123 ~ 362, uptime 61 ~ 180 s
- `vision_msgs=0`인 틱 31줄: 고양이 검출 전 6줄(`cat=0`), 검출 뒤 25줄 **모두 `cat=1`**
- seq 171(84 s) 첫 검출 → seq 182(90 s) `locked_cat` → 파일 끝까지 유지. 검출 뒤 `cat=0` 0줄
- 팬은 PM 터치로 seq 160부터 3단

### ④ 비전 측정

공통 [실측]: vision 실행본 `79615aae67bd21fb`, 모델 `31a988c1116afbe5`, ROI `3f51757f0b2addc6`. 셈은 main `scene_stats.py`에 Pi 4 기기 profile(`ce8e48e7e30f467b`)을 줬습니다. 마스터 PC에는 `cv2`가 없어 셈 단계만 Mac에서 했습니다.

**정장 바지 정면 30 cm, 120장** (서비스 인자 그대로, 15:25:40 ~ 15:26:51)

```text
== dark-pants-front-30.jsonl: 120장 67.0 s (1.78장/s), 추론 중앙 552 ms
   사람 ≥ 0.5: 119장 (99.2 %) | 최고 0.9720 [230, 0, 421, 93] | 0.45 이상 120장
   사람 감지 사이 가장 긴 끊김 1.17 s (고양이 감시 5.0 s)
   고양이 hit 0장 (0.0 %) | 가장 긴 연속 0장 | 5연속 없음
   사람 통과: 가장 긴 끊김 1.17 s(처음·끝 포함), 감지 99.2 %
```

- [실측] 기록 안 노출 이동: 6장 뒤 156, 11장 뒤 78, 16장 뒤 39. 39로 내려간 뒤 104장만 따로 센 결과:

```text
== dark-pants-front-30-at39.jsonl: 104장 57.2 s (1.80장/s), 추론 중앙 551 ms
   사람 ≥ 0.5: 104장 (100.0 %) | 최고 0.9720 [230, 0, 421, 93] | 0.45 이상 104장
   사람 감지 사이 가장 긴 끊김 0.58 s (고양이 감시 5.0 s)
```

**4.3 자동 노출 되돌리기 순서**

| 단계 | 시각 | 결과 [실측] |
|---|---|---|
| env를 `vision-node.env.bak-1208`로 백업, `CAMERA_ARGS=--camera-set auto_exposure=3`, 재시작 | 15:27:53 | `active` |
| `scene_check.sh revert-auto 10` | 15:28:02 ~ 09 | 첫 줄 `event start`, `"auto_exposure": [3, 0, 3]`, `camera_set_refused []` |
| `CAMERA_ARGS` 줄 주석 처리, 재시작, `scene_check.sh cleared-auto 5` | 15:28:19 ~ 30 | `auto_exposure [3, 0, 3] exposure_time_absolute [39, 5, 20000] refused [] exposure_steps [] top_rows 0` |
| 백업으로 복구, 재시작 | 15:28:38 | env 해시 `d01b2e04e22e62e4`(작업 전과 같음), 인자 `--exposure-steps 156,78,39 --top-rows 240`, `NRestarts=0` |

기록 위치: 마스터 PC `~/hoodseek-measure/scene-2026-12-08/`(`dark-pants-front-30`, `revert-auto`, `cleared-auto`). Pi 5 사본은 남지 않음.

### ⑤ Pi 4 ↔ Pi 5 랜선 직결

- [실측] 두 Pi 모두 유선 `IPv4.method=manual`(connman), Wi-Fi 꺼짐
- 쓴 선: Pi 4에 꽂혀 있던 선의 공유기 쪽 끝을 Pi 5에 꽂음(현장 이수현)

| 시각 | 출처 | 내용 |
|---|---|---|
| 15:31:21.248 | Pi 4 커널 | `eth0: Link is Down` |
| 15:31:27.865 | Pi 5 커널 | `eth0: Link is Down` |
| 15:31:30.940 | Pi 5 커널 | `Link is Up - 1Gbps/Full` |
| 15:31:34.564 | Pi 4 커널 | `Link is Up - 1Gbps/Full` |
| 15:31:35.050 / .053 / 15:31:36.039 | Pi 4 Core | `hello (ui)` / `hello (voice)` / `hello (vision)` |
| 15:33:18 ~ 20 | 두 Pi 커널 | 공유기로 되돌리려고 뽑음(`Link is Down`) |
| 15:33:29 ~ 30 | 두 Pi 커널 | 공유기 링크 `Link is Up` |
| 15:33:38.653 ~ .739 | Pi 4 Core | `hello (ui)` · `(voice)` · `(vision)` 재접속 |

- [실측 현장] 직결 중 「연결 끊김」 해제, 「사람 있음」 표시, 음성 명령(팬 단) 반영
- [실측] Pi 4 Core 상태: 직결 중 음성 `FAN_SET` 처리(`accepted:true`), 되돌린 뒤 연결 3개, 앱 Running

### 음성 #246 · #247 배포

- [실측 15:38] Pi 5 voice 실행본이 `70839f9c9f096f21`(10/25 파일, 체크리스트 4.3 「되돌릴 판」과 같은 값)이고, 유닛 `bdab4da79e203344`에 `$VOICE_VAD_ARGS` · `$VOICE_BOOTH_ARGS`가 없었음. 체크리스트 9장의 「켬(12/3)」이 기기에 반영되지 않은 상태였음
- [문서] `git diff d53a9e3 origin/main -- voice_node` 빈 출력. 12/2 기기 시험(#253)의 #247 실행본 `9c1f23a0f628…`은 main voice 소스와 같음
- [실측 15:49:18] 그 실행본(마스터 PC 빌드 산출물, sha256 `9c1f23a0f6288f40854f45c582dd7b450d55a9999f9d6093be6adbb20346adf4`)과 main 유닛(`ee1da6aa3f01d51e`)을 tmp → mv로 넣고, env에 #253과 같은 값을 추가함:
  - `VOICE_VAD_ARGS="--vad-prime-after-reset 1 --vad-keep-state-after-asr --vad-stuck-reset-ms 2976"`
  - `VOICE_BOOTH_ARGS="--vad-split-long --asr-async --asr-split-overlap-ms 992"`
- [실측] 시작 로그: `event=vad_model_loaded … stuck_reset_ms=2976 stuck_prob=0.1 keep_state_after_asr=1 prime_after_reset=1`, `event=model_loaded … mode=publish`, `event=capture_source_verified`(ReSpeaker), Core `hello (voice)`
- [실측 15:49:34 ~ 15:52:04, 조용히 150 s] `vad_state_reset` 35, `asr` 1(주변 대화, `intent=DROP`), Core voice count 변화 없음(2)
- [실측 15:52:52 ~ 15:53:21, 이수현 30 cm 발화]

| 전사 | 노드 판정 | Core `voice` | 팬 |
|---|---|---|---|
| 「아이엘지 푸 강풍.」 | `NONE` `target_too_different` | `NONE` `NO_INTENT`, count 3 | 3 |
| 「하이엘지 후드 강풍.」 | `FAN_SET` | 수락, count 4 | 3 |
| 「하이엘지 후드 약풍.」 | `FAN_SET` | 수락, count 5 | 1 |
| 「하이엘지 팬꺼.」 | `FAN_OFF` `fan_off_asr_alias` | 수락, count 6 | 0 |
| 「하이엘지 후드 중풍.」 | `FAN_SET` | 수락, count 7 | 2 |

  노드 송신 5 = Core 처리 5, 중복 0. 같은 구간에 앱 결과 안내 음성과 주변 대화 전사 9건은 모두 `intent=DROP`(`activation_similarity_below_threshold`). 긴 구간 자르기 `event=vad_split … cut=gap` 3회
- 백업: Pi 5 `/data/hoodseek/voice-bak-1208/`(실행본 `70839f9c`, 유닛 `bdab4da7`, env)

### 후드 케어 네 화면

- [실측 15:44] 자동 재실행 멈춤 파일을 만들고 앱을 멈춘 뒤 `hood-care.json`(`e5b16ade9ce2a28a`, level 10615.5 = 4 %)과 `hoodseek.db`(`bdaac68cd6d32018`)를 `/data/hoodseek/care-test-bak-1208/`에 백업. `level_seconds`만 215940.0(100 %에서 60 단·초 모자람)으로 바꿔 앱을 켬
- [실측 현장 15:45, 이수현] 카드 99 % → 타임라인 「후드 청소 권장 시점 도달 · 100%」 → 오른쪽 청소 알림과 CARE_CLEAN 음성 → 『청소했어요』 확인 창 → 「청소 완료」 후 0 %. 파일에도 `"cleaned_at":"2026-12-08T06:45:35.466586Z"`, `level_seconds` 0.0이 기록됨
- [실측 15:46] 앱을 멈추고 두 파일을 백업으로 되돌림(해시 `e5b16ade…` · `bdaac68c…` 일치), 앱 Running, `usb_speaker`, 자동 재실행 `resumed`
- [실측] `snoozed_at` 지우기 명령(체크리스트 4.3)을 Pi 5 BusyBox `sed -i`로 사본 두 개에 돌림: 키 있는 파일은 키 없는 원본과 `cmp` 같음, 키 없는 파일은 그대로. 사본은 지움

### 4.7 기록 받기

- [실측 15:42 마스터 PC] Core 받기 명령: 6초에 8줄(첫 줄 `date +%s`)
- [실측] vision 받기 명령을 띄운 채 vision 재시작(15:42:15): `Started HOOD&SEEK vision-node …`, `hoodseek_vision: exposure {… "time":156,"to":1}`, `{… "time":78,"to":2}`가 바로 들어옴
- [실측 15:42 Pi 5] `journalctl --disk-usage` `14.1M`, 남은 범위 15:31:19 ~ 15:42:03(약 11분), 최근 1분 998줄(audit 375, voice 187, app-manager 180 …). 15:28의 vision 재시작 줄은 이미 밀려나 `-n 50`에 나오지 않음

### 기타

- [실측 15:54 Pi 5 `dmesg -T`] 15:12:18에 Genesys 허브(`05e3:0610`/`0626`, 아래 CH340 `1a86:7523` · Arduino `2341:0043`)가 `USB disconnect` 후 15:12:20까지 다시 붙음(`ttyACM0` 재생성). 터치(`27c0:0858`, 12/7 21:10:55부터 Pi 5 직결) 쪽 오류는 없음
- [실측] `/dev/null`은 두 Pi 모두 문자 장치(`crw-rw-rw-`)
- [실측] 두 Pi의 `hoodseek-*` 서비스는 모두 `disabled`, 자동 재실행 유닛은 `static`(부팅 때 안 켜짐). Pi 4는 RTC 없음, `System clock synchronized: no`

## 개선판 해시 (15:50 기준, 4.3 표용)

| 항목 | 해시 | 비고 |
|---|---|---|
| Core | `67063a3c68a6db45` | 4aa25c8 |
| profile | `ce8e48e7e30f467b` | 11/6과 같음 |
| 앱 | `63210a351386fa4c` | main `80b2ef9` |
| voice | `9c1f23a0f6288f40` | 12/8 교체 |
| vision | `79615aae67bd21fb` | 12/4부터 그대로 |
| 모델 | `31a988c1116afbe5` | |
| ROI | `3f51757f0b2addc6` | |
| Core 유닛 | `5f17d2078f8ae749` | |
| voice 유닛 | `ee1da6aa3f01d51e` | 12/8 교체(main) |
| vision 유닛 | `eb357fcf04ecc200` | 스크립트 기대값과 같음 |
| vision env `CAMERA_ARGS` | `--exposure-steps 156,78,39 --top-rows 240` | 되돌리기 시험 뒤 복구 |

## 남은 문제 [추정]과 확인 방법

| 추정 | 확인 방법 |
|---|---|
| ④ 되돌리기 3단계에서 `exposure_time_absolute`가 39로 남은 것은 자동 노출에서 쓰지 않는 값이라 영향이 없다 | 같은 상태에서 카메라 카드 영상 밝기나 기록의 `strip` 평균이 자동 노출 때와 같은지 본다 |
| 15:12:18 Genesys 허브 재연결은 사람이 선을 건드려서 생겼다 | 그 시각 현장에 있던 사람에게 묻고, 하루 끝 `dmesg -T`에서 같은 줄이 다시 생기는지 본다 |
| 음성 첫 시도의 「아이엘지 푸」는 발화 직전 주변 대화와 겹친 것이다 | 전시장 소음에서 같은 명령 10회를 말해 거부 수를 센다(4.6 「하이엘지」 확인) |
| 직결 때 Pi 5 링크 시각이 Pi 4보다 3.6초 빠른 것은 두 기기 시계 차이다 | 두 Pi에서 `date +%s.%N`을 같은 순간에 찍어 비교한다 |

## 이전 문서 수정 필요 사항

다른 사람 담당 문서는 고치지 않았습니다. 담당자가 확인한 뒤 고칩니다.

| 문서 · 위치 | 지금 내용 | 고칠 내용 | 담당 |
|---|---|---|---|
| 운영 체크리스트 4.3 해시 표 | 개선판 `___` | 위 「개선판 해시」 값 | 정인 |
| 운영 체크리스트 4.3 되돌리는 순서 | 「기기에서는 아직 해 보지 않았다」 | 12/8 기기에서 1 ~ 3단계 됨, 3단계 뒤 `auto_exposure` 3 유지 [실측 12/8] | 체크리스트 담당 |
| 운영 체크리스트 4.3 `snoozed_at` 명령 | 「기기 BusyBox `sed`로는 아직 안 돌렸다 [추정]」 | Pi 5 BusyBox `sed -i`로 사본에서 확인 [실측 12/8] | 재범 |
| 운영 체크리스트 4.3 후드 케어 | 「기기 후드 케어는 0 %」, 네 화면 미확인 | 12/8 15:13 2 %, 15:44 4 %. 네 화면 확인함(이수현) | 체크리스트 담당 |
| 운영 체크리스트 4.5 39 고정 바지 | 미측정 | 12/8 정장 바지 39 구간 104/104, 끊김 0.58 s(단, `--exposure-steps 39` 고정이 아니라 사다리가 39에 내려간 뒤 구간) | 비전 담당 · 정인 |
| 운영 체크리스트 4.6 음성 env | 「#247 병합 뒤 실행본 · env를 넣고 … 켠다」 | 12/8 15:49 넣고 켬, 150 s 송신 0, 명령 5 = Core 5 | 이수현 |
| 운영 체크리스트 4.7 vision 받기 | 「`-n 50`으로 … 끊긴 사이 것도 메워진다」 | Pi 5 저널은 약 11분 분량(14 MB)이라 11분 넘게 끊기면 메워지지 않음 | 체크리스트 담당 |
| `inbox/남현지/2026-11-30-vision-exhibition-check.md` V10 표 | 12/8 결과 없음 | 위 ④ 출력 그대로 | 비전 담당 |
| `deploy/README.md` 「Pi 5 화면 1080p EDID」 아래 터치 USB 줄 | 「터치 USB는 외부 전원 USB 허브를 거쳐 연결」 | 12/7 21:10부터 Pi 5 직결 운영 중. 되돌릴지 결정 뒤 맞춤 | 정인 · PM |

## 재현 방법

```bash
# Pi 4 Core 해시 · 상태
ssh root@<Pi4> 'sha256sum /data/share/usr/atlas/services/com.atlas.HoodSeekSafetyCore1/safetycore; systemctl is-active hoodseek-safety-core'
# ③ 고양이 CSV (헤더 + 마지막 240줄)
ssh root@<Pi4> 'f=$(ls -t /data/hoodseek/log/*.csv | head -n 1); head -n 1 $f; tail -n 240 $f' > cat.csv
# ④ 측정 (bash 5, 저장소 루트). 셈은 cv2가 있는 PC에서
PI5=root@<Pi5> PROFILE=<Pi4 profile.json 사본> bash vision_node/tools/scene_check.sh dark-pants-front-30 120 person
# ⑤ 직결 뒤 연결 줄과 링크 시각
ssh root@<Pi4> 'journalctl -u hoodseek-safety-core --since -15min --no-pager | grep -E "hello|tcp"'
ssh root@<Pi5> 'journalctl -k --since -15min --no-pager | grep eth0'
# 음성 옵션 확인
ssh root@<Pi5> 'P=$(systemctl show hoodseek-voice-node -p MainPID --value); tr "\0" " " < /proc/$P/cmdline'
# Pi 5 저널 보존 범위
ssh root@<Pi5> 'journalctl --disk-usage; journalctl --list-boots --no-pager | tail -n 1'
```

## 미확인 사항

| 항목 | 확인 방법 | 담당 |
|---|---|---|
| 4.4 카메라 기능 점검 | 전시장에서 앱 화면으로 2분 | 현장 |
| ~~4.5 빈 장면 400장~~ | **닫음(2026-12-17): 전시장에서 찍지 않았고, 기기 분해(12/16)로 이제 찍을 수 없다** [문서 `inbox/남현지/2026-11-30-vision-exhibition-check.md` V13, PM 요청 12/17] | 비전 담당 |
| 「하이엘지」 전시장 소음 인식 | 전시장에서 명령 10회 | 이수현 |
| 정인 v4 스크립트를 개선판 기대값으로 돌린 결과 | 위 해시로 기대값을 맞추고 실행 | 정인 |
| 터치 USB 직결 유지 여부 | 하루 끝 `dmesg -T` USB 줄 확인 후 결정 | 정인 · PM |

## 근거 목록

- PM 12/8 요청 Slack(① ~ ⑤), 정인 12/7 Slack(터치 USB · CH340 · Arduino)
- `inbox/archive/남현지/2026-12-03-exhibition-operations-checklist.md` 4.3 · 4.5 · 4.6 · 4.7 · 9장
- `inbox/이수현/2026-12-02-booth-device-test.md`(#253)
- `deploy/README.md` 「되돌리기 ②」, 「Pi 5 앱 자동 재실행」, 「유선 고정」
- `vision_node/tools/scene_check.sh` · `scene_stats.py`, `flutter_app/lib/screens/dashboard_screen.dart`(`_sampleTrend`, `_careDue`)
