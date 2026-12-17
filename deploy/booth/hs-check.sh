#!/bin/bash
# HOOD&SEEK 판 · 해시 · 기동 방식 검사 — 읽기 전용 (아무것도 켜거나 끄거나 쓰지 않음)
#   bash ~/booth/hs-check.sh        (hs-open.sh 마지막에도 자동으로 돈다)
# 기대값은 12/8 개선판 (inbox/이수현/2026-12-08-booth-setup-results.md 「개선판 해시」).
. "$(dirname "$0")/hs-env.sh"
LOG="$LOGDIR/check-$(date +%m%d-%H%M%S).log"
exec > >(tee -a "$LOG") 2>&1

step "0. 네트워크"
echo "이 컴퓨터 시각: $(date '+%F %T')  epoch $(date +%s)"
need_net
echo "--- 공유기 대역에서 보이는 기기"
( for i in $(seq 1 254); do alive "${NET}$i" & done; wait ) 2>/dev/null   # 하위 셸에서 wait (bash 5는 tee 기록 장치까지 기다려 멈춤, 12/10)
{ ip neigh 2>/dev/null || arp -an; } | grep "$NETRE" | grep -viE 'incomplete|FAILED'

step "1. Pi 접속"
on4 true && echo "Pi 4 접속됨" || { echo "!! Pi 4 접속 실패"; NO4=1; }
on5 true && echo "Pi 5 접속됨" || { echo "!! Pi 5 접속 실패"; NO5=1; }

# 두 Pi 공통: 프로세스가 무엇을 어떻게 돌리는지
COMMON='
cmp() { # 이름 경로 기대값 [옛판값 옛판이름]
  h=$(sha256sum "$2" 2>/dev/null | cut -c1-16)
  m=$(stat -c %y "$2" 2>/dev/null | cut -c1-19)
  if [ -z "$h" ]; then echo "CMP DIFF $1 파일 없음 ($2)"
  elif [ "$h" = "$3" ]; then echo "CMP OK   $1 $h  mtime $m"
  elif [ -n "$4" ] && [ "$h" = "$4" ]; then echo "CMP DIFF $1 $h = 옛 판($5)  기대 $3  mtime $m"
  else echo "CMP DIFF $1 $h  기대 $3  mtime $m"; fi
}
procs() {
  up=$(cut -d. -f1 /proc/uptime)
  for p in /proc/[0-9]*; do
    pid=${p#/proc/}; [ "$pid" = "$$" ] && continue
    c=$(tr "\0" " " < $p/cmdline 2>/dev/null)
    case "$c" in grep*|sh\ -s*|tr\ *|sed\ *|awk\ *) continue ;; esac
    case "$c" in *hoodseek*|*safetycore*|*hood_seek*|*voice-observer*)
      st=$(sed "s/.*) //" $p/stat | awk "{print \$20}")
      echo "--- PID $pid  PPID $(awk "/^PPid/{print \$2}" $p/status)  켠 지 $(( up - st / 100 ))s"
      echo "  cmdline: $c"
      echo "  exe: $(readlink $p/exe)  sha $(sha256sum $p/exe 2>/dev/null | cut -c1-16)"
      echo "  cgroup: $(grep -oE "[^/]*\.(service|scope)" $p/cgroup | tr "\n" " ")"
      grep -o "/[^ ]*libapp\.so" $p/maps 2>/dev/null | sort -u | while read f; do echo "  libapp: $f  sha $(sha256sum $f | cut -c1-16)"; done
    ;; esac
  done
}
units() {
  for u in "$@"; do
    echo "--- $u"
    systemctl show $u -p ActiveState -p SubState -p UnitFileState -p NRestarts -p ActiveEnterTimestamp -p FragmentPath -p DropInPaths -p EnvironmentFiles -p MainPID --no-pager
    for f in $(systemctl show $u -p EnvironmentFiles --value | awk "{print \$1}" | sed "s/^-//"); do
      echo "  env $f sha $(sha256sum $f 2>/dev/null | cut -c1-16):"; sed "s/^/    /" $f 2>/dev/null
    done
  done
  echo "--- 부팅 시 자동 시작 여부 (#46: disabled가 기대값)"
  systemctl list-unit-files "hoodseek*" --no-pager --no-legend
}
base() {
  echo "Pi 시각: $(date "+%F %T")  epoch $(date +%s)"; uptime
  echo "부팅: $(uptime -s 2>/dev/null)"
  ls -l /dev/null
  ip -4 -o addr show | awk "{print \$2, \$4}"; ip route | head -n 3
  connmanctl services </dev/null 2>/dev/null | head -n 5
  for s in $(connmanctl services </dev/null 2>/dev/null | grep -o "ethernet_[a-z0-9_]*"); do connmanctl services $s </dev/null | grep -E "IPv4 =|IPv4.Configuration"; done
  echo "--- 이번 부팅의 SSH 로그인 (누가 기동했는지)"
  journalctl -b --no-pager -o short-iso 2>/dev/null | grep -iE "accepted (publickey|password)|auth succeeded|password auth" | tail -n 15
  echo "--- root 셸 기록 끝부분"
  for h in /root/.ash_history /root/.bash_history; do [ -f $h ] && { echo "[$h]"; tail -n 20 $h; }; done
}
'

