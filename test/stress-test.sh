#!/bin/zsh
# Stress test: many prompts in a row, stops at every moment, quick switching, and crashes of each part of Offhand.
# Like voice-flow-test.sh, and with its helpers: a stand-in for the AI, no window, no keys, no microphone. About two minutes.
#   stress-test.sh [PART...]     all parts by default; their names are at the end of this file
emulate -R zsh
here=${0:A:h}
eval "$(sed -n '/^ears_here() {/,/^}/p' "$here/voice-flow-test.sh")"   # it is in the middle of the parts that are left out below
eval "$(sed -e '/^spoken_part() (/,/^# A stand-in for lib\/ears/d' -e '/^hands_free_part() (/,$d' -e "s|^F=.*|F=${(q)here:h}|" "$here/voice-flow-test.sh")"
[[ -n $T ]] && disarmed "$A/lib/listen.js" || { print -u2 "stress-test: voice-flow-test.sh has changed, so nothing was started"; exit 2; }
export OFFHAND_EARS=$T/ears

ears_running() { local n=$(pgrep -f "^/bin/zsh ${T#/private}/ears" | while read -r p; do [[ $(ps -o ppid= -p $p | tr -d ' ') == $(listener) ]] && print $p; done | wc -l); print $n; }
listener() { pgrep -f "listen.js $RUN " | head -1; }
memory() { ps -o rss= -p $1 | awk '{ print int($1 / 1024) }'; }
corner() { box "pointer 1 $(( $(/usr/bin/osascript -l JavaScript -e 'ObjC.import("Cocoa"); Number($.NSScreen.screens.objectAtIndex(0).frame.size.height)') - 1 ))"; }
count() { local n=$(grep -c -- "$1" "$D/state/listen.log"); print $n; }
off_() { (( $(count "the microphone is off") == $1 )) && (( $(ears_running) == 0 )); }
switch_on() { local n=$(count "hands-free: listening"); sleep 0.8; box press; within 5 '(( $(count "hands-free: listening") > n ))'; }

