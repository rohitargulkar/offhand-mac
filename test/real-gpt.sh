#!/bin/zsh
# Real ChatGPT on the pretend screen: a few small tasks that use some of your plan. Nothing on the Mac is touched: the tools run
# in dry-run mode, and the AI sees a drawn checkout page. Never Astra.
#   [ANSWER=Yes] real-gpt.sh OUT_DIR      stops when the 5-hour limit is at 80 % (or MOST=50)
emulate -R zsh; setopt null_glob
F=${0:A:h:h} O=${1:?where to}; mkdir -p "$O"; O=${O:A}; MOST=${MOST:-80}
export OFFHAND_STATE=$O/state OFFHAND_TERRA=1 OFFHAND_INSTANT=0
unset OFFHAND_MODEL OFFHAND_EFFORT OFFHAND_BRAIN OFFHAND_CODEX
osascript -l JavaScript "$F/test/make-fake-screen.js" "$O/screen.png" > /dev/null
mkfifo "$O/in" 2>/dev/null
OFFHAND_AUTO_ANSWER=${ANSWER:-No} "$F/offhand" --gpt --dry-run --no-voice --no-bubble --fake-screen "$O/screen.png" < "$O/in" > "$O/out" 2>&1 &
window=$!; exec 3> "$O/in"; trap 'exec 3>&-; kill $window 2>/dev/null' EXIT
session() { ls -t ~/.codex/sessions/**/*.jsonl(N) | head -1; }
used() { local f; for f in ${(f)"$(ls -t ~/.codex/sessions/**/*.jsonl | head -4)"}; do grep -o '"rate_limits":{.*' "$f" | tail -1 | grep -oE '"used_percent":[0-9.]+' | cut -d: -f2 | tr '\n' ' ' | grep . && return; done; }
wait_free() { local n=0; sleep 1; while (( n++ < 900 )); do RUN=($O/state/run.*); [[ -n $RUN && ! -e $RUN[1]/busy ]] && return 0; sleep 0.2; done; print "STILL BUSY"; return 1; }
sleep 3; print "before: $(used)(5-hour %, weekly %)" | tee "$O/report"
n=0
while IFS= read -r line; do
  [[ $line == /* ]] && { print -r -- "$line" >&3; sleep 1.5; continue; }
  now=$(used); (( ${now%% *} >= MOST )) && { print "stopped: the 5-hour limit is at ${now%% *} %" | tee -a "$O/report"; break; }
  print -r -- "$line" >&3; wait_free || break
  f=$(session); print -r -- "$((++n)). $line -> models: $(grep '"type":"turn_context"' "$f" | grep -oE '"(model|effort)":"[^"]*"' | cut -d: -f2 | tr -d '"' | paste -sd' ' -) · used: $(used)" | tee -a "$O/report"
done
print "after: $(used)" | tee -a "$O/report"
exec 3>&-; wait $window 2>/dev/null
