# 배포

S10 배포는 [설계서 §8.2 빌드·배포 절차](../docs/2026-10-19-s3-s10-design-v0.1.md)를 따릅니다. ATLAS ipk(`arc build`) 설치가 기본이고, 재부팅 자동 기동이 안 되면 systemd 유닛으로 폴백합니다(Q-S10-1, #46).

| 파일 | 기기 | 상태 |
|---|---|---|
| [`systemd/hoodseek-safety-core.service`](systemd/hoodseek-safety-core.service) | Pi 4 | #76. root 실행 |
| [`systemd/hoodseek-vision-node.service`](systemd/hoodseek-vision-node.service), [`systemd/vision-node.env.example`](systemd/vision-node.env.example) | Pi 5 | #77. env 파일은 기기에서 복사해 실제 값으로 고침 |
| [`systemd/hoodseek-voice-node.service`](systemd/hoodseek-voice-node.service), [`systemd/voice-node.env.example`](systemd/voice-node.env.example) | Pi 5 | #62 후속 PR. 기본 관측 전용, 발행은 기기 env에서 명시 |
| [`pi5/edid-1920x1080.bin`](pi5/edid-1920x1080.bin) | Pi 5 | #64. 시연 화면 158TF3 1080p EDID, 부팅 뒤마다 적용 (아래 절) |
| [`booth/`](booth/README.md) — `hs-open.sh` · `hs-close.sh` · `hs-app-restart.sh` · `hs-check.sh` · `hs-env.sh` | 부스 마스터 PC | 전시(12/9 ~ 12/11) 오픈 · 마감 · 판 검사 스크립트(이수현). 기기 주소는 저장소 밖 `~/.hoodseek/site.env`. 판 검사 수정본은 기기 미시험 |
| vision 모델 v3e — **저장소 밖**(사람 사진으로 학습, #111 PM 결정 2) | Pi 5 `/data/ecoai/assets/models/object_detection/yolox.tflite` | sha256 `31a988c1116afbe5860e0ec77822e78069b8c0a322cbc0e87f6570ac11babbe1`. 사본 세 곳: 빌드 PC `~/hoodseek-train/models/hoodseek_s_v3e_int8.tflite`, Pi 5 `/data/hoodseek/models-test/hoodseek_s_v3e_int8.tflite`, 팀 공용 Google 드라이브 「임베디드SW경진대회_스마트가전_LG전자」 폴더 [실측 10/27: 빌드 PC·Pi 5 사본 sha256 일치, 드라이브는 같은 파일을 올리고 크기만 확인]. [v3e 문서](../inbox/김병직/2026-10-25-cat-model-v3e.md) |
| Pi 4·Pi 5 IP 표 | — | 사무실 확정 후 (설계서 §1.2) |

설치 위치와 기동 명령은 각 유닛 파일 머리 주석에 있습니다. 재부팅 뒤 자동 기동은 하지 않고 `systemctl start`를 수동으로 합니다(#46 결정 (4)).

기기 IP·계정 같은 환경값은 Git에 커밋하지 않습니다. Flutter는 `--dart-define`으로 주입합니다(설계서 §5.4).

## 주의 — 두 Pi에서 `cp`로 `/dev/null`에 쓰지 않는다

Pi 4·Pi 5의 `cp`는 모두 BusyBox(`/usr/bin/cp -> /usr/bin/busybox.nosuid`, v1.36.1)입니다 [실측 12/4 두 Pi `ls -l $(command -v cp)`]. 대상이 장치 파일이면 데이터를 흘려보내지 않고 **장치를 지운 뒤 같은 이름의 일반 파일을 새로 만듭니다** [실측 12/4 Pi 5 `/tmp`: `mknod c 1 3`으로 만든 문자 장치에 `cp`하자 inode 953 `crw-r--r--` → inode 955 `-rw-r--r--`, `cp exit=0`].

- **12/2 19:35:55 Pi 5에서 실제로 일어났습니다.** Pi 4 무선 진단 중 `cp /data/hoodseek/app/hoodseek.db /dev/null`(읽기 확인용)이 `/dev/null`을 일반 파일로 바꿨습니다. vision이 `--output /dev/null`로 버리는 기록이 그 파일에 쌓여 4 MB `/dev`(devtmpfs)가 차면 vision이 쓰기 실패로 끝났다가 다시 떴습니다(약 2시간 20분마다). 12/3 21:48 아래 방법으로 되살렸습니다.
- **읽을 수 있는지 확인은** `cat 파일 > /dev/null` 또는 `test -r 파일`(권한만)로 합니다. 셸 리디렉션은 장치를 그대로 엽니다.
- **점검 때** `ls -l /dev/null` 첫 글자가 `c`(`crw-rw-rw- 1, 3`)인지 봅니다. `-`이면 일반 파일로 바뀐 것입니다.

**되살리는 방법** [실측 12/3 Pi 5, 비전 세션 기록]

```sh
# 옛 일반 파일을 쥔 프로세스 찾기 — 반드시 [ -f ]를 같이 봄(원래 장치를 쥔 정상 프로세스도 이름은 같음)
for d in /proc/[0-9]*; do for f in $d/fd/*; do [ "$(readlink $f)" = "/dev/null" ] && [ -f "$f" ] && echo "${d#/proc/} ${f##*/}"; done; done
# 바꿔치기 — rm을 먼저 하지 않아 /dev/null이 없는 순간이 없음
mknod -m 666 /dev/null.new c 1 3 && mv -f /dev/null.new /dev/null
ls -l /dev/null    # crw-rw-rw- 1 root root 1, 3
systemctl restart hoodseek-vision-node
systemctl restart hoodseek-voice-node
```

서비스를 다시 켜는 이유: 바꾸기 전에 `/dev/null`을 연 프로세스는 지워진 옛 파일에 계속 쓰고, 그 파일은 프로세스가 닫을 때까지 `/dev` 공간을 차지합니다. 12/3에는 시스템 서비스 `notification-manager`도 옛 파일을 쥐고 있어서 복구 직후 `/dev` 사용량이 `4096 72 4024 2%`로 바로 줄지 않았고, 12/4 19:11에야 0이 됐습니다 [실측 PM, #261 리뷰]. 시스템 서비스는 건드리지 않고 우리 서비스만 다시 켭니다.

## voice-node 수동 기동

마스터에서 ARM 바이너리를 빌드한 뒤 기존 파일/실행 중인 프로세스를 확인하고 `/data/hoodseek/bin/hoodseek-voice-observer`에 배포합니다. 현재 유닛은 SenseVoiceSmall INT8와 Silero를 사용합니다. 기존 모델·런타임을 재사용하며 빌드·해시 대조는 [voice README](../voice_node/README.md#sensevoice-하이엘지-실행과-선택적-송신)를 따릅니다.

[`systemd/voice-node.env.example`](systemd/voice-node.env.example)을 참고해 기기의 `SENSEVOICE_MODEL_DIR`·`VAD_MODEL`·`LD_LIBRARY_PATH`·`MIC`·`CORE_HOST`·`CORE_PORT`를 확인합니다. 모델 예시 경로가 실제로 없으면 기존 모델 경로로 바꿉니다. 실제 주소/계정/환경 파일은 커밋하지 않습니다.

### 기존 에너지 VAD 유닛에서 전환하는 순서

[문서] 유닛만 먼저 교체하면 이전 env에 `SENSEVOICE_MODEL_DIR`·`VAD_MODEL`·런타임 경로가 없어 기동/재시작을 반복할 수 있습니다. 기존 바이너리·env·유닛을 별도 이름으로 보존한 뒤 다음 순서를 지킵니다. 근거: [`hoodseek-voice-node.service`](systemd/hoodseek-voice-node.service), [`voice-node.env.example`](systemd/voice-node.env.example).

1. 실행 중인 voice 서비스를 담당자와 조정해 수동 stop합니다. 다른 노드는 종료하지 않습니다.
2. 기존 SenseVoice의 `model.int8.onnx`·`tokens.txt`, Silero 모델, sherpa/ONNX Runtime 라이브러리의 배치 경로·해시·읽기 권한을 확인합니다. 새 바이너리의 동적 라이브러리 의존성도 확인합니다. SDK/시스템 라이브러리는 교체하지 않습니다.
3. **기존 env에 `SENSEVOICE_MODEL_DIR=<model.int8.onnx·tokens.txt가 있는 경로>`와 `VAD_MODEL=<실제 Silero 모델 경로>`를 추가**하고 `VOICE_PUBLISH_ARGS=`를 비워 둡니다. 이전 `MODEL`·`SCORE_MIN`·`SCORE_RAISE`는 새 SenseVoice 유닛에서 사용하지 않습니다. 예시 env로 실제 주소/모델 경로를 덮어쓰지 않습니다.
4. sherpa 대응 바이너리를 쓰면 Whisper 모드에서도 동적 라이브러리가 필요합니다. 기기 env에 `LD_LIBRARY_PATH=<기기에 배치한 sherpa lib 디렉터리>`를 추가합니다. env 파일은 셸이 아니므로 `$SHERPA_ONNX_ROOT`·`$LD_LIBRARY_PATH` 확장식 대신 완성된 경로를 씁니다. Whisper 전용 바이너리는 이 추가 런타임이 필요 없습니다.
5. 서비스와 같은 env/사용자로 관측 명령을 먼저 실행해 모델 로딩·입력을 확인하고 종료합니다. 그 뒤 바이너리·유닛을 교체하고 `systemd-analyze verify` → `systemctl daemon-reload` → 수동 start합니다.
6. `journalctl`의 준비 로그·한 개 voice 프로세스·관측 전용을 확인합니다. 실패하면 stop한 상태에서 보존한 바이너리/env/유닛을 함께 복원하고 daemon-reload합니다. 자동 재시작을 반복시키며 시험하지 않습니다.

[문서/합의 필요] SenseVoice도 명시적 `--publish`로 기존 TCP v1을 송신하도록 구현했습니다. 활성어·유사도·미제공 conf의 의미는 PM·계약 검토 대상이며, 운영 발행은 검토 후 전환합니다. 기본 유닛/env는 수동 기동·발행 끔입니다. Whisper 실행은 voice README의 별도 명령을 따릅니다.

```bash
# Pi5의 저장소 루트에서 수행. 위 1~5의 모델/런타임·기기 env·관측 확인을 먼저 마친다.
# 최초 설치에만 예시를 복사해 실제 값을 채운다. 기존 env가 있으면 보존하고 필요한 항목만 수정한다.
# cp -i deploy/systemd/voice-node.env.example /data/hoodseek/voice-node.env
cp -i deploy/systemd/hoodseek-voice-node.service /data/share/usr/lib/systemd/system/
systemd-analyze verify /data/share/usr/lib/systemd/system/hoodseek-voice-node.service
systemctl daemon-reload
systemctl start hoodseek-voice-node
journalctl -u hoodseek-voice-node -f
# 로그 보기를 끝낼 때 Ctrl+C. 서비스 종료는 아래 명령으로 수행한다.
systemctl stop hoodseek-voice-node
```

`VOICE_PUBLISH_ARGS=`이면 hello/state와 ASR 후보만 관측하고 voice는 보내지 않습니다. 송신 시험은 대상과 정책을 확인한 뒤 `VOICE_PUBLISH_ARGS=--publish`로 바꾸고 수동 `systemctl restart hoodseek-voice-node`합니다. 최초 로그의 `mode=publish`, 이후 `sent`와 Core의 `state.voice.accepted/reason`을 구분해 확인합니다. `systemctl stop` 뒤 중복 프로세스와 추가 전송이 없는지 확인합니다. 자동 기동을 위해 `enable`하는 절차는 이번 범위에 넣지 않습니다.

### SenseVoice 송신 전환과 기존 Whisper 실행

[문서] `hoodseek-voice-node.service`는 SenseVoice 수동 실행 경로입니다. 기존 `VAD_DBFS`나 Whisper 점수 문턱은 사용하지 않습니다. [voice_node 실행 안내](../voice_node/README.md#sensevoice-하이엘지-실행과-선택적-송신)의 `--publish`에서만 voice를 보냅니다. 현재 상태를 해석해 명령을 바꾸지 않으며 팬 단수+방향은 계속 NONE입니다. 기본 풍량 없는 `후드/팬 켜`는 PM10/24 결정에 따라 FAN_SET(1)로 보내며 Core가 안전 하한을 적용합니다. 실제 발행은 같은 고정 구성의 부정36개·실제 주변음300초가 실행 후보0건인 것을 확인한 뒤 시험에서만 켭니다. 이번 PR은 기기의 기존 유닛·env를 자동 교체하거나 서비스를 시작하지 않습니다.

## vision-node 카메라 카드 영상 켜기 (#144)

카메라 카드 영상(UI 설계 v1 §3.2, 앱 수신 #145)은 **바이너리·유닛·env 세 가지가 모두 새것이어야** 켜집니다. 기기에 깔린 유닛은 `ExecStart` 끝에 `$PREVIEW_ARGS`가 없어서, 바이너리와 env만 바꾸면 영상이 나오지 않습니다 [실측 10/25 정인, #144 리뷰]. 형식은 [vision README 「카메라 카드 영상」](../vision_node/README.md#카메라-카드-영상-ui-설계-v1-32)에 있습니다.

restart할 때마다 vision이 몇 초 끊깁니다. 그동안 presence가 unknown(`VISION_STALE`)이라, 중불 이상이면 팬이 3단이 되고 인덕션 켜기를 거부합니다. **리허설·측정 중에는 하지 않고, 같은 박스를 쓰는 사람에게 먼저 말합니다.** 10/25 22:3x 영상 시험이 Must M12–M13 사이에 vision을 1분쯤 끊었습니다 [실측 정인, #144 리뷰].

| # | 할 것 | 바로 볼 것 |
|---|---|---|
| 1 | 옛 바이너리 백업 | 백업 sha256 = 지금 바이너리 |
| 2 | 새 바이너리로 바꾸고 restart (유닛·env는 그대로) | `active`, Core 로그 `hello (vision)`, 조리대 앞에서 presence present — **영상 없이 옛날처럼 도는지 먼저** |
| 3 | 유닛 백업 → 새 유닛 복사 → `daemon-reload` → restart | 그대로 present (`PREVIEW_ARGS`가 아직 없어 영상 꺼짐) |
| 4 | env에 `PREVIEW_ARGS=--preview-port 7431` → restart | `journalctl`에 `preview off` 없음, 아래 확인 줄이 1 이상, presence present |
| 5 | #67 L0에 바이너리·유닛 sha256 | |

```bash
# Pi 5에서. 새 바이너리는 미리 /data/hoodseek/bin/hoodseek_vision.new로 올리고 sha256을 #144와 대조한다
cd /data/hoodseek
sha256sum bin/hoodseek_vision bin/hoodseek_vision.new
cp -p bin/hoodseek_vision bin/hoodseek_vision.<옛 sha256 앞 8자>                       # 1
mv bin/hoodseek_vision.new bin/hoodseek_vision && systemctl restart hoodseek-vision-node  # 2 (실행 중 파일은 cp로 덮지 않고 mv로 바꾼다)
U=/data/share/usr/lib/systemd/system/hoodseek-vision-node.service
cp -p $U /data/hoodseek/hoodseek-vision-node.service.bak                                # 3
cp <저장소>/deploy/systemd/hoodseek-vision-node.service $U && systemctl daemon-reload && systemctl restart hoodseek-vision-node
echo 'PREVIEW_ARGS=--preview-port 7431' >> vision-node.env && systemctl restart hoodseek-vision-node   # 4
sleep 10   # 모델 불러오기
wget -T 5 -q -O - http://127.0.0.1:7431/ | dd bs=1k count=100 2>/dev/null | grep -c 'image/jpeg'   # 1 이상 = JPEG 파트가 실제로 옴
```

- Pi 5 BusyBox의 `nc`에는 `-w`가 없고 `head`에는 `-c`가 없어서 `dd`로 앞부분만 읽습니다. `curl`은 없습니다 [실측 10/25 `nc --help`·`head -c`].
- `wget -T 5`: 서버가 머리만 보내고 프레임을 안 보내면 BusyBox `wget`은 기본 대기 시간 동안 멈춰서 0을 보여 주지 못합니다. 그래서 5초에 끊습니다. Pi 5 BusyBox에 `timeout` 명령은 없고 `wget -T`는 있습니다 [실측 10/26 Pi 5, #159 정인 리뷰: 이 줄로 `image/jpeg` 5개, 없는 포트는 0].
- **확인은 `nc`가 아니라 `wget`으로 합니다.** BusyBox `nc`는 요청을 다 보내면 쓰기 쪽을 닫고, 서버는 그것을 「보는 쪽이 떠남」으로 보고 끊어 HTTP 머리(128바이트)만 옵니다. 머리에도 `boundary=hoodseekframe`이 있어서, 10/25까지 쓰던 `nc … | grep -c hoodseekframe`은 프레임이 안 나와도 1이었습니다 [실측 10/26 Pi 5, `nc`는 128바이트만, `wget`은 JPEG 파트가 옴(5초 18장, 새 바이너리 75장)]. `image/jpeg`는 파트 머리에만 있습니다.
- **되돌리기는 거꾸로 합니다.** env의 `PREVIEW_ARGS` 줄을 먼저 지우고, 옛 바이너리로 바꾼 뒤 restart합니다. 옛 바이너리는 `--preview-port`를 몰라 시작을 거부하므로, env 줄이 남아 있으면 1 s마다 재시작하는 동안 presence가 unknown으로 남습니다. 새 유닛은 `PREVIEW_ARGS`가 없으면 인자를 붙이지 않으니 그대로 두어도 됩니다.

```bash
cd /data/hoodseek
sed -i '/^PREVIEW_ARGS=/d' vision-node.env
cp -p bin/hoodseek_vision.<옛 sha256 앞 8자> bin/hoodseek_vision.tmp && mv bin/hoodseek_vision.tmp bin/hoodseek_vision
systemctl restart hoodseek-vision-node && sleep 3 && systemctl is-active hoodseek-vision-node
```

## Pi 5 ReSpeaker 출력 확인 (#133)

[실측 2026-10-25] ATLAS `com.atlas.AudioManager1.ActiveOutputDevice`가 HDMI인 상태에서는 ReSpeaker를 지정한 GStreamer·paplay·client-name 변경 재생도 HDMI로 연결됐다. AudioManager의 정규 메서드로 USB를 선택하자 기본 `pulsesink`도 ReSpeaker로 재생됐다. 허용받은 재부팅 1회 후에도 USB 선택과 재생 3종이 유지됐다. [검토 보고서](../inbox/이수현/2026-10-25-respeaker-output-recovery.md)에 전환 전후·재부팅 유지·실제 앱 확인 범위를 구분했다.

[문서] 아래는 **시스템의 활성 출력을 바꾸는 수동 절차**다. 담당자와 공유 사용 상태를 확인하고 진행한다. 입력 장치·마이크·Core·음성 발행 설정은 바꾸지 않는다. 실제로 노출된 USB 장치를 먼저 확인하고, 이미 USB이면 전환 호출을 건너뛴다.

```bash
# Pi5에서 실행. OutputDevices에 usb_speaker가 있는지 확인한다.
busctl get-property com.atlas.AudioManager1 /com/atlas/AudioManager1 com.atlas.AudioManager1 OutputDevices
busctl get-property com.atlas.AudioManager1 /com/atlas/AudioManager1 com.atlas.AudioManager1 ActiveOutputDevice
# 다른 재생이 없는지 확인. 실제 현장 출력에 영향을 주므로 사용 중이면 담당자와 조정한다.
PULSE_SERVER=unix:/run/pulse/native pactl list short sink-inputs
# USB 장치가 확인됐고 활성 출력이 HDMI일 때만 전환한다.
busctl call com.atlas.AudioManager1 /com/atlas/AudioManager1 com.atlas.AudioManager1 SetActiveOutputDevice o /com/atlas/AudioManager1/Device/usb_speaker
busctl get-property com.atlas.AudioManager1 /com/atlas/AudioManager1 com.atlas.AudioManager1 ActiveOutputDevice
# 기대값: o "/com/atlas/AudioManager1/Device/usb_speaker"
```

[문서] 전환 후에는 PM 승인 차임으로 실제 출력을 확인한다. 다음 예시는 저장소 루트 기준이며 기본 `pulsesink`를 쓴다. 별도 창의 `pactl list sink-inputs`에서 ReSpeaker로 연결됐는지와 현장 청취를 함께 확인한다. `AUDIO_SINK`만 지정하거나 종료코드0인 것만으로 통과시키지 않는다.

```bash
PULSE_SERVER=unix:/run/pulse/native gst-launch-1.0 -q filesrc location=flutter_app/assets/audio/CAUTION.wav ! wavparse ! audioconvert ! audioresample ! pulsesink
```

[문서] HDMI 복원은 담당자와 조정해 같은 메서드에 `/com/atlas/AudioManager1/Device/hdmi_speaker`를 전달한다. 실제 AppManager 앱 계정에서 alert→asset 추출→ReSpeaker 재생과 새 경고로 이전 소리가 중단되는 흐름을 추가 확인했다. 시험 음원은 #137 후보이며 운영 음원을 교체한 결과와 구분한다. [출력 복구 보고서](../inbox/이수현/2026-10-25-respeaker-output-recovery.md#2-실제-flutter-앱-확인과-종료-지점)를 근거로 Flutter 담당자가 최종 확인한다. 이번 검증에서는 설정이 유지돼 부팅 서비스나 앱 시작 시 자동 호출은 추가하지 않았다. 다른 이미지·USB 재연결·재부팅 후에는 속성을 다시 확인한다.

[실측 2026-10-27 E2E 3회차, 정인] **앱을 다시 설치한 뒤에도 확인한다.** 오전 재부팅 뒤 확인 때는 `usb_speaker`였는데, 앱을 세 번 다시 깐 뒤 13:34 결과 안내가 들리지 않았고 `ActiveOutputDevice`가 `hdmi_speaker`였다. 위 `SetActiveOutputDevice usb_speaker`로 되돌렸다. 원인은 앱 설치·실행 때 ATLAS가 기본 출력을 HDMI로 되돌리는 것으로 보인다 [추정 — 확인: 다음 앱 설치 직후 `ActiveOutputDevice` 값]. 앱을 깐 뒤에는 이 값부터 본다.

[문서] **재부팅 뒤 수동 노드도 확인한다.** `systemctl is-active hoodseek-vision-node`가 inactive이면 담당자와 공유 사용 상태·시연 준비를 확인한 뒤 `systemctl start hoodseek-vision-node`로 수동 기동한다. vision이 꺼져 presence unknown이면 Core가 인덕션 켜기를 허용하지 않을 수 있다(#67). 안전 허가를 우회하거나 자동 기동을 추가하지 않는다.

## Pi 5 화면 1080p EDID (#64)

시연 화면 smartmon 158TF3(15.8", PM 10/23 확정)는 Pi 5에 EDID를 보내지 않아(`/sys/class/drm/card0-HDMI-A-1/edid` 0 bytes) 커널 기본값 `1024x768`로 늘어나 보입니다 [실측 10/23]. [`pi5/edid-1920x1080.bin`](pi5/edid-1920x1080.bin)을 런타임 EDID로 넣으면 1920×1080 @ 60 Hz로 나옵니다. debugfs 설정이라 **재부팅하면 사라지므로 Pi 5 부팅 뒤마다** 넣습니다. 같은 모니터가 9/20에는 1920×1080으로 잡혔으므로(`docs/hardware-facts.md` §8), 넣기 전에 EDID 바이트 수를 먼저 보고 0이면 micro-HDMI 케이블부터 바꿔 봅니다 [추정: 0 bytes가 케이블 탓일 수 있음 — 확인: 아래 첫 명령을 다른 케이블로 다시 실행]. 케이블을 바꿔 128 이상이 나오면 EDID 단계는 건너뜁니다.

| 파일 | sha256 | 내용 |
|---|---|---|
| `pi5/edid-1920x1080.bin` (128 B) | `b83c4a1a8d5c12f0002f5424041c9de7a9b6b4af9896bf0890610922477c8718` | EDID 1.3. DTD = CEA-861 1080p60(148.5 MHz, H 1920/2008/2052/2200, V 1080/1084/1089/1125, +H +V), 범위 제한 56–62 Hz · 30–70 kHz · 최대 150 MHz, 이름 `1920x1080`, 텍스트 `HOODSEEK`, 344×194 mm(대각 약 15.6", 실제 15.8"와 조금 다름 — 해상도·타이밍과는 무관). 9/20 Pi 5 `/data/edid5.bin`(1280×720)에서 타이밍·이름·크기만 바꾸고 체크섬을 다시 계산 |

```bash
# 처음 한 번 (또는 Pi 5 사본 sha256이 위 표와 다를 때)
scp deploy/pi5/edid-1920x1080.bin root@$PI5:/data/edid-1920x1080.bin
ssh root@$PI5 'sha256sum /data/edid-1920x1080.bin'
# Pi 5 부팅 뒤마다: EDID 바이트 확인 → (0이면) EDID 적용 → window-manager 재시작 → Wi-Fi 절전 끄기 → 그다음 노드·앱 기동
ssh root@$PI5 'wc -c /sys/class/drm/card*-HDMI-A-*/edid'    # 0이면 케이블 교체 후 다시, 그래도 0이면 다음 줄
ssh root@$PI5 'mount | grep -q debugfs || mount -t debugfs none /sys/kernel/debug; cat /data/edid-1920x1080.bin > /sys/kernel/debug/dri/0/HDMI-A-1/edid_override; systemctl restart window-manager.service'
ssh root@$PI5 'iw dev wlan0 set power_save off; iw dev wlan0 get power_save'    # Power save: off (재부팅하면 다시 on)
ssh root@$PI5 'systemctl stop miracast; pgrep miracast || echo 멈춤'    # 멈춤 (ATLAS 기본 미러링, disable 불가 — 재부팅하면 다시 켜짐)
ssh root@$PI5 'head -n 1 /sys/class/drm/card0-HDMI-A-1/modes'    # 1920x1080
```

- 확인 [실측 10/23, Pi 5]: `/sys/kernel/debug/dri/0/state` → `mode: "1920x1080": 60 148500 1920 2008 2052 2200 1080 1084 1089 1125`, ATLAS 설정 앱 표시 또렷, 터치 위치 정상
- Wi-Fi 절전: 기본 on이고 재부팅하면 다시 켜집니다. 켜진 상태에서 Pi 5가 네트워크에서 한 번 사라졌습니다 [실측 10/23, `docs/hardware-facts.md` §11, 그 사라짐과 절전의 관계는 미확인]
- Wi-Fi 짧은 멈춤(앱 「안전 장치의 응답이 없어요」): 절전 off, 미러링(`miracast.service`) stop, Pi 5 케이스 뚜껑 닫기·Pi 옆 호일 같은 금속 치우기의 앞뒤를 쟀습니다 [실측 11/3, `docs/hardware-facts.md` §11, #215]. vision 유닛이 켤 때 절전 off와 미러링 stop을 함께 합니다(`ExecStartPre`, 실패해도 vision은 켬) [실측 11/4 19:33 Pi 5: 미러링을 켠 채 `systemctl restart hoodseek-vision-node` → journal `Starting HOOD&SEEK vision-node` 19:33:29.147 → `Stopped Atlas Miracast Service` .163 → `Started` .167, `pgrep miracast` 출력 없음, `Power save: off`, `NRestarts=0`. 경로 `/usr/sbin/iw` · `/usr/bin/systemctl`(`command -v`)]. 위 두 줄은 vision보다 먼저 확인할 때 씁니다
- Pi 5 유선 (11/4~): 공유기 LAN에 꽂고 Wi-Fi를 끈 뒤(`connmanctl disable wifi`), 유선을 Wi-Fi 때 쓰던 주소로 고정했습니다. 그래서 `$PI5`는 그대로입니다. Wi-Fi를 켠 채 유선을 꽂으면 Pi 4로 가는 길이 Wi-Fi로 남습니다. 재부팅 뒤에도 유지됩니다 [실측 11/4, `docs/hardware-facts.md` §11, #215]. 두 연결 설정이 같은 주소라 유선이 꽂힌 채로 Wi-Fi를 켜지 않습니다. 되돌리는 순서와 케이블이 빠졌을 때는 `inbox/김병직/2026-10-19-demo-operations-checklist.md` 3.2절 · 5장 I를 봅니다. 위 Wi-Fi 절전·미러링 줄은 Wi-Fi를 다시 켤 때를 위해 남깁니다
- 되돌리기: `echo reset > /sys/kernel/debug/dri/0/HDMI-A-1/edid_override` 뒤 window-manager 재시작
- 터치 USB와 카메라는 Pi 5에 **따로 꽂은 USB 허브 `1a40:0101`**을 거쳐 연결합니다(전시 12/9 – 12/11 실제 배선, Genesys 허브는 쓰지 않음) [실측 12/9 – 12/11 Pi 5 `lsusb` · 문서 수현 12/14 진술, `inbox/이수현/2026-12-14-exhibition-log-review.md` 「오픈 · 마감」, #286]. 9/20 Pi 5 `HC died`를 없앤 허브도 `1a40:0101`이었습니다 [실측 9/20, `inbox/정정인/2026-09-20-pi5-display-troubleshooting.md`]. 터치를 허브 없이 Pi 5 포트에 꽂은 9/20 · 10/23에는 USB 컨트롤러가 멈추거나(`HC died`) 과전류로 카메라 · 마이크까지 끊겼습니다 [실측 9/20 · 10/23, `docs/hardware-facts.md` §8]. 12/7 Genesys 허브가 끊겨(`error -71`) 21:10:55에 터치를 Pi 5 쪽으로 옮겼고(PM 결정 12/8 「직결」), 12/8 15:54까지 약 19시간 `over-current` · `HC died` 0건이었습니다 [실측 12/7 – 12/8 수현, `docs/hardware-facts.md` §8]. 이때도 `1a40:0101` 허브를 거쳤는지는 확인할 수 없습니다 — 12/8 15:54 `lsusb`는 수현 Slack(12/8 16:15) 요약만 있고 원문이 없으며, 마스터 PC 백업도 없고 기기는 12/16에 분해했습니다 [문서 수현 12/17 · PM 2026-12-17]. Pi 5를 켠 뒤 1분 동안 USB 오류를 보고, 한 줄이라도 나오면 PM에게 알립니다(체크리스트 4.1)

## Pi 5 앱 자동 재실행 (PM 승인 12/7)

ATLAS 창 관리자는 화면 **아래 가장자리에서 위로** 쓸어 올리면 앞에 뜬 앱을 닫고 홈을 띄웁니다. 끄는 설정이 없습니다(`/usr/share/weston/weston.ini`, 입력 모듈 `atlas-input.so`, `com.atlas.WindowManager1` D-Bus 어디에도 옵션 없음) [실측 12/7 Pi 5]. 그래서 앱이 닫히면 다시 켜는 감시 스크립트를 둡니다.

| 파일 | Pi 5 경로 | sha256 |
|---|---|---|
| [`pi5/hoodseek-app-keepalive.sh`](pi5/hoodseek-app-keepalive.sh) | `/data/hoodseek/bin/hoodseek-app-keepalive.sh` | `7c66b19ae59c2cb06bcad4927b8ed69e1ec806378dcf2f8a7401e9b460e75dc5` |
| [`systemd/hoodseek-app-keepalive.service`](systemd/hoodseek-app-keepalive.service) | `/data/share/usr/lib/systemd/system/hoodseek-app-keepalive.service` | `bb7f165440d7509080b67fa8a7958c70cfefa2b6500018010c479537af7d88ba` |
| 멈춤 파일 | `/data/hoodseek/keepalive/pause` | 있으면 다시 켜지 않음 |
| 기록 | `/data/hoodseek/keepalive/relaunch.log` | 다시 켠 시각 · 원인(`swipe`/`other`) |

```bash
# Pi 5 부팅 뒤: 앱을 띄운 다음 (다른 노드와 순서 무관)
# 먼저 남은 멈춤 파일 확인 — 기대: 아무것도 안 나옴. 나오면 내용(auto: … 이면 연달아 꺼진 원인)을 보고 지운 뒤 켠다
ssh root@$PI5 'test -e /data/hoodseek/keepalive/pause && cat /data/hoodseek/keepalive/pause'
ssh root@$PI5 'systemctl daemon-reload && systemctl start hoodseek-app-keepalive; systemctl is-active hoodseek-app-keepalive'
# 하루 끝 기록: 오늘 다시 켠 횟수(스와이프 · 그 밖)
ssh root@$PI5 'f=/data/hoodseek/keepalive/relaunch.log; d=$(date +%F); grep -c "^$d .*relaunch cause=swipe" $f; grep -c "^$d .*relaunch cause=other" $f; tail -n 5 $f'
# ⚠ 앱을 일부러 끄는 절차(재설치 · 되돌리기 · 앱 파일 바꾸기 · snoozed_at 지우기)는 멈춤 파일부터
ssh root@$PI5 'touch /data/hoodseek/keepalive/pause'
#   … 작업 …
ssh root@$PI5 'rm /data/hoodseek/keepalive/pause'   # 앱이 꺼져 있으면 1초 안에 다시 켬
```

- 동작: 1초마다 앱 관리자 상태를 보고 `Stopped`일 때만 `Start`를 보냅니다. 닫힌 원인은 직전 5초 저널에 창 관리자 `Close foreground app com.atlas.app.hood_seek`가 있으면 `swipe`, 없으면 `other`입니다. **관람객 스와이프(`swipe`)는 몇 번이든 다시 켭니다.** `other`로 60초 안에 3번 다시 켰는데 또 닫히면 멈춤 파일을 스스로 만들고 멈춥니다(`auto: …` 내용). 켜지자마자 꺼지는 빌드에서 기동음이 반복되지 않게 하려는 것입니다. 원인을 보고 멈춤 파일을 지우면 다시 감시합니다.
- 실제 스와이프 [실측 12/7 22:38 Pi 5, 손으로 아래→위]: `Close foreground app com.atlas.app.hood_seek` 22:38:36.145 → `hidden -> active` 22:38:36.939 약 0.8초, `relaunch.log` `cause=swipe`. 기기 journalctl은 systemd 255이며 `--since -5s`를 받습니다.
- 스와이프 제외 확인 [로컬 12/7 22:44, 가짜 `busctl`·`journalctl`]: 스와이프 4번(약 7초 간격) 모두 `relaunch cause=swipe other=0/60s`, 이어서 `other` 4번에서 3번 다시 켠 뒤 `limit: 3 relaunches (cause=other) within 60s, created pause file`.
- 시험 [실측 12/7 22:26~22:27 Pi 5, 앱 관리자 `Stop`으로 닫음]: 닫힘(`App Stop` 22:27:09.880) → 다시 화면에 뜸(`hidden -> active` 22:27:10.873) 약 1.0초. 멈춤 파일이 있는 6초 동안 `Stopped` 유지, 지우자 다시 켬. 1분에 3번 다시 켠 뒤 4번째 닫힘에서 `limit: 3 relaunches within 60s, created pause file`(이때는 모두 `Stop`이라 `other`). 매번 앱 프로세스 1개, Pi 5 → Pi 4 `:7420` 연결 3개(vision · voice · 앱).
- 가장자리 판정 [실측 12/7 22:20 Pi 5, 창 관리자 `Touch start edge`]: 아래 `y=1077`은 가장자리, `y=1017`은 아님. 오른쪽 `x=1895`는 가장자리. 그래서 판정 폭은 25~63 px 사이입니다(정확한 값 미확인). 위 · 왼쪽 · 오른쪽 스와이프는 감지만 되고 앱을 닫지 않았으며, 가장자리에서 시작한 터치도 앱에 전달됐습니다(`Touch down … of app 'com.atlas.app.hood_seek'`). 앱 하단 내비는 1080 px 중 `y=944~1032`이고 맨 아래 48 px는 버튼이 없는 여백입니다(`dashboard_screen.dart` `EdgeInsets.all(48)` · 내비 높이 88). 화면 하단을 가릴 때 이 여백 안에서 시험합니다.
- 재부팅하면 자동으로 뜨지 않습니다(다른 유닛과 같음).

## Pi 4 네트워크 — 유선 고정

> **합의(12/3):** 지금까지는 Pi 5만 유선이고 Pi 4는 Wi-Fi였습니다(11/4 병직 결정, `inbox/김병직/2026-10-19-demo-operations-checklist.md` 3.1절). 아래는 12/2에 기기에 먼저 적용한 뒤 올리는 제안입니다. PM은 전시를 「두 Pi 모두 유선」으로 정했고([PM #252 리뷰 12/2](https://github.com/lambdaramji/HOOD-SEEK/pull/252#pullrequestreview-6149528606)), 정인도 자기 방식(인터넷 없는 공유기에 두 Pi)과 결론이 같다며 이 PR로 가기로 했습니다([정인 #252 댓글](https://github.com/lambdaramji/HOOD-SEEK/pull/252#issuecomment-7359754876)). PM과 정인이 12/3에 승인해 병합했습니다([PM #252 승인](https://github.com/lambdaramji/HOOD-SEEK/pull/252#pullrequestreview-6170174836)).

작성: 이수현, 2026-12-02. 시각은 기기 시계(KST) 기준입니다.

### 문제 — Pi 4는 꺼지지 않았고 Wi-Fi만 못 돌아왔다

공유기 쪽이 약 1분 끊긴 세 번 모두 Pi 4만 저절로 돌아온 기록이 없습니다. 세 번 가운데 12/1 21:05는 정인이 공유기를 껐다 켠 시험(12/1 PM 부탁)이고, 저절로 끊긴 것은 12/1 11:37 · 12/2 10:39 두 번입니다 [실측 2026-12-02: Pi 5 `dmesg -T`, 마스터 PC `journalctl`, Pi 5 앱 기록 DB `events`].

| Pi 5 유선 링크 끊김 → 복귀 | 마스터 PC Wi-Fi 끊김 | 앱 「연결 끊김」 | 앱 「다시 연결됨」 |
|---|---|---|---|
| 12/1 11:37:09 → 11:38:00 | 11:37:08 | 11:37:09 | 19:25:05 |
| 12/1 21:05:38 → 21:06:40 (정인 공유기 껐다 켜기 시험) | 21:05:39 | 21:05:40 | 21:20:12 |
| 12/2 10:39:10 → 10:40:03 | 10:39:10 | 10:39:11 | 19:43:12 (아래 조치 뒤) |

- **Pi 4와 Core는 계속 켜져 있었다** [실측 2026-12-02 19:40, Pi 4]: `uptime` `up 1 day, 15 min`, Core `NRestarts=0`. 판정 CSV에 2 s 넘는 공백이 이번 부팅 0(19:47 기준 175534줄, 최대 간격 505 ms, 10:38:20~10:41:40에 400줄), 앞 부팅(11/30 22:29~12/1 19:23, 150493줄) 0.
- 저전압 알람 `in0_lcrit_alarm` 0, `dmesg` 전압 경고 0건, SoC `35537`(밀리도) [실측 같음].
- Wi-Fi는 `AutoConnect=true`·`Power save: off`인데 `Not connected`, connman 목록에 Wi-Fi 없음, 스캔 캐시 빈 줄, 남은 저널(18:55~)에 Wi-Fi 재접속 시도 0줄 [실측 같음]. 12/1 21:05 시험에서도 공유기가 다시 켜진 뒤(정인 Mac 핑 감시: 21:05:41 전부 응답 없음 → 21:07:12 공유기 · Pi 5 응답) Pi 4는 15분 동안 돌아오지 않았고, 정인이 Pi 4에서 `connmanctl scan wifi`를 돌린 직후 붙었다(21:20:10 실행 → 21:20:12 응답) [실측 12/1 정인 — Mac 핑 감시 · Pi 4 명령, 위 정인 #252 댓글]. 곧 **공유기가 다시 켜져도 Pi 4 Wi-Fi는 저절로 재검색하지 않는다.** 왜 멈추는지는 미확인이고, 10:39 무렵 저널은 이미 밀려나 보지 못함.
- 12/1 19:25 복귀는 재부팅(커널 시작 19:24) 직후 [실측 Pi 4 `dmesg -T`], 21:20 복귀는 위 수동 재검색 [실측 12/1 정인]. 이 문서 첫 판(`1cb28bd`)은 21:20 복귀를 「랜선이 꽂혀 있던 21:19:05~21:21:31 사이, 사람이 조치」로 추정했으나 랜선 때문이 아니었다([정인 #252 댓글](https://github.com/lambdaramji/HOOD-SEEK/pull/252#issuecomment-7359754876)).
- 공유기가 왜 끊기는지: 저절로 끊긴 두 번(12/1 11:37 · 12/2 10:39)은 **공유기 자체 재시작**으로 봄. 끊기기 직전 공유기가 단말에 deauth(Reason 90)를 보냈고 그날 관리 화면 로그인은 없었으며, 사람이 전원을 끈 세 번(11/4 · 12/1 21:05 · 12/3)은 deauth가 없었음 [실측 2026-12-04: 공유기 시스템 로그, 마스터 PC `journalctl`]. 관리 화면에 예약 재시작 메뉴는 없고 펌웨어는 자동 업데이트됨(끄는 설정 없음), 같은 멀티탭에 큰 전력 기기 없음 [실측 2026-12-04]. U+ 자동 펌웨어 업데이트가 가장 유력 [추정 — 확인: U+ 고객센터에 그 시각 업데이트 내역 문의]. 근거는 `inbox/이수현/2026-12-04-booth-router-reboot.md`.

### 제안 — Pi 4도 Pi 5처럼 유선 고정

Pi 4를 공유기 LAN에 꽂고 Wi-Fi를 끈 뒤, 유선을 Wi-Fi 때 쓰던 주소로 고정합니다. 주소가 같아 앱·vision·음성 설정은 그대로입니다. BRD 네트워크 요구(「Pi 4↔Pi 5 유선 직결 또는 같은 LAN, 고정 IP」)와 R-12 대응(「유선 직결, 고정 IP」)에도 맞습니다 [문서: `docs/2026-10-19-brd-v0.1.md`].

```sh
# Pi 4에서. 적용하는 순간 유선의 옛 주소 접속은 끊긴다. 랜선은 계속 꽂아 둔다
connmanctl disable wifi
connmanctl config ethernet_<Pi4 유선 MAC>_cable --ipv4 manual <Pi4> 255.255.255.0 <공유기>
```

적용 결과 [실측 2026-12-02 19:43, Pi 4·Pi 5]: Wi-Fi `Powered = False`, 유선 `IPv4.method=manual`, Core 재시작 없이 19:43:12 `hello (vision)`·`hello (ui)`·`hello (voice)`, 앱 「다시 연결됨」. 이어서 반려동물 잠금 동작 확인(19:43:18 앱 기록 「반려동물 잠금 작동」, 이수현 현장 확인).

되돌리기(아직 시험하지 않음) — 첫 명령에서 접속이 끊겨도 이어지게 한 줄로 실행합니다. `iw dev wlan0 link`가 `Connected to`인 것을 본 **뒤에** 랜선을 뽑습니다.

```sh
nohup sh -c 'connmanctl config ethernet_<Pi4 유선 MAC>_cable --ipv4 dhcp; sleep 5; connmanctl enable wifi' >/tmp/wifi-back.log 2>&1 &
```

| 남은 확인 | 확인 방법 |
|---|---|
| 공유기가 다시 끊겨도 Pi 4가 저절로 돌아오는지 | **확인함 — 유선으로 저절로 돌아옴.** Wi-Fi일 때는 12/1 21:05 시험에서 안 돌아옴(위). 유선으로는 12/3 공유기 콘센트를 약 10초 뺐다 꽂자 손대지 않고 1분 18초 만에 Core에 세 연결이 다시 붙음: 21:32:04 Pi 5 `Link is Down` → 21:32:06 앱 「연결 끊김」 → 21:33:01 Pi 5 · 21:33:04 Pi 4 `Link is Up` → 21:33:22 Core `[tcp] … hello (ui)` · `hello (voice)` · `hello (vision)`, 앱 「다시 연결됨」. Pi 4 CSV `vision_fresh=0`은 21:32:05~21:33:23. Core `NRestarts=0`, 판정 CSV `gaps>2s 0 max_gap_ms 505`, `eth0` 고정 주소 · Wi-Fi `Powered = False` 유지 [실측 2026-12-03 21:30~21:34, 이수현 — Pi 5 · 마스터 PC 1초 ping 감시, 두 Pi `dmesg -T`, Pi 4 Core 저널, Pi 5 앱 `events` 3152 · 3153, [#252 댓글](https://github.com/lambdaramji/HOOD-SEEK/pull/252#issuecomment-7378568403)]. 공유기가 내려간 약 1분의 「연결 끊김」은 유선이어도 남음. Pi 4 링크가 Pi 5보다 22초 늦게 끊기고(21:32:26) 한 번 붙었다 떨어진 것, 링크가 붙고 응답까지 18초 걸린 것은 이유 미확인 [추정: 공유기 내부 스위치 초기화 — 확인: 다시 시험하며 Pi 4에서도 공유기 ping 감시] |
| 재부팅 뒤에도 유선 주소가 유지되는지 | **확인함(12/4) — Pi 4도 유지됨.** 재부팅 전 두 Pi 모두 `IPv4.Configuration = [ Method=manual, … ]`, 설정 파일 `/var/lib/connman/ethernet_<MAC>_cable/settings`에 `IPv4.method=manual`, 저장 위치 `/dev/mmcblk0p5 on /var type ext4 (rw,relatime)`(디스크, tmpfs 아님). Pi 4 `reboot` 21:56:36 → 마스터 PC 1초 ping 21:56:41 끊김 → 21:57:14 원래 주소로 응답. 재부팅 뒤 `IPv4.Configuration = [ Method=manual, … ]`, `ifconfig eth0` 원래 주소, Wi-Fi `Powered = False`. Core는 예상대로 `inactive`라 체크리스트 3.2절대로 시계를 맞추고(재부팅 직후 Pi 4 21:57:04 대 마스터 PC 21:57:29) 손으로 기동 → 21:57:29 `Started` → 21:57:30 `hello (ui)` · `hello (voice)` · `hello (vision)`. `[uart:fan]` · `[uart:cook]` 첫 명령 `ERR invalid-command` 뒤 같은 초에 `ack=true`(10/20 기록과 같음). Core · profile sha256 앞 16자 재부팅 전후 같음 [실측 2026-12-04 21:54~21:58, 이수현 — 두 Pi `connmanctl` · `df` · `mount`, Pi 4 `ifconfig eth0` · `connmanctl technologies` · `journalctl -u hoodseek-safety-core -b` · `sha256sum`]. 재부팅 전 저널은 `/data/hoodseek/log/pi4-journal-1204-2154.txt`(메모리 한도로 21:03:43부터만 남아 있었음) |
| 공유기 대역이 다르거나 스위치만 있을 때 두 Pi가 통신하는지 | **해당 없음** — 전시는 우리 공유기(같은 대역)이고 스위치는 쓰지 않음(PM 결정 12/7). 스위치 구성은 해 보지 않음 |
| 스위치로 하루 돌려 끊김이 있는지 | **해 보지 않음** — 스위치를 쓰지 않음(PM 결정 12/7), 예비 스위치도 없음. 같은 방법(Core `[tcp]` 끊김과 앱 「연결 끊김」, 앱은 아래 「재현 방법」의 `events` 조회)으로 공유기 WAN 비움 66시간을 셈(아래 행) |
| 공유기가 끊기는 원인 (정인) | **시스템 로그 · 자동 재시작 설정 · 멀티탭 확인함(12/4)** — 공유기 자체 재시작, 전원 아님(위 「공유기가 왜 끊기는지」). 자동 업데이트는 끌 수 없어 WAN이 꽂혀 있으면 전시 중에도 약 1분 끊길 수 있음. **WAN을 뺀 채 66시간 무인 운영함(12/4 23:14 ~ 12/7 17:38)** — 공유기 로그 `2000 01 01` 0줄, 두 Pi `router down` · `carrier=0` · 상대 Pi 끊김 0줄, Core `NRestarts=0` · `[tcp]` 끊김 0줄, vision · voice 재시작 0, 앱 「연결 끊김」 0건 [실측, [조사 문서 §4-1](../inbox/이수현/2026-12-04-booth-router-reboot.md)]. 다만 이 공유기는 평소에도 재시작이 드물어(로그 10개월에 재부팅 24번) 「WAN을 빼면 재시작이 없다」까지는 확정하지 못함. **전시는 이 상태(WAN 비움)로 운영함(PM 결정 12/7).** 66시간은 공유기 무선을 켠 채였음 [문서 재범 #271 리뷰 12/7]. 전시는 무선도 끄기로 했으나(PM 결정 12/7) 실제로는 사흘 동안 켜 두었음 — 마스터 PC가 Wi-Fi로 붙음 [문서 수현 12/14 진술, #286 · D-073]. U+ 문의는 하지 않음(PM #260 리뷰). 원인은 위 [추정]으로 둠. WAN을 빼므로 전시 운영을 막지 않음. |

### 전시 네트워크 구성

따로 표시하지 않은 내용은 PM 결정 · 요청입니다([PM #252 리뷰 12/2](https://github.com/lambdaramji/HOOD-SEEK/pull/252#pullrequestreview-6149528606)). 장비는 **우리 공유기 — WAN 비움 · 무선 끔 · LAN 포트만**으로 정했습니다(PM 결정 12/7). 두 Pi를 이 공유기에 유선으로 물리고 WAN을 뺀 채 66시간 돌렸습니다(무선은 켠 채, 위 「남은 확인」 마지막 행, [#269 §4-1](../inbox/이수현/2026-12-04-booth-router-reboot.md)). 무선을 끈 상태와 모니터링 Mac 유선 연결은 해 보지 않았습니다. 전시 사흘(12/9 ~ 12/11)에도 무선은 켜 두었고, 부스 마스터 PC가 Wi-Fi로 붙었습니다 [문서 수현 12/14 진술, #286 · D-073 ①].

- **두 Pi 모두 유선입니다.** 전시장은 2.4/5 GHz가 붐비고, Pi 4 Wi-Fi는 공유기가 한 번 끊긴 뒤 스스로 돌아오지 못했습니다(12/2 9시간).
- **와이파이 도시락(전시 측 제공, 부스당 1대)은 인터넷 전용입니다. Pi LAN에 연결하지 않습니다.** 시스템은 인터넷이 필요 없고, 핫스팟은 유선이 없고 배터리 · 발열로 꺼지거나 기기끼리 통신을 막을 수 있습니다. 인터넷이 없으면 Pi 시계는 저절로 맞지 않으므로 부팅 뒤 PC에서 맞추는 절차는 그대로입니다 [문서 운영 체크리스트 3.2절].
- **Pi LAN:** Pi 4 · Pi 5 · 모니터링 Mac을 모두 유선으로 **하나의 장비**에 꽂습니다. 두 Pi는 이미 고정 주소라 DHCP가 필요 없고, Mac만 고정 주소로 둡니다.

| 장비 | 쓰는 법 | 근거 · 남는 위험 |
|---|---|---|
| 우리 공유기 (PM 결정 12/7) | WAN 비움 · 무선 끔 · LAN 포트만 사용 | WAN을 뺀 66시간 공유기 재시작 0회, Pi끼리 끊김 0 [실측, #269 §4-1]. 확정은 아님(위 「남은 확인」 마지막 행). 공유기가 재시작하면 유선도 그동안 끊기고 약 1분 18초 뒤 저절로 다시 붙음(12/3 시험). 전시 사흘 동안 무선은 끄지 않고 켜 두었음(D-073 ①, #286) |
| ~~스위치~~ | 쓰지 않음 | 쓸 수 있는 스위치가 없음(정인 12/7). 해 보지 않음 |

Mac 설정 [추정 — 확인: 장비에 꽂고 아래 명령]: 유선을 수동 주소 `<Mac>` · `255.255.255.0`, 라우터는 빈칸으로 둡니다. `<Mac>`은 두 Pi · 공유기와 겹치지 않는 같은 대역 주소이고, 공유기를 쓰면 DHCP가 나눠 주는 범위도 피합니다.

```sh
# Mac에서
tailscale set --accept-routes=false    # 11/6 운영 PC에서 직접 연결보다 먼저 잡힘
ifconfig | grep 'inet '                # 유선과 도시락(Wi-Fi)의 주소 대역이 다른지
route -n get <Pi4> | grep interface    # 유선 인터페이스여야 한다
route -n get <Pi5> | grep interface
```

- **Mac을 Pi LAN(유선)과 도시락(Wi-Fi)에 같이 붙일 때는 현장에서 도시락 주소 대역부터 확인합니다.** Pi LAN과 같으면 모니터링 중에는 도시락에 붙이지 않습니다.
- **Tailscale `accept-routes`는 끕니다.** 11/6 운영 PC에서 이 경로가 로컬 LAN보다 먼저 잡혔습니다 [문서 `docs/2026-11-06-demo-scenario-live.md` §6.2 「운영 PC 접속」, 실측은 운영 PC]. Mac에서도 같은지는 미확인 [추정 — 확인: 위 `route -n get`].
- **예비:** 예비 네트워크 장비는 없습니다. 공유기가 다시 켜지지 않으면 두 Pi를 랜선으로 바로 잇습니다. Pi 5에 꽂힌 선을 Pi 5 쪽에서 뽑고(Pi 5는 랜 포트가 하나), Pi 4 랜선의 공유기 쪽 끝을 그 자리에 꽂습니다. 링크가 올라오고 1.5초 안에 Core에 세 연결(ui · voice · vision)이 다시 붙었습니다 [실측 12/8 15:31 수현]. 공유기가 돌아오면 Pi 5에서 Pi 4 선을 빼 공유기에 다시 꽂고, Pi 5 선을 Pi 5에 다시 꽂습니다. 두 Pi가 이미 켜져 있을 때만 됩니다. 서비스가 부팅 때 저절로 뜨지 않아서(#46), 직결한 채 껐다 켜면 PC가 필요합니다. 랜선은 양쪽 끝을 테이프로 고정합니다(PM 결정 12/8).

### 이전 문서에서 고칠 곳

절 번호만 적은 행은 `inbox/김병직/2026-10-19-demo-operations-checklist.md`이고, 병직 담당이라 이 절에서 고치지 않습니다.

| 절 | 지금 | 고칠 내용 |
|---|---|---|
| 3.1 | 「Pi 4는 Wi-Fi 그대로다」 | Pi 4도 유선 · Wi-Fi 끔 · 원래 주소 고정 |
| 3.1 | 「이 공유기에는 두 Pi와 Tailscale 마스터 PC(수현 노트북)만 붙인다」, 운영 PC · 정인 Mac은 마스터 PC를 거침 | 전시: Pi 4 · Pi 5 · 모니터링 Mac을 장비 하나에 유선으로. 모니터링 Mac은 마스터 PC를 거치지 않음 |
| 3.1 | 「`accept-routes`가 켜져 있으면 … 마스터 PC가 켜져 있으면 그대로 쓴다」(10/23) | 전시: `accept-routes` 끔 |
| 3.1 | 「Pi 5 LAN 케이블을 양쪽 끝에서 테이프로 고정」, 여분 케이블(11/6) | 전시: 세 대의 랜선 모두 고정. 예비 네트워크 장비는 없음, 공유기가 다시 켜지지 않으면 두 Pi 직결(12/8 시험 통과)(PM 결정 12/7 · 12/8) |
| 3.2 | 「공유기 → Pi 4 → Pi 5 순서로 켠다」 | 전시도 우리 공유기(WAN 비움, 무선은 끄기로 했으나 켜 둠 — D-073 ①)라 순서는 그대로. 이 순서의 이유였던 Pi 4 Wi-Fi 거절은 유선에는 해당하지 않음 |
| `docs/hardware-facts.md` 「대체된 값」 두 보드 네트워크 | 「Pi 4는 Wi-Fi 고정 주소」 | Pi 4도 12/2부터 유선 · Wi-Fi 끔 · 원래 주소 고정 — **반영함(#260)**, §11에 12/2 · 12/3 행 추가 |
| 5장 J ①② | 「5분은 기다린다」 → Pi 4 전원을 껐다 켬 | Pi 4가 Wi-Fi일 때: 오래 기다려도 안 돌아올 수 있음(12/2 9시간). **전원을 끄기 전에 랜선을 꽂고 저널을 받음**(저널은 메모리라 끄면 사라짐) |

### 재현 방법

```sh
# Pi 5: 공유기 쪽 끊김 시각과 앱 기록
dmesg -T | grep 'eth0.*Link'
sqlite3 -readonly /data/hoodseek/app/hoodseek.db "select datetime(at_ms/1000,'unixepoch','+9 hours'), text from events where text like '%연결%' order by id desc limit 10"
# Pi 4: 꺼졌는지, Wi-Fi 상태, 판정 CSV 공백
uptime; systemctl show hoodseek-safety-core -p NRestarts; iw dev wlan0 link; connmanctl services
awk -F, 'NR>1&&$4>0{d=$2-p; if(p&&d>2000)g++; if(p&&d>m)m=d; p=$2; r++} END{print r, "gaps>2s", g+0, "max_gap_ms", m}' /data/hoodseek/log/<이번 부팅>.csv
```

## 현장 보정 — 온도 경계 3개 (#65)

`T_metric`(= `max − median`)은 실내 온도에 따라 흔들립니다. 같은 손난로 단계의 metric이 10/24 → 10/25에 0.86~1.90 낮아졌고, 손난로 최고 온도(`max`)는 −0.63~+0.71로 거의 같았습니다 [실측 #65 정인 10/25 T3-2 중간, 실내 21.8 → 23.0 °C]. 그래서 **리허설·시연 직전, 시연 자리에서** 손난로 단계를 다시 재고 `P_T_mid`·`P_T_high`·`P_T_danger` 세 값만 기기 profile에서 고칩니다. Core는 SIGHUP으로 profile을 다시 읽으므로 재시작하지 않습니다(BRD TR-POL-10, `safety_core/src/main.cpp`).

- 바꾸는 것은 이 세 값뿐입니다. 다른 키·코드·손난로 단계 온도(약불 45 · 중불 50 · 강불 55 · 화재위험 65 °C)는 바꾸지 않습니다.
- 저장소의 `profiles/default.json`은 그대로 둡니다. 현장 값은 그날 그 자리의 값이라 기록으로만 남깁니다.
- G7 코드 프리즈 뒤(시연 당일 포함)에도 이 절차는 허용합니다 (PM 제안 2026-10-25, #138 리뷰로 합의). 조건: 세 키만 · 그날 그 자리에서 잰 값과 아래 계산식, 여유 > 0일 때만 · 전·후 sha256과 값 기록 · **시연 중이 아니라 리허설 직전에** (정인 #138 리뷰).

### 1. 측정

준비: 손난로 충전(10/25 65 °C 단계가 배터리 방전으로 무효), 박스·카메라·인덕션은 고정 상태 그대로, Core·vision 켬, 실내 온도 기록. 사람은 조리대 앞에 있습니다 — presence가 absent·unknown이면 중불부터 팬이 3단이 됩니다.

| 단계 | 손난로 | 팬 |
|---|---|---|
| 약불 | 45 °C | 1 |
| 중불 | 50 °C | 2 |
| 강불 | 55 °C | 3 |
| 화재위험 | 65 °C | 3 |

손난로를 냄비 자리에 넣고 최근 30 s metric 변동이 0.6 이하가 되면(「안정」) 그때부터 180 s를 셉니다. 기록·요약은 #122 T3와 같습니다.

```bash
# Mac에서. PI4 = Pi 4 주소(저장소에 적지 않음)
ssh root@$PI4 'journalctl -u hoodseek-safety-core -o short-unix -f' > core.log   # 측정 내내
# events.csv: 「안정 45」「끝 45」처럼 Pi 시각(date +%s)으로 한 줄씩
python3 inbox/정정인/2026-10-24-incense-matrix/tools/t3_summary.py <측정 폴더>
```

### 고정 기준 `P_T_ref_c` (선택 키 — PM 채택 11/5, 11/6 시연에 씀, D-069)

`T_metric`이 실내 온도에 흔들리는 것은 중앙값(배경) 때문입니다. 손난로 최고 온도(`max`)는 10/24 → 10/25에 단계마다 1.1 °C 안에 머물렀고, 같은 기간 metric은 0.8–2.7 움직였습니다(11/2에는 앞 회차 남은 열로 55 °C 최고가 세 회차 45.96–48.21 °C로 벌어졌습니다 — 회차 사이 박스를 식힙니다) [실측 `inbox/정정인/2026-11-02-thermal-fixed-ref/README.md`]. profile에 `P_T_ref_c`(°C)를 넣으면 Core는 `T_metric = max(0, T_max − P_T_ref_c)`로 셉니다. 키가 없거나 `null`이면 지금처럼 `T_max − T_median`입니다(저장소 기본 profile에는 없음). 11/6 시연에 쓴 값은 기록용 [`profiles/demo-2026-11-06.json`](../profiles/demo-2026-11-06.json)에 있습니다(D-069).

- 세 경계는 같은 기준으로 다시 정합니다: 중불·강불 = (아래 단계 `max` 최대 + 위 단계 `max` 최소) / 2 − `P_T_ref_c`, 둘째 자리 내림. 10/24·10/25 합친 값은 `P_T_ref_c` 23.0에서 `P_T_mid` 17.46 · `P_T_high` 21.88 (여유 1.32 · 1.23).
- 위험급 `P_T_danger`는 가운데(50.59 °C)가 아니라 **최고 49.5 °C = 26.50**으로 둡니다(PM 11/2). E2E 3회차처럼 과한 연기가 먼저 오는 회차는 과열 경고가 늦어진 만큼 차단도 늦어지기 때문입니다 — 재생에서 50.59 °C면 3회차 위험이 +23.5 s, 49.5 °C면 +4.0 s 밀립니다. 55 °C 손난로와의 여유는 11/2 최고 48.21 °C 기준 **1.29 °C**입니다(10/24·10/25 최고 47.32 °C 기준이면 2.18 °C).
- 강불 경계(최고 44.88 °C)도 11/2 55 °C 1·2회차 최고 46.01 · 45.96 °C와 1.08 °C 차이입니다. 대회장이 더 추우면 L3가 강불까지 못 갈 수 있어 11/3 벤치에서 같이 봅니다.
- 이 키를 넣은 뒤에는 실내 온도가 바뀌어도 세 경계를 다시 재지 않아도 됩니다. 시연 자리에서는 55 °C 손난로 한 번으로 `high`인지만 확인합니다.
- state `thermal.metric`도 같은 값(`T_max − P_T_ref_c`, 0 미만은 0)이 되어 화면 「온도차」와 기준선이 그대로 맞습니다. 앱 파서와 계약은 metric ≥ 0만 받으므로 Core가 0에서 막습니다. 계약 설명은 `contract-change` 라벨로 고칩니다(`v`는 그대로).

넣기 전 백업과 되돌리기 (Pi 4):

```bash
# 넣기 전 — 지금 실행본·profile을 해시 이름으로 남김
cd /data/share/usr/atlas/services/com.atlas.HoodSeekSafetyCore1 && cp safetycore safetycore.bak-$(sha256sum safetycore | cut -c1-8)
cd /data/hoodseek && cp profile.json profile.json.bak-$(sha256sum profile.json | cut -c1-8)
# 되돌리기 ① profile만: P_T_ref_c 줄을 지우고 세 경계를 백업 값으로 → SIGHUP (재시작 없음)
cd /data/hoodseek && cp -p profile.json.bak-<해시8> profile.json.tmp && mv profile.json.tmp profile.json && systemctl kill -s HUP hoodseek-safety-core
# 되돌리기 ② 실행본까지: 도는 중인 실행 파일은 cp로 덮지 않고(Text file busy) tmp를 거쳐 mv → 재시작 (부팅 유예부터 다시 시작)
cd /data/share/usr/atlas/services/com.atlas.HoodSeekSafetyCore1 && cp -p safetycore.bak-a08d4378 safetycore.tmp && mv safetycore.tmp safetycore && systemctl restart hoodseek-safety-core
```

새 실행본은 `P_T_ref_c`가 없으면 지금과 같으므로, profile만 되돌려도(①) 판정은 10/27과 같습니다. 옛 실행본(`a08d4378`)은 이 키를 모르고 무시합니다(로더가 아는 키만 읽음). 그래서 ②로 실행본을 되돌릴 때는 **①로 profile도 함께** 되돌립니다 — 새 경계(max 기준)를 옛 실행본이 max − median으로 읽으면 단계가 틀어집니다.

### 0. 키 이름 옮기기 + 고양이 감시 키 더하기 (D-059·D-060·D-065, 새 Core를 처음 올릴 때 한 번)

state v 3 Core는 프로파일 키를 새 이름으로 읽고, 고양이 감시 `P_cat_absent_s`(D-060)도 읽습니다. 옛 이름이 남았거나 새 키가 없는 `profile.json`이면 키 누락으로 로드를 거부하고 fault(팬 3·인덕션 0)로 시작합니다. **새 Core 바이너리를 바꾸기 전에** 값은 그대로 두고 키 이름만 옮긴 뒤 `P_cat_absent_s` 한 줄을 더하고, D-065 두 값(`P_cat_absent_s` 5.0 · `P_person_score` 0.5)을 맞춥니다. 이미 새 Core인 기기에서 다시 돌려도 이 두 값만 바뀝니다.

```bash
ssh root@$PI4 'cd /data/hoodseek && cp profile.json profile.json.bak-$(sha256sum profile.json | cut -c1-8) && sed -i \
  -e "s/\"P_T_caution\"/\"P_T_mid\"/" -e "s/\"P_T_warn\"/\"P_T_high\"/" \
  -e "s/\"P_fan_min_caution\"/\"P_fan_min_mid\"/" -e "s/\"P_fan_min_warning\"/\"P_fan_min_high\"/" \
  -e "s/\"P_ind_max_warning\"/\"P_ind_max_absent\"/" profile.json && \
  { grep -q "\"P_cat_absent_s\"" profile.json || sed -i "s/\"P_absent_s\": *\([0-9.]*\),/\"P_absent_s\": \1, \"P_cat_absent_s\": 5.0,/" profile.json; } && \
  sed -i -e "s/\"P_cat_absent_s\": *[0-9.]*/\"P_cat_absent_s\": 5.0/" -e "s/\"P_person_score\": *[0-9.]*/\"P_person_score\": 0.5/" profile.json && \
  grep -c "\"P_T_caution\"\|\"P_T_warn\"\|\"P_fan_min_caution\"\|\"P_fan_min_warning\"\|\"P_ind_max_warning\"" profile.json; grep -o "\"P_cat_absent_s\": *[0-9.]*\|\"P_person_score\": *[0-9.]*" profile.json; sha256sum profile.json'
```

- `grep -c`(옛 키 5개를 셈)는 `0`, 그다음은 `"P_cat_absent_s": 5.0`·`"P_person_score": 0.5` 두 줄이어야 합니다. 두 번 돌려도 키가 겹치지 않고, 앞서 3·4.4로 넣었던 profile도 5.0으로 바뀝니다. 값은 D-065(PM 10/27)입니다: `P_person_score` 0.5는 빈 박스 바닥 사람 오탐(최고 0.457)을 없애는 값, `P_cat_absent_s` 5.0 s는 0.5에서 사람·인형 같이 박스 안을 다시 잰 값(설계서 §3.4 — 규칙값 7.0과 다른 이유도 거기). 그 전 4.4 s는 0.35에서 2.36 s + 2 s였습니다(D-060). 옛 Core는 새 키를 모르므로, **되돌릴 때는 바이너리와 함께 `profile.json.bak-…`도 되돌립니다.**
- 값(오늘 현장 보정 16.47 · 21.51 · 25.36 등)은 바뀌지 않습니다. 옮긴 뒤 sha256을 #67에 남깁니다.

### 2. 계산

경계 = (아래 단계 metric 최대 + 위 단계 metric 최소) / 2, 소수 둘째 자리까지 남기고 내림(예: 19.185 → 19.18). 여유 = (위 단계 최소 − 아래 단계 최대) / 2.

| 키 | 아래 단계 최대 | 위 단계 최소 |
|---|---|---|
| `P_T_mid` (중불) | 45 °C | 50 °C |
| `P_T_high` (강불) | 50 °C | 55 °C |
| `P_T_danger` | 55 °C | 65 °C |

- 여유가 0 이하(두 단계 범위가 겹침)면 그 경계로는 단계를 가를 수 없습니다. 고치지 말고 기존 값을 그대로 두고 PM에게 알립니다.
- `P_T_mid`는 빈 상태 + 손 뻗기 최대 9.36(#64 S1)보다 커야 합니다.

### 3. 적용과 확인

```bash
ssh root@$PI4 'cd /data/hoodseek && cp profile.json profile.json.bak-$(sha256sum profile.json | cut -c1-8)'
scp root@$PI4:/data/hoodseek/profile.json .       # Mac에서 세 값만 고침
python3 -m json.tool profile.json >/dev/null      # JSON 형식 확인
scp profile.json root@$PI4:/data/hoodseek/profile.json
ssh root@$PI4 'systemctl kill -s HUP hoodseek-safety-core && sha256sum /data/hoodseek/profile.json'
```

- Core 로그에 `[core] SIGHUP: profile 재로드`가 찍히고 state `thresholds`의 `t_mid`·`t_high`·`t_danger`가 새 값이면 적용된 것입니다. 화면 지표 카드의 기준값도 state 값을 그대로 씁니다.
- `[core] SIGHUP: profile 재로드 실패 (…) — 이전 값 유지`가 나오면 Core는 이전 값으로 계속 돕니다. 순서(`P_T_mid < P_T_high < P_T_danger`)와 숫자 형식을 확인합니다.
- 되돌리기: `profile.json.bak-…`을 `profile.json`으로 복사하고 다시 SIGHUP.
- 기록(#67 또는 시연 기록): 실내 온도, 단계별 metric 평균(범위), 새 값 3개와 여유, profile sha256 전·후.

### 4. 현장 보정 기록

방 온도에 따라 같은 손난로의 metric(최고 − 중앙)이 달라져서 경계가 날마다 바뀐다. 저장소 `profiles/default.json`(16.99 · 21.86 · 27.07, D-056)은 기준값으로 두고, 시연장에서는 이 절차로 다시 잰다(PM 10/27). 장면 median은 실내 온도계 대신 적은 열화상 중앙값이다.

| 언제 | `P_T_mid` · `P_T_high` · `P_T_danger` | 여유(mid · high) | 장면 median | profile sha256 | 근거 |
|---|---|---|---|---|---|
| 10/26 오전(M2 1차 뒤)–21:20 | 16.47 · 21.51 · 25.36 | — · 0.73 | — | `e24e6b17…` → `ad4ef948…`(18:39 §0 키 이름 옮기기, 값 같음) | [실측 정인] 10/26 오전 보정(#67), E2E 1회차 머리말 |
| 10/26 21:20–22:26 | 15.34 · 18.83 · 25.36 | 1.41 · 1.61 | 23.94–24.66 | `13cacf94…` | [실측 정인] 보정 기록(#67) |
| 10/27 13:26–13:51 | 17.94 · 22.22 · 25.36 | 2.02 · 0.88 | 22.38–23.40 | `abac4294…` | [실측 정인] 보정 기록(#67) — 강불 여유 0.88로 세 번 중 가장 작아 50 °C·55 °C가 가까움. 55 °C 최대 23.86과 `P_T_danger` 사이가 1.50으로 줄어, 방이 더 시원하면 55 °C에서 과열 warning이 날 수 있음 [추정 — 확인: M3·M8에서 `TEMP_DANGER`가 안 뜨는지] |

## 인덕션 음성 목표 단수 후보 배포 (#182, 배포 순서)

> **11/3 (D-067, #223): 4·5단계(새 voice-node)는 하지 않는다.** main voice-node가 기기 실행본 `70839f9c`와 같은 v1 7종 코드로 되돌아갔다. 2·3단계의 앱(state v4 수신)·Core(voice v1·2 수신)는 #186(`dec8005`)이 든 기기 빌드(앱 main `20da850`, Core main `5d46120` — 10/27 배포 기록 [#72 6435037453](https://github.com/lambdaramji/HOOD-SEEK/issues/72#issuecomment-6435037453))에 이미 있어 되돌리지 않는다 [문서 `git merge-base --is-ancestor dec8005 20da850`·`5d46120` 둘 다 참]. 다시 넣는 조건은 [`voice_node/README.md`](../voice_node/README.md) 「인덕션 단수 지정(IND_SET) 되돌림」. 11/6 결선 당일 점검에서 운영 voice가 `70839f9c`임을 확인했다 [실측 정인 당일 점검 스크립트, #230 [6743348666](https://github.com/lambdaramji/HOOD-SEEK/issues/230#issuecomment-6743348666)].

이 절은 새 후보의 배포 순서이며 운영 적용 완료를 뜻하지 않는다. `voice IND_SET`은 v2, Core state는 v4로 바뀐다. 기존 실행본의 필수5종 성적을 새 실행본 승인으로 재사용하지 않는다.

1. #186의 PM 계약·문구 승인과 요청 리뷰어 전원 승인을 확인한다. 운영 발행은 아래 현장 확인 뒤 허용한다.
2. state v1·2·3·4를 받는 Flutter를 먼저 배포하고 기존 Core(state v3) 연결을 확인한다.
3. 기존 파일을 백업한 뒤 voice v1·2 수신·state v4 Core를 배포한다. 앱 수신과 기존 터치·필수5종 회귀를 확인한다.
4. 새 voice-node는 기본 발행 끔으로 배포한다. 수동 기동·ReSpeaker 입력 검증·모델/바이너리 해시 고정은 기존 절차를 따른다.
5. 새 구성의 현장 부정 시험(비명령·실제 주변음)과 새 음원의 실제 스피커→마이크 재유입·PM 청취를 확인한다. 이후 승인한 범위에서만 발행한다. 이 PR의 문자열·단위 검사는 현장 시험을 대신하지 않는다.

되돌릴 때는 voice를 먼저 멈추고 이전 voice/Core 실행본·설정을 복구한다. 새 앱은 이전 state v3를 계속 받는다. 앱·Core·voice의 수동 기동 정책과 안전 허가·만료는 바꾸지 않는다.
