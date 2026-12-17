#!/bin/sh
# 주말 무인 네트워크 기록 (임시, 12/4~12/7). BusyBox sh용.
# 사용: netwatch.sh <역할> <출력폴더> <이름=주소>...
#   환경변수 UNITS="유닛 …"  — 60초마다 is-active를 적고, 그 유닛 저널을 따로 저장
#            PROCS="이름 …"  — 60초마다 pidof 결과를 적음
# 남기는 것 (모두 <출력폴더>, 재부팅해도 남는 /data 아래):
#   net-<역할>.log      1초 ping·eth0 링크가 바뀔 때 한 줄, 60초마다 alive 한 줄
#   journal-<역할>.log  UNITS 저널에서 [state]·audio_level을 뺀 줄 (Pi 저널은 메모리라 사라짐)
# 각 줄의 up=는 /proc/uptime(초). 인터넷이 없으면 Pi 시계가 틀어지므로 시각 대조는 up=로 한다.
ROLE=$1; OUT=$2; shift 2
TARGETS="$*"
mkdir -p "$OUT" || exit 1
LOG="$OUT/net-$ROLE.log"
JLOG="$OUT/journal-$ROLE.log"
TMP=/tmp/netwatch-$ROLE
mkdir -p "$TMP"

up() { cut -d' ' -f1 /proc/uptime; }
log() { echo "$(date '+%F %T') up=$(up) $*" >> "$LOG"; }
carrier() { c=$(cat /sys/class/net/eth0/carrier 2>/dev/null); echo "${c:-0}"; }

if [ -n "$UNITS" ]; then
  JARGS=""; for u in $UNITS; do JARGS="$JARGS -u $u"; done
  ( while :; do
      journalctl -f -n 0 -o short-iso $JARGS 2>&1 \
        | awk '!/\[state\]|audio_level/ { print; fflush() }' >> "$JLOG"
      echo "$(date '+%F %T') netwatch: journalctl 다시 시작" >> "$JLOG"; sleep 2
    done ) &
fi

log "start role=$ROLE targets=$TARGETS units=$UNITS procs=$PROCS boot=$(uptime -s)"
c_prev=$(carrier); c_since=$(up)
log "eth0 carrier=$c_prev"
for t in $TARGETS; do eval "s_${t%%=*}=init; t_${t%%=*}=$(up)"; done
last_alive=0

while :; do
  pids=""
  for t in $TARGETS; do
    ( ping -c1 -W1 "${t#*=}" >/dev/null 2>&1 && echo up || echo down ) > "$TMP/${t%%=*}" &
    pids="$pids $!"
  done
  wait $pids   # 그냥 wait면 뒤에서 도는 저널 기록까지 기다려 멈춘다
  now=$(up); now_i=${now%.*}
  for t in $TARGETS; do
    n=${t%%=*}; s=$(cat "$TMP/$n")
    eval "p=\$s_$n; since=\$t_$n"
    if [ "$s" != "$p" ]; then
      log "$n $s (직전 $p $(awk "BEGIN{printf \"%.0f\", $now-$since}") s)"
      eval "s_$n=$s; t_$n=$now"
    fi
  done
  c=$(carrier)
  if [ "$c" != "$c_prev" ]; then
    log "eth0 carrier=$c (직전 carrier=$c_prev $(awk "BEGIN{printf \"%.0f\", $now-$c_since}") s)"
    c_prev=$c; c_since=$now
  fi
  if [ $((now_i - last_alive)) -ge 60 ]; then
    line="alive"
    for t in $TARGETS; do n=${t%%=*}; eval "line=\"\$line $n=\$s_$n\""; done
    line="$line carrier=$c"
    for u in $UNITS; do line="$line $u=$(systemctl is-active "$u" 2>/dev/null)"; done
    for p in $PROCS; do pid=$(pidof "$p" 2>/dev/null); line="$line $p=${pid:-none}"; done
    log "$line"
    last_alive=$now_i
  fi
  sleep 1
done
