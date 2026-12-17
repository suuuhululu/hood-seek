# HOOD&SEEK 부스 운영 공통 설정 — 다른 스크립트가 불러 쓴다.
# 기기 주소 · 호스트 키는 이 폴더에 두지 않고 마스터 PC의 ~/.hoodseek/ 에만 둔다(슬랙 · 저장소에 올리지 않음).
#   ~/.hoodseek/site.env    PI4=root@… PI5=root@… NET=…(공유기 대역 앞 세 자리와 점)
#   ~/.hoodseek/known_hosts Pi 호스트 키
# 이 폴더는 어디에 풀어도 된다(Downloads 등). 로그 · 백업도 이 폴더 안에 남는다.
HSDIR=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)
SITE="${HOODSEEK_SITE:-$HOME/.hoodseek}"
if [ ! -f "$SITE/site.env" ]; then echo "!! $SITE/site.env 가 없습니다. 이 컴퓨터는 부스 마스터 PC가 아니거나 설정이 빠졌습니다 → 수현에게"; exit 1; fi
. "$SITE/site.env"
NETRE=$(printf %s "$NET" | sed 's/\./\\./g')
LOGDIR="$HSDIR/logs"; mkdir -p "$LOGDIR"
SSHO="-o ConnectTimeout=5 -o BatchMode=yes -o StrictHostKeyChecking=accept-new -o UserKnownHostsFile=$SITE/known_hosts -i $HOME/.ssh/atlas_pi_ed25519"
AM="com.atlas.AppManager1 /com/atlas/AppManager1 com.atlas.AppManager1"
APP=com.atlas.app.hood_seek
on4() { ssh $SSHO "$PI4" "$@"; }
on5() { ssh $SSHO "$PI5" "$@"; }
step() { echo; echo "=== $(date +%H:%M:%S) $*"; }
RESULT=""
mark() { RESULT="$RESULT
$1"; echo ">> $1"; }
# 이 컴퓨터(마스터 PC · Mac)가 공유기에서 받은 주소
myip() { { ip -4 -o addr 2>/dev/null; ifconfig 2>/dev/null; } | grep -oE "inet (addr:)?$1[0-9.]+" | grep -oE "$1[0-9.]+" | grep -v '\.255$' | head -n 1; }
alive() { if [ "$(uname)" = Darwin ]; then ping -c 2 -W 2000 "$1" >/dev/null 2>&1; else ping -c 2 -W 2 "$1" >/dev/null 2>&1; fi; }
need_net() {
  local a; a=$(myip "$NETRE")
  if [ -n "$a" ]; then echo "이 컴퓨터 주소: $a (부스 공유기 대역 OK)"; return 0; fi
  if [ -n "$(myip '169\.254\.')" ]; then
    echo "!! 공유기가 주소를 주지 않았습니다(169.254). 매뉴얼 「공유기가 주소를 안 줄 때」를 보세요."
  else
    echo "!! 이 컴퓨터 Wi-Fi가 부스 공유기에 붙어 있지 않습니다. Wi-Fi를 부스 공유기로 바꾸고 다시 실행하세요."
  fi
  exit 1
}
wait_pi() { # 4|5, 최대 3분
  local i
  for i in $(seq 1 36); do on$1 true 2>/dev/null && { echo "Pi $1 접속됨"; return 0; }; sleep 5; done
  echo "!! Pi $1 에 접속하지 못했습니다:"; on$1 true
  echo "   전원 · 랜선 램프를 확인하세요."; return 1
}
