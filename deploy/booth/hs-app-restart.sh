#!/bin/bash
# HOOD&SEEK 앱 다시 켜기 — 화면이 검정 · 홈 · 멈춤일 때 (매뉴얼 「전시 중」)
#   bash ~/booth/hs-app-restart.sh
# 앱만 껐다 켠다. Core · vision · voice는 건드리지 않는다. 앱 자동 재실행이 꺼져 있으면 켠다.
. "$(dirname "$0")/hs-env.sh"
LOG="$LOGDIR/app-restart-$(date +%m%d-%H%M%S).log"
exec > >(tee -a "$LOG") 2>&1
step "0. 네트워크"; need_net; on5 true || { echo "!! Pi 5에 접속하지 못했습니다."; exit 1; }
step "1. 앱 껐다 켜기"
on5 "K=\$(systemctl is-active hoodseek-app-keepalive); echo \"자동 재실행: \$K\"
busctl call $AM Stop s $APP >/dev/null; sleep 3
[ \"\$K\" = active ] || busctl call $AM Start s $APP >/dev/null
sleep 5; busctl call $AM GetStatus s $APP | grep -o '\"state\" s \"[A-Za-z]*\"'
if [ \"\$K\" != active ]; then [ -e /data/hoodseek/keepalive/pause ] && { echo \"멈춤 파일 지움: \$(cat /data/hoodseek/keepalive/pause)\"; rm /data/hoodseek/keepalive/pause; }
  systemctl daemon-reload && systemctl start hoodseek-app-keepalive; echo \"자동 재실행 → \$(systemctl is-active hoodseek-app-keepalive)\"; fi
tail -n 2 /data/hoodseek/keepalive/relaunch.log"
step "2. 스피커"
on5 'D=$(busctl get-property com.atlas.AudioManager1 /com/atlas/AudioManager1 com.atlas.AudioManager1 ActiveOutputDevice); case "$D" in *usb_speaker*) ;; *) busctl call com.atlas.AudioManager1 /com/atlas/AudioManager1 com.atlas.AudioManager1 SetActiveOutputDevice o /com/atlas/AudioManager1/Device/usb_speaker; echo "→ usb_speaker로 바꿈";; esac; busctl get-property com.atlas.AudioManager1 /com/atlas/AudioManager1 com.atlas.AudioManager1 ActiveOutputDevice'
echo; echo "화면에 앱이 다시 떴는지 보세요. 로그: $LOG"
