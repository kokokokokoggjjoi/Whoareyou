#!/bin/bash
# Starts four real copies of the game that find each other: tools/test_link.sh path/to/godot
# They use the relay in server/, or with VIA=playfab, a pretend PlayFab.
cd "$(dirname "$0")/.."
GODOT=${1:-godot}
OUT=$(mktemp -d)
PORT=${PORT:-18080}
if [ "$VIA" = playfab ]; then
  PORT=$PORT node tools/fake_playfab.js > "$OUT/relay" 2>&1 & RELAY=$!
  FAR_ENV="MONKEY_TITLE=TEST1 MONKEY_ICE=[] MONKEY_PLAYFAB=http://127.0.0.1:$PORT"
else
  PORT=$PORT node ../server/relay.js > "$OUT/relay" 2>&1 & RELAY=$!
  FAR_ENV="MONKEY_RELAY=ws://127.0.0.1:$PORT"
fi
sleep 0.5
run() { [ "$1" = host ] || [ "$1" = code ] && export $FAR_ENV; timeout 80 "$GODOT" --headless --path "${DIR:-.}" --script "${T:-tools/test_link.gd}" -- "${@:2}" > "$OUT/$1" 2>&1; }
run host host 3 & HOST=$!
for i in $(seq 150); do FAR=$(sed -n 's/^FAR //p' "$OUT/host" 2>/dev/null); [ -n "$FAR" ] && break; sleep 0.1; done
NEAR=$(sed -n 's/^NEAR //p' "$OUT/host")
run find find & A=$!
run code code "$FAR" & B=$!
run near code "$NEAR" & C=$!
wait $HOST $A $B $C
kill $RELAY
grep -hE "^(ok|FAIL|DONE|NEAR|FAR)|SCRIPT ERROR|^ +at:.*res://" "$OUT/host" "$OUT/find" "$OUT/code" "$OUT/near"
cat "$OUT/relay"
[ "$(cat "$OUT"/* | grep -c '^DONE .* 0$')" = 4 ] && echo "ALL PASSED" || { echo "FAILED"; exit 1; }
