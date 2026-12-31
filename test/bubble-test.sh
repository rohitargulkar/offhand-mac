#!/bin/zsh
# Tests the bubble: how answers become plain sentences, how long ones are cut and timed, and what is shown during a task.
# Uses a stand-in for the AI and a see-through copy of the bubble, so nothing appears on the screen.
# Doesn't use the microphone, the keyboard or the mouse.
#   bubble-test.sh           about a minute
#   bubble-test.sh --slow    also plays long answers at real speed, about 5 minutes in all
emulate -R zsh
export LC_ALL=en_US.UTF-8
F=${0:A:h:h}
T=$(mktemp -d "${TMPDIR:-/tmp}/offhand bubble test.XXXXXX") || exit 1   # a path with spaces, on purpose
T=${T:A}
trap 'rm -rf "$T"' EXIT
cp -Rp "$F/test/bubble/" "$T/" && cd "$T" || exit 1   # the helpers keep their logs next to themselves

bad=0
part() {   # part NAME COMMAND...: passes if the command ends with "PASS" or "N ok, 0 failed"
  print -r -- "[$1]"; shift
  local out=$("$@" 2>&1) lines; lines=("${(@f)out}")
  print -r -- "$out" | grep -vE '^(ok  |\[|PASS$)'
  [[ $lines[-1] == (PASS|<1->' ok, 0 failed') ]] || { print "NOT PASSED"; bad=1; }
}
part "answers become plain sentences and bubble" osascript -l JavaScript long/unit.js "$F/lib"
part "what the printer hands to the bubble" long/events.sh "$F/lib"
part "a long answer: numbers, the right total, and nothing twice" long/grow.sh "$F/lib"
part "whole tasks, from the prompt to the last bubble" ./check.sh "$F" tasks
if [[ $1 == --slow ]]; then
  part "long answers in the bubble, at real speed" long/play.sh "$F/lib" speed
  part "long answers through the whole of Offhand" long/long-run.sh "$F" long
fi
if (( bad )); then print "NOT PASSED"; exit 1; else print PASS; fi
