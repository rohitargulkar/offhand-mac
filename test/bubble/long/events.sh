#!/bin/zsh
# events.sh LIB_DIR: sends event streams through the real printer.js and checks what reaches the bubble file and the log.
emulate -R zsh; setopt no_bg_nice
LIB=${1:A} W=${0:A:h}
T=$(mktemp -d "$W/events.XXXXXX") || exit 1
trap 'rm -rf "$T"' EXIT
trap '' PIPE   # a printer that crashes must not take this script along
ok=0 bad=0
play() {   # play EVENT...: afterwards $caps has what the bubble file held after each event, $log what was printed
  rm -f "$T"/*(N); mkfifo "$T/in"; caps=()
  OFFHAND_BUBBLE_FILE=$T/cap osascript -l JavaScript "$LIB/printer.js" "$T/session" "$T/STOP" --plain < "$T/in" > "$T/out" 2>&1 &
  exec 4> "$T/in"; sleep 0.4
  local e
  for e in "$@"; do print -r -- "$e" >&4 2>/dev/null; sleep 0.12; caps+=("$(cat "$T/cap" 2>/dev/null)"); done
  exec 4>&-; wait $!
  log=$(<"$T/out")
}
is() { if [[ "$2" == "$3" ]]; then ok=$((ok + 1)); else bad=$((bad + 1)); print -r -- "FAIL  $1"; print -r -- "        got  ${(qqqq)${2[1,250]}}"; print -r -- "        want ${(qqqq)${3[1,150]}}"; fi; }
has() { if [[ "$2" == *"$3"* ]]; then ok=$((ok + 1)); else bad=$((bad + 1)); print -r -- "FAIL  $1: no \"$3\""; fi; }
json() { osascript -l JavaScript -e 'function run(a) { return JSON.stringify(a[0]); }' -- "$1"; }
says() { print -r -- '{"type":"assistant","message":{"content":[{"type":"text","text":'"$(json "$1")"'}]}}'; }
hello='{"type":"system","subtype":"init","session_id":"t","model":"stand-in","mcp_servers":[{"name":"mac","status":"connected"}]}'
result='{"type":"result","subtype":"success","is_error":false,"result":"x"}'
nl=$'\n' nb=$'\xc2\xa0'

play "$hello" '{"type":"assistant","message":{"content":[{"type":"tool_use","name":"mcp__mac__click","input":{"x":5,"y":6,"modifiers":"cmd"}}]}}' "$(says 'After the click.')" "$result"
has "1. modifiers as a word: the click is in the log" "$log" 'click (5, 6) with cmd'
is  "1. and the bubble go on" "$caps[4]" "end${nl}✅ After the click."

play "$hello" '{"type":"assistant","message":{"content":[null]}}' "$(says 'Still here.')" "$result"
is  "1. an event that can't be read doesn't stop the rest" "$caps[4]" "end${nl}✅ Still here."

x238=${(l:238::x:)}
play "$hello" "$(says "${x238}🎉🎉 end")" "$result"
is  "2. emoji where the old limit was: the bubble is written, whole" "$caps[2]" "live${nl}${x238}🎉🎉 end"
play "$hello" '{"type":"result","subtype":"error","is_error":true,"result":"'"${(l:158::x:)}🎉🎉"'"}'
is  "2. emoji at the limit of an error text" "$caps[2]" "end${nl}✖ ${(l:158::x:)}…"

play '{"type":"thread.started","thread_id":"t"}' '{"type":"error","message":"Reconnecting... 1/5"}' '{"type":"error","message":"Reconnecting... 3/5"}' '{"type":"error","message":"Reconnecting... 4/5"}' '{"type":"item.completed","item":{"type":"agent_message","text":"Back again."}}' '{"type":"turn.completed"}'
is  "3. reconnecting for a while is no failure, and is said once in plain words" "$caps[2]|$caps[3]|$caps[4]" "|live${nl}⚠️ No connection to ChatGPT. Is the internet on? Offhand keeps trying.|live${nl}⚠️ No connection to ChatGPT. Is the internet on? Offhand keeps trying."
is  "3. and the task goes on" "$caps[6]" "end${nl}✅ Back again."
has "3. the log warns, too" "$log" 'No connection to ChatGPT. Is the internet on?'
play '{"type":"thread.started","thread_id":"t"}' '{"type":"error","message":"Reconnecting... 1/5"}' '{"type":"item.completed","item":{"type":"agent_message","text":"Back again."}}' '{"type":"turn.completed"}'
is  "3. a connection that is back at once isn't mentioned" "$caps[2]|$caps[3]" "|live${nl}Back again."
play '{"type":"thread.started","thread_id":"t"}' '{"type":"item.completed","item":{"type":"error","message":"This session was recorded with model `a` but is resuming with `b`. Consider switching back."}}' '{"type":"turn.completed"}'
[[ $log != *"recorded with model"* ]]; is "3. ChatGPT's remark about a change of model isn't shown" $? 0
play '{"type":"thread.started","thread_id":"t"}' '{"type":"error","message":"No connection"}' '{"type":"turn.failed","error":{"message":"No connection"}}'
is  "3. a real failure is still one, and says what to do" "$caps[3]" "end${nl}✖ No connection to ChatGPT. Check the internet, then give the task again."

play "$hello" "$(says "## Done${nl}${nl}- Opened Safari${nl}- Played the song")" "$result"
is  "4. a final message with a heading and a list" "$caps[3]" "end${nl}✅ Done:${nb}Opened Safari.${nl}Played the song"
play "$hello" "$(says '- One thing')" "$result"
is  "4. a final message with only a list" "$caps[3]" "end${nl}✅ One thing"
play "$hello" "$(says '✅ Opened YouTube.')" "$result"
is  "one ✅ is enough" "$caps[3]" "end${nl}✅ Opened YouTube."
play "$hello" "$result"
is  "no words at all" "$caps[2]" "end${nl}✅ Done"

writes() { print -r -- '{"type":"stream_event","event":{"type":"content_block_delta","index":0,"delta":{"type":"text_delta","text":'"$(json "$1")"'}}}'; }
begins='{"type":"stream_event","event":{"type":"content_block_start","index":0,"content_block":{"type":"text","text":""}}}'
one="A parachute works by catching a large amount of air as you fall." two=" When it opens, you slow down a lot."
play "$hello" "$begins" "$(writes 'Hello. This')" "$begins" "$(writes "${one[1,40]}")" "$(writes "${one[41,-1]} When")" "$(writes "${two[6,-1]} Then")" "$(says "$one$two Then you land.")" "$result"
is  "while the AI is still writing: nothing before the first sentence is complete" "$caps[3]$caps[5]" ""
is  "then that sentence, at once, and the next one with it" "$caps[6]|$caps[7]" "first${nl}$one|first${nl}$one$two"
is  "once it is complete, all of it" "$caps[8]" "live${nl}$one$two Then you land."
is  "and then all of it" "$caps[9]" "end${nl}✅ $one$two Then you land."
[[ $(grep -c parachute <<<"$log") == 1 ]]; is "the Terminal window gets it once" $? 0

long=$(<"$W/long.md")
play "$hello" "$(says "$long")" "$result"
has "the long text arrives with its last words" "$caps[2]" "copper lantern umbrella."
is  "and is the same text at the end" "${caps[3]#end${nl}✅ }" "${caps[2]#live${nl}}"
has "the Terminal window still gets it as the AI wrote it" "$log" '**Checkpoint 1.** You are at the beginning.'
[[ "$caps[2]" == *'*'* ]]; is "no Markdown marks left in the bubble" $? 1

print -r -- "$ok ok, $bad failed"; (( bad == 0 ))