many_part() (   # a long session
  open_window many --hands-free; within 5 'heard "hands-free: listening"'
  local i early late l=$(listener)
  for i in {1..60}; do
    hears words "Prompt number"; hears prompt "Prompt number $i."; within 8 '[[ $(last_task) == "Prompt number $i." ]]' || print "FAIL  prompt $i didn't arrive"
    within 8 free || print "FAIL  prompt $i didn't end"
    (( i == 15 )) && early="$(memory $l) $(memory $WINDOW)"
  done
  late="$(memory $l) $(memory $WINDOW)"
  check "60 prompts in a row arrive once each, in order" 2 '[[ "$(<"$D/tasks")" == "$(for i in {1..60}; do print "Prompt number $i."; done)" ]]'
  print -r -- "note: memory in MB (listener, launcher) after 15 prompts: $early, after 60: $late"
  check "the memory doesn't grow with them" 1 '(( ${late% *} < ${early% *} + 25 && ${late#* } < ${early#* } + 10 ))'
  check "no helpers are left over from earlier tasks" 2 '(( $(pgrep -f "watcher.js $RUN/|printer.js $RUN/" | wc -l) == 0 ))'
)
quick_part() (   # faster than the AI can answer; very long and very short
  open_window quick --hands-free; within 5 'heard "hands-free: listening"'
  local i; for i in {1..12}; do hears prompt "Quick $i."; done
  # some start a task, and the others reach the AI in the middle of one, so they have the launcher's note in front
  check "12 quick prompts all arrive, in order, none twice" 15 'free && [[ "$(sed "s/^(I say this while you are working\.) //" "$D/tasks" | tr "\n" " ")" == "$(for i in {1..12}; do print -n "Quick $i. "; done)" ]]'
  check "and none of them has interrupted another" 1 '[[ ! -e $RUN/STOP ]] && ! grep -q "interrupted\|had stopped" "$D/tasks"'
  long=${(j: :)${:-word{1..4000}}}
  hears prompt "$long"; check "a prompt of 4000 words arrives whole" 10 '[[ $(last_task) == "$long" ]]'
  within 8 free; hears prompt "5"; check "so does one of a single character" 8 '[[ $(last_task) == 5 ]]'
  within 8 free; odd='Say "hi" & pay $5 for `café`; rm -rf / \n 👋'; hears prompt "$odd"; check "and one full of special characters" 8 '[[ $(last_task) == "$odd" ]]'
)
stops_part() (   # "stop" at every moment of a task
  open_window stops --hands-free; within 5 'heard "hands-free: listening"'
  local wait n=0
  for wait in 0.01 0.05 0.1 0.15 0.2 0.3 0.4 0.6 1 1.5; do
    hears prompt "wait number $((++n))"; within 4 '[[ -e $RUN/busy ]]'; sleep $wait; hears stop "Stop."
    within 5 free || print "FAIL  \"stop\" $wait s after the start of a task didn't stop it"
    sleep 0.3; free || print "FAIL  it started again after \"stop\" at $wait s"
  done
  check "\"stop\" works at 10 different moments, and it goes on listening" 1 '(( $(ears_running) == 1 && $(count "the microphone is off") == 0 ))'
  hears prompt "Open the calendar."; check "the next prompt then works as usual" 6 '[[ $(last_task) == *"Open the calendar." ]]'
)
emergency_part() (   # the emergency stop at every moment, also between "heard" and "begun"
  open_window emergency; local wait n=0
  for wait in 0 0.03 0.06 0.1 0.15 0.2 0.3 0.5 1; do
    box "pointer 300 300"; switch_on; hears prompt "wait number $((++n))"; sleep $wait; corner
    within 6 'free && off_ $n' || print "FAIL  the emergency stop $wait s after a prompt: free: $(free && print yes || print no), microphone off: $(count "the microphone is off") of $n"
    sleep 0.7; free || print "FAIL  the task started after the emergency stop at $wait s"
    [[ -e $RUN/voice-task ]] && print "FAIL  a prompt is left after the emergency stop at $wait s"
  done
  check "the emergency stop works at 9 different moments, and the microphone goes off each time" 1 'off_ $n'
  check "no AI is left running" 3 '(( $(pgrep -f "^/bin/zsh $T/brain" | while read -r p; do [[ $(ps -o ppid= -p $p | tr -d " ") == $WINDOW ]] && print $p; done | wc -l) == 0 ))'
)
switching_part() (   # the shortcut again and again, slower and faster
  open_window switching; local gap i
  for gap in 0.02 0.1 0.3 0.6 0.75 0.9; do
    for i in {1..6}; do box press; box release; sleep $gap; done
    (( $(ears_running) <= 1 )) || print "FAIL  $(ears_running) microphones are on at once ($gap s between two presses)"
  done
  sleep 1; [[ $(tail -n 1 <(grep "sign: " "$D/state/listen.log")) == *Listening* ]] && { box press; box release; }
  check "after quick switching, the microphone is off when it says so" 5 '(( $(ears_running) == 0 && $(count "hands-free: on") == $(count "the microphone is off") ))'
  switch_on; hears prompt "Still there?"; check "and it can still be switched on and used" 6 '[[ $(last_task) == "Still there?" ]]'
)
crash_part() (   # each part of Offhand is ended by force
  open_window crash --hands-free; within 5 'heard "hands-free: listening"'
  pkill -KILL -P $(listener) -f "${T#/private}/ears"; check "if the ears crash, it says so" 3 'heard "sign: .*stopped working. The microphone is off."'
  n=$(count "hands-free: listening"); box press; check "and the shortcut switches it on again" 5 '(( $(count "hands-free: listening") > n && $(ears_running) == 1 ))'
  sleep 0.8; box press; within 4 '(( $(ears_running) == 0 ))'
  sleep 0.4   # a line that comes within 0.3 s of switching off doesn't run, to be on the safe side
  types "wait for me"; within 6 'shows "Working on it."'; kill -KILL $(tail -n 1 "$D/brains"); check "if the AI crashes, the window says so and is free again" 8 'free && shows "exited with an error"'
  types "hello again"; check "and the next task works" 8 '[[ $(last_task) == *"hello again" ]]'
  within 8 free; old=$(listener); kill -KILL $old
  check "if the listener crashes, a new one takes over" 8 'n=$(listener); [[ -n $n && $n != $old ]] && (( $(count "ready: this window") == 2 ))'
  n=$(count "hands-free: listening"); types "/hands-free"; check "and hands-free mode works again" 6 '(( $(count "hands-free: listening") > n ))'
  l=$(listener); kill -KILL $l; check "if it crashes while it listens, the microphone goes off" 4 '(( $(pgrep -P 1 -f "${T#/private}/ears" | wc -l) == 0 ))'
  n=$(count "hands-free: listening"); check "and the new one listens again by itself, with one microphone" 10 '[[ -n $(listener) && $(listener) != $l ]] && (( $(count "hands-free: listening") > n && $(ears_running) == 1 ))'; types "wait once more"; within 6 '[[ $(last_task) == *"wait once more" ]]'
  check "the log says how the old one ended" 1 '(( $(count "the listener ended by itself, with code 137") == 2 ))'
  kill -KILL $WINDOW; check "if Offhand itself is ended by force, the microphone goes off and the AI's tools stop" 6 '[[ -s $RUN/STOP ]] && ! pgrep -f "(listen|bubble|watcher).js $D/state" > /dev/null && ! pgrep -P 1 -f "${T#/private}/ears" > /dev/null'
  kill $(tail -n 1 "$D/brains")
)

parts=(many quick stops emergency switching crash) expected=24
(( $# )) && parts=("$@") expected=0
for part in $parts; do slot; { ${part}_part > "$T/$part.result" 2>&1; (( $? > 128 )) && print "FAIL  this part ended early" >> "$T/$part.result"; } & done; wait
for part in $parts; do print -r -- "[$part]"; cat "$T/$part.result"; done
if grep -q '^FAIL' "$T"/*.result; then
  for log in "$T"/*/{out,state/listen.log}; do [[ -s $log ]] && { print -r -- "--- ${log#$T/}"; tail -n 12 "$log"; }; done
  print FAIL; exit 1
fi
passed=$(cat "$T"/*.result | grep -c '^ok')
(( passed > 0 && (expected == 0 || passed == expected) )) && print PASS || { print "FAIL: $passed checks ran, not $expected"; exit 1; }
