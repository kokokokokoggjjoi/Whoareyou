#!/bin/bash
# Starts the relay and four real copies of the game that find each other: tools/test_link.sh path/to/godot
cd "$(dirname "$0")/.."
GODOT=${1:-godot}
OUT=$(mktemp -d)
PORT=${PORT:-18080}
PORT=$PORT node ../server/relay.js > "$OUT/relay" 2>&1 & RELAY=$!
sleep 0.5
run() { timeout 80 "$GODOT" --headless --path "${DIR:-.}" --script "${T:-tools/test_link.gd}" -- "${@:2}" > "$OUT/$1" 2>&1; }
MONKEY_RELAY=ws://127.0.0.1:$PORT run host host 3 & HOST=$!
for i in $(seq 150); do FAR=$(sed -n 's/^FAR //p' "$OUT/host" 2>/dev/null); [ -n "$FAR" ] && break; sleep 0.1; done
NEAR=$(sed -n 's/^NEAR //p' "$OUT/host")
run find find & A=$!
MONKEY_RELAY=ws://127.0.0.1:$PORT run code code "$FAR" & B=$!
run near code "$NEAR" & C=$!
wait $HOST $A $B $C
kill $RELAY
grep -hE "^(ok|FAIL|DONE|NEAR|FAR)|SCRIPT ERROR|^ +at:.*res://" "$OUT/host" "$OUT/find" "$OUT/code" "$OUT/near"
cat "$OUT/relay"
[ "$(cat "$OUT"/* | grep -c '^DONE .* 0$')" = 4 ] && echo "ALL PASSED" || { echo "FAILED"; exit 1; }
