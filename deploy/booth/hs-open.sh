#!/bin/bash
# HOOD&SEEK 오픈 — 전원을 순서대로 켠 뒤 마스터 PC에서 실행 (매뉴얼 「오픈」)
#   bash ~/booth/hs-open.sh
# 순서는 12/8 boot.sh와 같고(운영 체크리스트 4.2), 12/9에 빠졌던 앱 자동 재실행을 확인 항목으로 둔다.
. "$(dirname "$0")/hs-env.sh"
LOG="$LOGDIR/open-$(date +%m%d-%H%M%S).log"
exec > >(tee -a "$LOG") 2>&1

step "0. 네트워크"; need_net
step "1. Pi 접속 기다림 (최대 3분씩)"; wait_pi 4 || exit 1; wait_pi 5 || exit 1

step "2. Pi 4 — 시계 · Core"
on4 "date -s @$(date +%s) >/dev/null; date"
S=$(on4 'systemctl daemon-reload && systemctl start hoodseek-safety-core; systemctl is-active hoodseek-safety-core'); echo "$S"
[ "$S" = active ] && mark "OK   Core active" || mark "FAIL Core not active"
on4 'ls -l /dev/null' | grep -q '^c' && mark "OK   Pi 4 /dev/null 장치" || mark "FAIL Pi 4 /dev/null 일반 파일"

step "3. Pi 5 — 시계 · 화면(EDID)"
on5 "date -s @$(date +%s) >/dev/null; date"
on5 'ls -l /dev/null' | grep -q '^c' && mark "OK   Pi 5 /dev/null 장치" || mark "FAIL Pi 5 /dev/null 일반 파일"
B=$(on5 'cat /sys/class/drm/card*-HDMI-A-1/edid 2>/dev/null | wc -c' | tr -d ' '); echo "EDID 바이트: $B"
if [ "${B:-0}" -ge 128 ] 2>/dev/null; then mark "OK   EDID ${B} B"; else
  on5 'mount | grep -q debugfs || mount -t debugfs none /sys/kernel/debug; cat /data/edid-1920x1080.bin > /sys/kernel/debug/dri/0/HDMI-A-1/edid_override; systemctl restart window-manager.service'
  sleep 6; mark "INFO EDID 0 B → 1080p EDID 넣고 window-manager 재시작"
fi
on5 'head -n 1 /sys/class/drm/card*-HDMI-A-1/modes'

step "4. Pi 5 — vision · voice"
S=$(on5 'systemctl start hoodseek-vision-node hoodseek-voice-node; sleep 8; systemctl is-active hoodseek-vision-node hoodseek-voice-node'); echo "$S"
[ "$(echo "$S" | grep -cx active)" = 2 ] && mark "OK   vision · voice active" || mark "FAIL vision/voice 확인 필요"

step "5. Pi 5 — 앱 · 자동 재실행 · 스피커"
S=$(on5 "busctl call $AM GetStatus s $APP | grep -q '\"state\" s \"Stopped\"' && busctl call $AM Start s $APP >/dev/null; sleep 5; busctl call $AM GetStatus s $APP | grep -o '\"state\" s \"[A-Za-z]*\"'"); echo "$S"
echo "$S" | grep -q Running && mark "OK   앱 Running" || mark "FAIL 앱 Running 아님"
S=$(on5 'if [ -e /data/hoodseek/keepalive/pause ]; then echo "멈춤 파일 지움: $(cat /data/hoodseek/keepalive/pause)"; rm /data/hoodseek/keepalive/pause; fi; systemctl daemon-reload && systemctl start hoodseek-app-keepalive; systemctl is-active hoodseek-app-keepalive'); echo "$S"
echo "$S" | tail -n 1 | grep -qx active && mark "OK   앱 자동 재실행 active" || mark "FAIL 앱 자동 재실행 active 아님"
sleep 3
S=$(on5 'D=$(busctl get-property com.atlas.AudioManager1 /com/atlas/AudioManager1 com.atlas.AudioManager1 ActiveOutputDevice); case "$D" in *usb_speaker*) ;; *) busctl call com.atlas.AudioManager1 /com/atlas/AudioManager1 com.atlas.AudioManager1 SetActiveOutputDevice o /com/atlas/AudioManager1/Device/usb_speaker; echo "→ usb_speaker로 바꿈";; esac; busctl get-property com.atlas.AudioManager1 /com/atlas/AudioManager1 com.atlas.AudioManager1 ActiveOutputDevice'); echo "$S"
echo "$S" | tail -n 1 | grep -q usb_speaker && mark "OK   스피커 usb_speaker" || mark "FAIL 스피커 확인 필요"
on5 'cat /data/hoodseek/app/hood-care.json; echo'

step "6. Core 연결 3개 · ESP32 응답 (최대 60초)"
for i in $(seq 1 12); do
  n=$(on4 'journalctl -u hoodseek-safety-core -b --no-pager -o cat | grep -oE "hello \((ui|vision|voice)\)" | sort -u | wc -l' | tr -d ' ')
  [ "$n" = 3 ] && break; sleep 5
done
[ "$n" = 3 ] && mark "OK   Core 연결 ui · vision · voice" || mark "FAIL Core 연결 ${n}/3"
ST=$(on4 'journalctl -u hoodseek-safety-core --since -3s --no-pager -o cat | grep "\[state\]" | tail -n 1')
echo "$ST" | grep -oE '"(hazard|presence|lock)":"[a-z_]*"|"fan":\{[^}]*\}|"induction":\{[^}]*\}'
echo "$ST" | grep -qE '"fan":\{[^}]*"ack":true' && mark "OK   팬 ESP32 응답" || mark "FAIL 팬 ESP32 응답 없음 → 팬 ESP32 전원 · 선"
echo "$ST" | grep -qE '"induction":\{[^}]*"ack":true' && mark "OK   쿡탑 ESP32 응답" || mark "FAIL 쿡탑 ESP32 응답 없음 → 쿡탑 ESP32 전원 · 선"

step "7. 터치 · 카메라 · 마이크 USB (켠 뒤 90초 · PM 12/8)"
UP=$(on5 "cut -d. -f1 /proc/uptime"); [ "${UP:-0}" -lt 90 ] 2>/dev/null && { echo "Pi 5 부팅 ${UP}s — 90s까지 기다림"; sleep $((90 - UP)); }
E=$(on5 'dmesg | grep -iE "over-current|HC died|not responding|error -71" | tail -n 20'); echo "$E"
[ -n "$E" ] && mark "FAIL USB 오류 줄 있음 → 터치 USB만 허브로 옮길 것" || mark "OK   USB 오류 0"
U=$(on5 lsusb); echo "$U"
for d in "27c0:0858 터치" "045e:0810 카메라" "2886:0019 마이크(ReSpeaker)"; do
  echo "$U" | grep -q "${d%% *}" && mark "OK   ${d#* } USB 보임" || mark "FAIL ${d#* } USB 안 보임 → 선 다시 꽂기"
done

step "8. 판 · 해시 검사 (읽기 전용)"
bash "$HSDIR/hs-check.sh" | sed -n '/^=== .*요약/,$p'

step "요약"; echo "$RESULT"
echo; echo "로그: $LOG"
echo "화면에 앱이 1080p로 떠 있고 터치 · 음성 「하이엘지, 후드 약풍」이 되는지 보면 오픈 끝."