if [ -z "$NO4" ]; then
step "2. Pi 4 — Core"
on4 'sh -s' <<REMOTE
$COMMON
base
echo "=== 해시 (12/8 개선판과 비교)"
cmp Core /data/share/usr/atlas/services/com.atlas.HoodSeekSafetyCore1/safetycore 67063a3c68a6db45 ea02e9501eeb6cc1 "72de1d7 빌드, 12/8 이전"
cmp profile /data/hoodseek/profile.json ce8e48e7e30f467b
cmp Core유닛 /data/share/usr/lib/systemd/system/hoodseek-safety-core.service 5f17d2078f8ae749
echo "=== 돌고 있는 프로세스"
procs
echo "=== systemd"
units hoodseek-safety-core
echo "=== 12/8 Core 설치 뒤 바뀐 파일 (로그 · CSV 제외)"
find /data/hoodseek /data/share/usr/atlas/services/com.atlas.HoodSeekSafetyCore1 /data/share/usr/lib/systemd/system /etc/systemd/system -type f -newer /data/share/usr/atlas/services/com.atlas.HoodSeekSafetyCore1/safetycore 2>/dev/null | grep -vE "/log/|\.csv$" | head -n 30
echo "=== Core 접속 (:7420 상대)"
(ss -tn 2>/dev/null || netstat -tn) | grep ":7420"
journalctl -u hoodseek-safety-core -b --no-pager -o short-iso | grep -E "listening|hello|profile" | tail -n 10
journalctl -u hoodseek-safety-core --since -3s --no-pager -o cat | grep "\[state\]" | tail -n 1 | cut -c1-400
echo "=== 판정 기록"
ls -lt /data/hoodseek/log/*.csv 2>/dev/null | head -n 4
REMOTE
fi

if [ -z "$NO5" ]; then
step "3. Pi 5 — 앱 · vision · voice"
on5 'sh -s' <<REMOTE
$COMMON
base
echo "=== 해시 (12/8 개선판과 비교)"
cmp 앱libapp /data/share/usr/atlas/apps/com.atlas.app.hood_seek/lib/libapp.so 63210a351386fa4c
cmp voice /data/hoodseek/bin/hoodseek-voice-observer 9c1f23a0f6288f40 70839f9c9f096f21 "10/25판, VAD·BOOTH 옵션 없음"
cmp vision /data/hoodseek/bin/hoodseek_vision 79615aae67bd21fb
cmp 모델 /data/ecoai/assets/models/object_detection/yolox.tflite 31a988c1116afbe5
cmp ROI /data/hoodseek/config/roi.json 3f51757f0b2addc6
cmp voice유닛 /data/share/usr/lib/systemd/system/hoodseek-voice-node.service ee1da6aa3f01d51e bdab4da79e203344 "12/8 이전, VAD·BOOTH 인자 없음"
cmp vision유닛 /data/share/usr/lib/systemd/system/hoodseek-vision-node.service ab22bc33579fc422 eb357fcf04ecc200 "12/8 전시판, 30행 주석만 다름 (#291)"
cmp vision-env /data/hoodseek/vision-node.env d01b2e04e22e62e4
[ "\$(systemctl is-active hoodseek-app-keepalive)" = active ] && echo "CMP OK   앱 자동 재실행 active" || echo "CMP DIFF 앱 자동 재실행 꺼짐 (hs-open.sh 또는 hs-app-restart.sh)"
echo "=== 앱 상태"
busctl call com.atlas.AppManager1 /com/atlas/AppManager1 com.atlas.AppManager1 GetStatus s com.atlas.app.hood_seek
ls -l /data/share/usr/atlas/apps/com.atlas.app.hood_seek/ /data/share/usr/atlas/apps/com.atlas.app.hood_seek/lib/ 2>/dev/null
busctl get-property com.atlas.AudioManager1 /com/atlas/AudioManager1 com.atlas.AudioManager1 ActiveOutputDevice
echo "자동 재실행 멈춤 파일: \$( [ -e /data/hoodseek/keepalive/pause ] && cat /data/hoodseek/keepalive/pause || echo 없음 )"
tail -n 5 /data/hoodseek/keepalive/relaunch.log 2>/dev/null
cat /data/hoodseek/app/hood-care.json; echo
echo "=== 돌고 있는 프로세스"
procs
echo "=== systemd"
units hoodseek-vision-node hoodseek-voice-node hoodseek-app-keepalive
echo "=== 12/8 voice 설치 뒤 바뀐 파일 (로그 · DB 제외)"
find /data/hoodseek /data/share/usr/atlas/apps/com.atlas.app.hood_seek /data/share/usr/lib/systemd/system /etc/systemd/system /data/ecoai/assets/models -type f -newer /data/hoodseek/bin/hoodseek-voice-observer 2>/dev/null | grep -vE "/log/|\.db|keepalive/|hood-care\.json|\.csv$" | head -n 30
echo "=== 화면 · USB"
cat /sys/class/drm/card*-HDMI-A-1/edid 2>/dev/null | wc -c; head -n 1 /sys/class/drm/card*-HDMI-A-1/modes
dmesg | grep -iE "over-current|HC died|not responding|error -71" | tail -n 5
lsusb
REMOTE
fi

step "요약 (DIFF가 있으면 그 항목은 12/8 개선판이 아님)"
grep -aE "^CMP " "$LOG" | sed 's/^CMP //'
echo
echo "로그: $LOG"

