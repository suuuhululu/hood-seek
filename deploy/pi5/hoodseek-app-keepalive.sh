#!/bin/sh
# HOOD&SEEK 앱 자동 재실행 (Pi 5, BusyBox sh) — PM 승인 2026-12-07
#
# ATLAS 창 관리자는 화면 아래→위 가장자리 스와이프를 「앱 닫기」로 처리하고 끌 설정이 없다
# (atlas-input.so 고정). 관람객이 앱을 닫으면 1초 간격으로 확인해 다시 켠다.
#
# - 멈춤 파일($PAUSE)이 있으면 다시 켜지 않는다. 앱을 일부러 끄는 절차는 모두 이 파일부터 만든다.
#     touch /data/hoodseek/keepalive/pause   # 멈춤
#     rm /data/hoodseek/keepalive/pause      # 다시 감시
# - 스와이프가 아닌 원인(cause=other)으로 $WINDOW_S초 안에 $MAX_RELAUNCH번 다시 켰는데 또 닫히면
#   멈춤 파일을 스스로 만들고 멈춘다(켜지자마자 꺼지는 빌드에서 기동음이 반복되지 않게).
#   관람객 스와이프(cause=swipe)는 몇 번이든 다시 켜고 이 횟수에 넣지 않는다 (PR #279 리뷰).
# - 다시 켠 시각과 직전 닫힘 원인을 $LOG에 한 줄씩 남긴다.
#     cause=swipe  창 관리자 「Close foreground app」(아래→위 스와이프 등)
#     cause=other  그 밖(앱 비정상 종료, 앱 관리자 Stop 등)
# - 앱 상태가 Stopped일 때만 Start를 보낸다. Running·Starting 등에는 아무것도 하지 않아 두 번 띄우지 않는다.

APP=${APP:-com.atlas.app.hood_seek}
DIR=${KEEPALIVE_DIR:-/data/hoodseek/keepalive}
PAUSE=$DIR/pause
LOG=$DIR/relaunch.log
MAX_RELAUNCH=${MAX_RELAUNCH:-3}
WINDOW_S=${WINDOW_S:-60}

AM="com.atlas.AppManager1 /com/atlas/AppManager1 com.atlas.AppManager1"
mkdir -p "$DIR"
log() { echo "$(date '+%Y-%m-%d %H:%M:%S') $*" >> "$LOG"; }

log "start pid=$$ app=$APP max=$MAX_RELAUNCH/${WINDOW_S}s"
recent=""
paused=0
while :; do
  sleep 1
  if [ -e "$PAUSE" ]; then
    [ $paused = 0 ] && log "paused ($(head -n 1 "$PAUSE" 2>/dev/null))"
    paused=1
    continue
  fi
  if [ $paused = 1 ]; then
    log "resumed"
    paused=0
    recent=""
  fi

  st=$(busctl call $AM GetStatus s "$APP" 2>/dev/null) || continue
  case "$st" in
    *'"state" s "Stopped"'*) ;;
    *) continue ;;
  esac

  if journalctl --since -5s --no-pager -o cat 2>/dev/null | grep -q "Close foreground app $APP"; then
    cause=swipe
  else
    cause=other
  fi

  now=$(date +%s)
  kept=""
  n=0
  for t in $recent; do
    if [ $((now - t)) -lt "$WINDOW_S" ]; then
      kept="$kept $t"
      n=$((n + 1))
    fi
  done
  recent=$kept
  if [ $cause = other ] && [ $n -ge "$MAX_RELAUNCH" ]; then
    echo "auto: ${n} relaunches within ${WINDOW_S}s $(date '+%Y-%m-%d %H:%M:%S')" > "$PAUSE"
    log "limit: $n relaunches (cause=other) within ${WINDOW_S}s, created pause file"
    continue
  fi

  if busctl call $AM Start s "$APP" >/dev/null 2>&1; then
    if [ $cause = other ]; then
      recent="$recent $now"
      n=$((n + 1))
    fi
    log "relaunch cause=$cause other=$n/${WINDOW_S}s"
    # 앱이 Stopped를 벗어날 때까지(최대 5초) 다시 보내지 않는다
    i=0
    while [ $i -lt 10 ]; do
      sleep 0.5
      busctl call $AM GetStatus s "$APP" 2>/dev/null | grep -q '"state" s "Stopped"' || break
      i=$((i + 1))
    done
  else
    log "start failed cause=$cause"
  fi
done
