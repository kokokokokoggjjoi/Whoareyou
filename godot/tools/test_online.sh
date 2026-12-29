#!/bin/bash
# Plays over the internet against a pretend PlayFab: tools/test_online.sh path/to/godot [rooms open trouble rubbish offline title signups unset]
cd "$(dirname "$0")/.."
GODOT=${1:-godot}
shift
OUT=$(mktemp -d)
PORT=${PORT:-18090}
part() {
  local port=$2 title=TEST1 FAKE=
  [ "$1" = title ] && title=WRONG
  [ "$1" = unset ] && title=
  if [ "$1" != offline ]; then PORT=$port RATE=4 NO_SIGNUPS=$([ "$1" = signups ] && echo 1) node tools/fake_playfab.js > "$OUT/$1.server" 2>&1 & FAKE=$!; sleep 0.5; fi
  MONKEY_NO_STUN=1 MONKEY_TITLE=$title MONKEY_PLAYFAB=http://127.0.0.1:$port timeout ${LIMIT:-115} "$GODOT" --headless --path "${DIR:-.}" --script "${T:-tools/test_online.gd}" -- "$1" > "$OUT/$1" 2>&1
  [ -n "$FAKE" ] && kill $FAKE
}
PARTS=${*:-rooms open trouble rubbish offline title signups unset}
for p in $PARTS; do PORT=$((PORT + 1)); part $p $PORT & done
wait
for p in $PARTS; do
  echo "== $p"
  grep -hE "^(ok|FAIL|ALL PASSED| +asked)|SCRIPT ERROR|class instance is gone|^ +at:.*res://" "$OUT/$p"
  [ -f "$OUT/$p.server" ] && grep -E "^NO|Error" "$OUT/$p.server" | sort | uniq -c
done
[ "$(for p in $PARTS; do grep -c '^ALL PASSED' "$OUT/$p"; done | sort -u)" = 1 ] && echo "ALL PASSED" || { echo "FAILED, see $OUT"; exit 1; }
