#!/bin/bash
# HOOD&SEEK 마감 — 끄기 전 기록 백업 · 서비스 정지 · Pi 전원 끄기 (매뉴얼 「마감」)
#   bash ~/booth/hs-close.sh
# 순서는 12/8 종료와 같다: 앱 자동 재실행 → 앱 → voice · vision → Pi 5 기록 → Core 정지 → Pi 4 기록 → Pi 5 · Pi 4 끄기.
# Core를 멈추면 3초 안에 ESP32 fail-safe로 팬 3단 · 쿡탑 OFF+잠금이 된다(불변식 ③). ESP32 전원을 끌 때까지 정상이다.
. "$(dirname "$0")/hs-env.sh"
LOG="$LOGDIR/close-$(date +%m%d-%H%M%S).log"
B="$HSDIR/backup/$(date +%Y%m%d)-close"
exec > >(tee -a "$LOG") 2>&1

step "0. 네트워크"; need_net
on4 true && on5 true || { echo "!! Pi에 접속하지 못했습니다. 전원 · 랜선을 확인하세요."; exit 1; }
read -r -p "전시를 마감하고 시스템을 끕니다. 진행할까요? (y/N) " a; [ "$a" = y ] || { echo "취소"; exit 0; }
mkdir -p "$B"; echo "백업 폴더: $B"

step "1. Pi 5 — 앱 자동 재실행 · 앱 · vision · voice 끄기"
on5 "systemctl stop hoodseek-app-keepalive; echo keepalive \$(systemctl is-active hoodseek-app-keepalive)
busctl call $AM Stop s $APP >/dev/null; i=0; while [ \$i -lt 20 ]; do busctl call $AM GetStatus s $APP | grep -q '\"state\" s \"Stopped\"' && break; sleep 0.5; i=\$((i+1)); done
echo app \$(busctl call $AM GetStatus s $APP | grep -o '\"state\" s \"[A-Za-z]*\"')
systemctl stop hoodseek-voice-node hoodseek-vision-node; echo voice·vision \$(systemctl is-active hoodseek-voice-node hoodseek-vision-node | tr '\n' ' ')"

step "2. Pi 5 기록 백업"
on5 'cat /data/hoodseek/app/hood-care.json' > "$B/pi5-hood-care.json"
on5 'cat /data/hoodseek/keepalive/relaunch.log' > "$B/pi5-relaunch.log"
on5 'journalctl -b --no-pager -o short-iso' > "$B/pi5-journal.txt"
cat "$B/pi5-hood-care.json"; echo; wc -l "$B/pi5-relaunch.log" "$B/pi5-journal.txt"

step "3. Pi 4 — Core 끄기 · 판정 기록 백업"
on4 'systemctl stop hoodseek-safety-core; echo core $(systemctl is-active hoodseek-safety-core); sync'
on4 'journalctl -u hoodseek-safety-core -b --no-pager -o short-precise' > "$B/pi4-core-journal.txt"
on4 'cd /data/hoodseek/log && L=$(find . -name "*.csv" -mmin -1440 | sed "s|^\./||"); [ -n "$L" ] && sha256sum $L' > "$B/pi4-csv.sha256"
for f in $(awk '{print $2}' "$B/pi4-csv.sha256"); do on4 "gzip -c /data/hoodseek/log/$f" | gunzip -c > "$B/$f"; done
if [ -s "$B/pi4-csv.sha256" ] && (cd "$B" && sha256sum -c pi4-csv.sha256 2>/dev/null || shasum -a 256 -c pi4-csv.sha256); then
  mark "OK   판정 기록 백업 · 해시 일치"
else mark "FAIL 판정 기록 백업 확인 필요 (Pi 4는 끄지 않음)"; NOOFF4=1; fi
ls -l "$B"

step "4. Pi 전원 끄기"
read -r -p "Pi 5 · Pi 4 전원을 끕니다. 진행할까요? (y/N) " a
if [ "$a" = y ]; then
  on5 'sync; nohup sh -c "sleep 1; systemctl poweroff" >/dev/null 2>&1 &'
  [ -z "$NOOFF4" ] && on4 'sync; nohup sh -c "sleep 1; systemctl poweroff" >/dev/null 2>&1 &'
  sleep 25
  alive "${PI5#root@}" && mark "FAIL Pi 5 아직 응답" || mark "OK   Pi 5 꺼짐"
  if [ -z "$NOOFF4" ]; then alive "${PI4#root@}" && mark "FAIL Pi 4 아직 응답" || mark "OK   Pi 4 꺼짐"; fi
else mark "INFO Pi 전원은 켜 둠"; fi

step "요약"; echo "$RESULT"
echo; echo "로그: $LOG  ·  백업: $B"
echo "이제 손으로: ESP32 2대 전원 → 공유기 전원 → 멀티탭 스위치 끔 (매뉴얼 「마감」 3)."
