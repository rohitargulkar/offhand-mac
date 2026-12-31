#!/bin/zsh
# Records every bubble Offhand shows over several tasks in a row, and checks them. Uses a stand-in AI.
#   check.sh OFFHAND_FOLDER NAME      logs go to NAME/ next to this script
# It runs a copy of the folder. In that copy the bubble is see-through and logs what it shows and
# hides, so the real bubble code runs but nothing appears on the screen.
emulate -R zsh; setopt no_bg_nice
setopt null_glob
zmodload zsh/datetime zsh/zpty || exit 1
here=${0:A:h} out=${0:A:h}/$2
rm -rf "$out"; mkdir -p "$out/app copy" || exit 1
cp -p "$1/offhand" "$out/app copy/" && cp -Rp "$1/lib" "$out/app copy/" || exit 1
perl "$here/log-it.pl" "$out/app copy/lib/bubble.js" || { print "FAIL  couldn't prepare the bubble"; exit 1; }
# What the launcher puts up at the start of each task. Until it has the new bubble, it takes the old one down.
start="live 👋 On it… Sonnet 5.6 · low"
grep -qF 'bubble live "👋 On it… $(now_label)"' "$1/offhand" || { start=hide; print 'note: this launcher starts a task with "hide", not with "👋 On it…"'; }

last=(); grep -qF '(( interactive )) && bubble hide' "$1/offhand" && last=(hide)   # the newer launcher takes the bubble down when you leave

unset OFFHAND_BUBBLE OFFHAND_VOICE OFFHAND_BRAIN OFFHAND_MODEL
export OFFHAND_CLAUDE=$here/brain OFFHAND_CODEX=$here/brain
command=("$out/app copy/offhand" --dry-run --no-voice --fake-screen "$out/app copy/lib/prompt.md")

within() { local n=$(( $1 * 20 )); while (( n-- > 0 )); do eval "$2" && return 0; sleep 0.05; done; print "FAIL  timed out waiting for: $2"; return 1; }
start_part() { D="$out/$1"; mkdir -p "$D/state"; export OFFHAND_STATE=$D/state TEST_TASKS=$D/tasks; : > "$D/user"; perl "$here/record.pl" "$D/state" > "$D/file" & recorder=$!; }
end_part() {
  within 10 '! pgrep -f "bubble.js $D/state/" > /dev/null'   # the last bubble fades, then its window goes
  kill $recorder; wait $recorder 2>/dev/null
  sort -n "$D/user" "$D/file" <(grep $'\tscreen\t' "$D/state/bubble.log") > "$D/timeline"
}
user() { print -r -- "$EPOCHREALTIME"$'\tuser\t'"$1" >> "$D/user"; }
finish_task() { within 5 '[[ -e $RUN/busy ]]' && within 15 '[[ ! -e $RUN/busy ]]'; sleep 0.5; }   # half a second to read the last bubble, far less than the 6 s it stays up
types() { user "types: $1"; zpty -w W "$1"; }
says() { user "says: $1"; print -r -- "$1" > "$RUN/spoken.tmp" && mv "$RUN/spoken.tmp" "$RUN/voice-task"; }   # what the listening box does

window_part() {   # one Offhand window in a real terminal; every prompt has "zebra" in it, the AI never says it
  start_part window
  zpty -b W "${(j: :)${(@q)command}} > ${(q)D}/out 2>&1"
  within 8 'RUN=($D/state/run.*); [[ -n $RUN ]] && grep -q quit "$D/out"'; RUN=${RUN[1]}
  types "zebra one, open the report"; finish_task
  types "zebra two, close the report"; finish_task
  says "zebra three, read the report"; finish_task
  types "zebra four, go on until stopped"
  within 8 'grep -q "First words of task 4" "$D/file"'; sleep 0.3
  user "presses Ctrl+C"; zpty -w -n W $'\x03'; finish_task
  types "zebra five, fail"; finish_task
  zpty -w W "/quit"; within 5 '! zpty -t W 2>/dev/null'
  end_part
}
one_shot_part() { start_part one-shot; user "runs: offhand \"zebra\""; $command "zebra" > "$D/out" 2>&1 < /dev/null; end_part; }
one_shot_gpt_part() { start_part one-shot-gpt; user "runs: offhand --gpt \"zebra\""; $command --gpt "zebra" > "$D/out" 2>&1 < /dev/null; end_part; }

ai() { print -r -- "live First words of task $1."; print -r -- "live Last words of task $1."; print -r -- "end ✅ Last words of task $1."; }
wanted_window() {
  for n in 1 2 3; do print -r -- "$start"; ai $n; done
  print -l "$start" "live First words of task 4." "live ■ Stopping: Ctrl+C" "end ■ Stopped: Ctrl+C"
  print -l "$start" "live First words of task 5." "end ✖ Claude hit an error. The details are in the Offhand window." $last
}
wanted_one_shot() { print -r -- "$start"; ai 1; }
result() { if eval "$2"; then print -r -- "ok    $1"; else print -r -- "FAIL  $1"; fi; }
judge() {   # judge PART WANTED
  D="$out/$1"; print -r -- "[$1]"
  $2 > "$D/wanted"
  cut -f 3 "$D/file" > "$D/got"
  # on the screen: the same without a hide at the very start (nothing was up yet), and the last bubble fades by itself
  { sed -e '1{/^hide$/d;}' -e '${/^hide$/d;}' -e 's/^live /show /' -e 's/^end /show /' "$D/wanted"; print hide; } > "$D/wanted-screen"
  awk -F '\t' '$2 == "screen" { print $3 }' "$D/timeline" > "$D/got-screen"
  result "every task reached the AI" '(( $(grep -c zebra "$D/tasks") == $(grep -c "user.*zebra" "$D/user") ))'
  result "the prompt is never in the bubble file" '[[ -s $D/file ]] && ! grep -q zebra "$D/file"'
  result "the prompt is never on the screen" '[[ -s $D/got-screen ]] && ! grep -q zebra "$D/got-screen"'
  result "the bubble file holds exactly the wanted bubble, in order" 'cmp -s "$D/wanted" "$D/got"'
  result "the screen shows exactly the wanted bubble, in order" 'cmp -s "$D/wanted-screen" "$D/got-screen"'
}
judge_window_extras() {
  # for each task after the first: what the screen did next, and how soon after the user sent it
  awk -F '\t' '$2 == "user" && /zebra/ { if (++n > 1) { t = $1; w = 1 } next } $2 == "screen" && w { printf "%.2f\t%s\n", $1 - t, $3; w = 0 }' "$D/timeline" > "$D/leftovers"
  result "the last task's bubble goes away within a second of the next task" '(( $(awk -F "\t" -v next_up="${start/#live /show }" "\$1 < 1 && \$2 == next_up" "$D/leftovers" | wc -l) == 4 ))'
}

window_part > "$out/window.problems" 2>&1 & one_shot_part > "$out/one-shot.problems" 2>&1 & one_shot_gpt_part > "$out/one-shot-gpt.problems" 2>&1 &
wait
{
  judge window wanted_window; judge_window_extras
  judge one-shot wanted_one_shot; start="live 👋 On it… Sol · medium"; judge one-shot-gpt wanted_one_shot
  cat "$out"/*.problems
} | tee "$out/result"
if grep -q FAIL "$out/result" || (( $(grep -c '^ok' "$out/result") != 16 )); then print "NOT PASSED"; exit 1; else print PASS; fi
