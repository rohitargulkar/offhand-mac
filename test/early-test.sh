#!/bin/zsh
# While you pause, the AI already thinks, but its tools must do nothing until you have finished (untilSure in lib/mac-mcp.js).
# Works at any time: the tools run in dry-run mode, with a picture instead of the screen.
emulate -R zsh; HERE=${0:A:h}
T=$(mktemp -d "${TMPDIR:-/tmp}/offhand-early.XXXXXX") || exit 1; T=${T:A}
trap 'kill ${(v)jobstates##*:*:} 2>/dev/null; rm -rf "$T"' EXIT
export OFFHAND_DRY_RUN=1 OFFHAND_FAKE_SCREEN=$T/screen.png
osascript -l JavaScript "$HERE/make-fake-screen.js" "$OFFHAND_FAKE_SCREEN" > /dev/null
fail=0; n=0
within() { local i; for i in {1..$(( $1 * 20 ))}; do eval "$2" 2>/dev/null && return 0; sleep 0.05; done; return 1; }
check() { (( n++ )); if within 4 "$2"; then print -r -- "ok    $1"; else print -r -- "FAIL  $1"; fail=1; fi; }
call='{"jsonrpc":"2.0","id":1,"method":"tools/call","params":{"name":"press_key","arguments":{"keys":"cmd+n"}}}'
start() {   # start NAME: a tool server that gets one call at once
  D=$T/$1; mkdir "$D"; mkfifo "$D/in"; print 7 > "$D/unsure"
  OFFHAND_STOP_FILE=$D/STOP OFFHAND_LOG=$D/log osascript -l JavaScript "$HERE/../lib/mac-mcp.js" --serve early-test < "$D/in" > "$D/out" 2>&1 &
  exec {fd}> "$D/in"; print -r -- "$call" >&$fd
}
did() { grep -q "DRY" "$D/log"; }
start go; check "a call waits" 'grep -q "WAIT until the user has finished: press_key" "$D/log"'; sleep 0.7; check "and nothing is done" '! did && [[ ! -s $D/out ]]'
print 8 > "$D/sure"; sleep 0.4; check "a yes to something else doesn't count" '! did && [[ ! -s $D/out ]]'
rm -f "$D/unsure"; sleep 0.4; check "nor does it if the file is gone" '! did && [[ ! -s $D/out ]]'
print 7 > "$D/sure"; check "once you have finished, it is done, once" 'did && [[ -s $D/out ]] && (( $(grep -c DRY "$D/log") == 1 ))'
exec {fd}>&-
start stop; within 4 'grep -q WAIT "$D/log"'; print "Esc held down" > "$D/STOP"; print 7 > "$D/sure"; check "a stop before you have finished counts, too: nothing is done" 'grep -q "EMERGENCY STOP" "$D/out" && ! did'; exec {fd}>&-
D=$T/old; mkdir "$D"; mkfifo "$D/in"; print 7 > "$D/unsure"; print "you said stop" > "$D/STOP"   # the stop of the task before
OFFHAND_STOP_FILE=$D/STOP OFFHAND_LOG=$D/log osascript -l JavaScript "$HERE/../lib/mac-mcp.js" --serve early-test < "$D/in" > "$D/out" 2>&1 & exec {fd}> "$D/in"; print -r -- "$call" >&$fd
within 4 'grep -q WAIT "$D/log"'; sleep 0.3; rm "$D/STOP"; print 7 > "$D/sure"; check "an old stop doesn't end a task that begins early" 'did'; exec {fd}>&-
D=$T/gone; mkdir "$D"; print 7 > "$D/unsure"   # the AI's program ends while its tool waits
( mkfifo "$D/in"; OFFHAND_STOP_FILE=$D/STOP OFFHAND_LOG=$D/log osascript -l JavaScript "$HERE/../lib/mac-mcp.js" --serve early-test-gone < "$D/in" > "$D/out" 2>&1 & exec 4> "$D/in"; print -r -- "$call" >&4; within 4 'grep -q WAIT "$D/log"' )
check "if the AI is ended meanwhile, its tool ends too, without doing it" 'grep -q "said something else" "$D/out" && ! pgrep -f early-test-gone > /dev/null'
sleep 0.3; print 7 > "$D/sure"; sleep 0.3; check "and never does it later" '! did'
(( fail )) && { print FAIL; exit 1; }; print "PASS: $n checks"
