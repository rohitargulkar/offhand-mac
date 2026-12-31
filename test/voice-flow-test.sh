#!/bin/zsh
# Tests the launcher: how spoken and typed tasks reach the AI, talking during a task, stopping, and every way of leaving.
# Uses a stand-in for the AI. Shows no windows and takes no keys, doesn't use the microphone, and needs about 45 seconds.
#   voice-flow-test.sh [PART...]     all parts by default; their names are at the end of this file
emulate -R zsh
setopt null_glob no_bg_nice extended_glob

F=${0:A:h:h}
T=$(mktemp -d "${TMPDIR:-/tmp}/offhand voice test.XXXXXX") || exit 1   # a path with spaces, on purpose
T=${T:A}
trap 'rm -rf "$T"' EXIT

# A copy of Offhand whose bubble window only writes down what it would show.
A="$T/a copy"
mkdir "$A" && cp -p "$F/offhand" "$A/" && cp -Rp "$F/lib" "$A/" || exit 1
source "$F/test/no-real-mic.zsh" || exit 2
grep -q "^function micInUse() {" "$A/lib/listen.js" && print "function micInUse() { return false; }" >> "$A/lib/listen.js" || refuse "the stand-in for micInUse no longer fits"   # made up, so that a call of yours doesn't matter
disarm "$A/lib/listen.js" || exit 2   # it can't use the real Dictation, keyboard or shortcuts any more
export OFFHAND_LISTEN_TEST=1
cat > "$A/lib/bubble.js" <<'EOF'
ObjC.import('Foundation'); ObjC.bindFunction('kill', ['int', ['int', 'int']]);
function run(argv) {
  var log = $.NSFileHandle.fileHandleForWritingAtPath($.NSProcessInfo.processInfo.environment.objectForKey('BUBBLE_LOG'));
  function note(s) { log.seekToEndOfFile; log.writeData($(s.trim().replace(/\n/g, ' ') + '\n').dataUsingEncoding(4)); }
  note('ready');
  for (var last = ''; $.kill(Number(argv[1]), 0) === 0; delay(0.01)) {
    var s = $.NSString.stringWithContentsOfFileEncodingError(argv[0], 4, null), now = s.isNil() ? last : s.js;
    if (now !== last) note(now);
    last = now;
  }
}
EOF

# The stand-in for both CLIs. It writes down what it gets, and then does what a word in the task says.
cat > "$T/brain" <<'EOF'
#!/bin/zsh
case $1 in
  auth) print '{"loggedIn":true,"orgName":"stand-in (test)"}'; exit ;;
  login) print 'Logged in using a stand-in (test)'; exit ;;
esac
trap '' HUP                                       # leaving is up to the launcher
again() { print -r -- '{"type":"user","isReplay":true,"message":{"role":"user","content":""}}'; }   # like the real one: it repeats what the AI has got
get() { task=$(plutil -extract message.content raw -o - - <<< "$1"; print x); task=${task%x}; task=${task%$'\n'}; }
more() {   # what is said while it works: only looked at between two steps
  local l; [[ -n $STREAM ]] || return 1
  zselect -t ${1:-0} -r 0 && IFS= read -r l || return 1
  get "$l"; print -r -- "$task" >> "$D/tasks"; print -r -- "$task" >> "$D/meanwhile"; again
}
zmodload zsh/zselect
if [[ " $* " == *" --input-format stream-json "* ]]; then   # it gets the task as a line of JSON, and its input stays open
  STREAM=1; IFS= read -r task || exit 0            # started early, and not needed
  get "$task"; [[ "$*" == */warm.* ]] && print early >> "$D/early"
else task=$(cat; print x); task=${task%x$'\n'}; task=${task%x}; fi
print -r -- "$task" >> "$D/tasks"; print $$ >> "$D/brains"; env > "$D/env"; print -rl -- "$@" > "$D/args"
for a; do [[ $before == --mcp-config ]] && cat "$a" >> "$D/args"; before=$a; done
if [[ $1 == exec ]]; then
  hello='{"type":"thread.started","thread_id":"talk-1"}' bye='{"type":"turn.completed"}' cut='{"type":"turn.failed","error":{"message":"cut short"}}'
  words() { print -r -- '{"type":"item.completed","item":{"type":"agent_message","text":"'$1'"}}'; }
else
  hello='{"type":"system","subtype":"init","session_id":"talk-1","model":"stand-in","mcp_servers":[{"name":"mac","status":"connected"}]}'
  bye='{"type":"result","subtype":"success","is_error":false,"result":"All done."}' cut='{"type":"result","subtype":"error_during_execution","is_error":true}'
  words() { print -r -- '{"type":"assistant","message":{"content":[{"type":"text","text":"'$1'"}]}}'; }
fi
still() { repeat 200 { sleep 0.1; more && [[ $task == *"never mind"* ]] && { words "All right."; print -r -- "$bye"; leave; } }; }
leave() { while more 1000; do words "Also done."; print -r -- "$bye"; done; exit ${1:-0}; }   # the real one only ends when its input does
go_on() { words "Working on it."; still; }
trap 'print -r -- "$cut"; exit 130' INT           # like the real ones: it still says that it was cut short
now=${task##*\) }                                 # without the launcher's note in front
: ${LONG_JOB:=0}
if [[ $task == "(This is from Offhand, not from the user."* ]]; then   # it is asked for notes in the middle of a long job
  print -r -- "$hello"; [[ -e $D/notes-slow ]] && still
  [[ -e $D/notes-fail ]] && { words "Stopped."; print -r -- "$bye"; leave; }
  words "Done: 20 of 30 letters read. Found: Ann owes 42.17 dollars, Bob 9. Left: letters 21 to 30."; print -r -- "$bye"; leave
fi
[[ $now == *slowly* ]] && still                   # hasn't read the task yet
[[ $now == *silent* ]] && exit 3                 # ends without having read it, as without internet
print -r -- "$hello"; [[ -n $STREAM ]] && again; [[ -e $D/no-net ]] && now=offline
case $now in
  *wait*) go_on ;;
  ask*) print -r -- "2026-01-01T00:00:00Z ASK Delete \"report.pdf\"?"$'\n'"It can't be undone." >> "$D"/state/run.*/actions.log; go_on ;;
  *permission*)                                   # its tools ask "Can I ...?" and wait, see askHere in lib/mac-mcp.js
    R=("$D"/state/run.*(/N)); sleep 0.4; how=check always="normal commands in Terminal"; [[ $now == *careful* ]] && how=careful always=""
    print -r -- "2026-01-01T00:00:00Z ASK Can I run it?" >> $R[1]/actions.log; print -r -- "$how"$'\t'"$always"$'\n'"Can I run “deskdive doctor” in Terminal?" > $R[1]/q.new; mv $R[1]/q.new $R[1]/question
    for i in {1..200}; do [[ -s $R[1]/reply ]] && break; sleep 0.05; done; print -r -- "$(<$R[1]/reply)" >> "$D/replies"; rm -f $R[1]/reply $R[1]/question; print -r -- "2026-01-01T00:00:01Z ANSWER ok" >> $R[1]/actions.log; sleep 0.3 ;;
  *drag*)                                         # leaves its tool server behind in the middle of a drag
    for tag in $PPID ${PPID}0; do "$T/server" offhand-run-$tag < /dev/null > /dev/null 2>&1 & done; print $! > "$D/other window"
    until [[ -s $D/pressed && $(<"$D/pressed") == *$'\n'* ]]; do sleep 0.02; done; go_on ;;
  *"long job"*|"Go on with the task."|*"go on with the task. Don't repeat"*)  # 40 steps; the conversation grows by 5,000 tokens with each
    [[ -e $D/slow-end ]] && trap 'sleep 1; print -r -- "$cut"; exit 130' INT
    n=${JOB_STEPS:-40}; [[ $now == "Go on with the task." ]] && n=10
    for i in {1..$n}; do
      if [[ $1 == exec ]]; then
        print -r -- '{"type":"item.started","item":{"id":"i'$i'","type":"mcp_tool_call","tool":"screenshot","arguments":{}}}'
        print -r -- '{"type":"item.completed","item":{"id":"i'$i'","type":"mcp_tool_call","tool":"screenshot","result":{"content":[{"type":"text","text":"ok"},{"type":"image","data":""}]}}}'
      else
        print -r -- '{"type":"assistant","message":{"usage":{"input_tokens":'$(( i * 5000 ))'},"content":[{"type":"tool_use","id":"t'$i'","name":"mcp__mac__screenshot","input":{}}]}}'
        (( i == 2 )) && { print -r -- "2026-01-01T00:00:00Z ASK Which ones?"; print -r -- "2026-01-01T00:00:01Z ANSWER The user typed this answer: \"${(l:250::x:)} only under 20 dollars, never Bob\""; } >> "$D"/state/run.*/actions.log
        (( i == 3 )) && print -r -- "2026-01-01T00:00:02Z ERROR click: it failed" >> "$D"/state/run.*/actions.log
        (( i == 15 )) && { print -r -- "2026-01-01T00:00:00Z DO  click \"Next letter\" number $i"; print -r -- "2026-01-01T00:00:00Z ASK Send it?"; print -r -- "2026-01-01T00:00:01Z ANSWER Yes"; } >> "$D"/state/run.*/actions.log
        [[ -e $D/state/run.*/STOP(#qN) ]] && print "$i" >> "$D/after-stop"
        print -r -- '{"type":"user","message":{"content":[{"type":"tool_result","tool_use_id":"t'$i'","content":[{"type":"text","text":"ok"},{"type":"image","data":""}]}]}}'
      fi
      sleep 0.05
    done ;;
  *steps*|*question*)                             # 60 steps, or a question as the eleventh
    for i in {1..60}; do
      tool=screenshot; [[ $now == *question* ]] && (( i == 11 )) && tool=ask_user
      print -r -- '{"type":"assistant","message":{"usage":{"input_tokens":2000},"content":[{"type":"tool_use","name":"mcp__mac__'$tool'","input":{"question":"Send it?"}}]}}'
      print -r -- '{"type":"user","message":{"content":[{"type":"tool_result","content":[{"type":"text","text":"ok"},{"type":"image","data":""}]}]}}'
      sleep 0.02
    done ;;
  *"cut off"*)
    print -r -- '{"type":"assistant","message":{"content":[{"type":"tool_use","id":"t1","name":"mcp__mac__click","input":{"x":1,"y":2}}]}}'; print -r -- "2026-01-01T00:00:00Z DO  click \"Send\"" >> "$D"/state/run.*/actions.log; sleep 0.2
    print -r -- '{"type":"result","subtype":"success","is_error":true,"result":"API Error: Connection error."}'; exit 1 ;;
  *offline*) [[ -e $D/online ]] || {
    for i in {1..5}; do print -r -- '{"type":"system","subtype":"api_retry","attempt":'$i',"max_retries":10,"error_status":null,"error":"unknown"}'; done; sleep 0.5
    print -r -- '{"type":"result","subtype":"success","is_error":true,"result":"API Error: Connection error."}'; exit 1; } ;;
  *big*)                                          # a conversation that has got long, with a question answered in a dialog
    print -r -- "2026-01-01T00:00:00Z ASK Send \"Hi\" to Ann?"$'\n'"She is waiting."$'\n'"2026-01-01T00:00:01Z ANSWER Yes" >> "$D"/state/run.*/actions.log
    print -r -- '{"type":"assistant","message":{"usage":{"input_tokens":10,"cache_read_input_tokens":50000},"content":[]}}' ;;
  *trail*) words "The end is missing."; exit 0 ;;
  *"make a plan"*)                                # it writes a plan bit by bit, as the real one does
    first='open_app'; [[ $now == *"with keys"* ]] && first=keys
    sleep 0.4; print -r -- '{"type":"stream_event","event":{"type":"message_start"}}'; [[ $now == *"after a click"* ]] && print -r -- '{"type":"stream_event","event":{"type":"content_block_start","index":0,"content_block":{"type":"tool_use","id":"t0","name":"mcp__mac__click","input":{}}}}'
    print -r -- '{"type":"stream_event","event":{"type":"content_block_start","index":1,"content_block":{"type":"tool_use","id":"t1","name":"mcp__mac__do_plan","input":{}}}}'
    for bit in '{\"steps\": [{\"'${first%_app} ${(M)first%_app}'\": \"No' 'tes\"}, {\"keys\": \"cm' 'd+n\"}, {\"open_app\": \"Mail\"}'; do print -r -- '{"type":"stream_event","event":{"type":"content_block_delta","index":1,"delta":{"type":"input_json_delta","partial_json":"'$bit'"}}}'; sleep 0.1; done
    sleep 1.5; print -r -- '{"type":"stream_event","event":{"type":"message_delta","usage":{"output_tokens":87}}}'; print -r -- '{"type":"stream_event","event":{"type":"message_stop"}}'; date +%s >> "$D/written" ;;
  *"room talk"*) words "That wasn't for me, I think."; print -r -- "$bye"; leave ;;
  *fail*) exit 3 ;;
esac
sleep 0.3; words "All done."; print -r -- "$bye"; leave
EOF
cat > "$T/server" <<'EOF'
#!/bin/zsh
trap 'trap "" TERM; sleep 0.3; print "$1" >> "$D/let go"; exit' TERM
trap '' INT; print "$1" >> "$D/pressed"; repeat 200 sleep 0.1
EOF
chmod +x "$T/brain" "$T/server"

ears_here() {   # a stand-in for lib/ears
[[ -x $T/ears ]] && return 0
cat > "$T/ears" <<'EOF'
#!/bin/zsh
print on >> "$D/ears-log"; trap 'print off >> "$D/ears-log"' EXIT; trap 'exit' TERM   # when the microphone would be on
zmodload zsh/system; print -r -- "start $*" >> "$D/told"; print ready
while true; do
  sysread -t 0.05 part
  case $? in 0) print -rn -- "$part" >> "$D/told"; [[ $part == *quit* ]] && break ;; 5) break ;; esac
  [[ -e $D/hears ]] && mv "$D/hears" "$D/heard" && cat "$D/heard"
done
print closed
EOF
chmod +x "$T/ears"
}
within() {   # within SECONDS 'condition': wait until it is true
  local tries_left=$(( $1 * 20 ))   # a name no condition uses
  while (( tries_left-- > 0 )); do eval "$2" && return 0; sleep 0.05; done
  return 1
}
check() {   # check "what" SECONDS 'condition'
  if within $2 "$3"; then print -r -- "ok    $1"; else print -r -- "FAIL  $1"; fi
}
prepare() {   # prepare NAME [OPTION...]: the files for one Offhand window, in $D
  disarmed "$A/lib/listen.js" || { refuse "the listener isn't disarmed"; exit 2; }
  D="$T/$1"; mkdir -p "$D"; : > "$D/tasks"; : > "$D/bubble"; : > "$D/out"
  export D T BUBBLE_LOG="$D/bubble" OFFHAND_CLAUDE="$T/brain" OFFHAND_CODEX="$T/brain" OFFHAND_STATE="$D/state" OFFHAND_LISTEN_TEST=1
  export OFFHAND_INSTANT=${INSTANT:-0}   # here even "open the calculator" is a task for the AI; limits-test.sh tests the instant commands
  unset OFFHAND_BUBBLE OFFHAND_VOICE OFFHAND_BRAIN OFFHAND_MODEL
  export OFFHAND_FIRST_LOOK=${OFFHAND_FIRST_LOOK:-1} OFFHAND_ASK=${OFFHAND_ASK:-less}   # these tests were made with these two. They are off for new users, see /look and /ask
  export OFFHAND_HANDS_FREE=${LISTENS:-0}   # otherwise every window here would begin to listen, see listens_part
  command=("$A/offhand" --dry-run --fake-screen "$A/lib/prompt.md" "${@[2,-1]}")
}
started() {   # wait for the window, and for its listener if it has one
  within 10 'shows /quit && RUN=($D/state/run.*) && [[ -n $RUN ]] && heard ready && { [[ $command == *--no-bubble* ]] || grep -q ready "$D/bubble"; }' || print "FAIL  ${D:t}: the window didn't start"
  RUN=$RUN[1]
}
open_window() {   # interactive mode without a terminal; `types` writes to its input
  prepare "$@"; mkfifo "$D/in"
  $command < "$D/in" > "$D/out" 2>&1 &
  WINDOW=$!
  exec 3> "$D/in"
  started
}
open_terminal() {   # interactive mode in a real terminal; `types` presses the keys
  zmodload zsh/zpty || exit 1
  prepare "$@"
  zpty -b -e W "print \$\$ > ${(q)D}/pid; exec ${(j: :)${(@q)command}} > ${(q)D}/out 2>&1"
  started; WINDOW=$(<"$D/pid")
}
types() { if [[ -s $D/pid ]]; then zpty -w W "$1"; else print -r -- "$1" >&3; fi; }
says() { print -r -- "$1" > "$RUN/spoken.tmp" && mv "$RUN/spoken.tmp" "$RUN/voice-task"; }   # what the listening box does
heard() { grep -q -- "$1" "$D/state/listen.log" 2>/dev/null; }
shows() { grep -qF -- "$1" "$D/out"; }
tasks() { local n=$(wc -l < "$D/tasks"); print $n; }
last_task() { tail -n 1 "$D/tasks"; }
bubble() { cat "$D/bubble"; }
free() { [[ ! -e $RUN/busy ]]; }
gone() {   # a process in a terminal can only end once someone has read what the terminal shows
  [[ -s $D/pid ]] && while zpty -r -t W seen 2>/dev/null; do :; done
  ! kill -0 $1 2>/dev/null
}
box() {   # box WORD: the listening box in its test mode (see listen.js)
  print -r -- "$1" > "$RUN/word.tmp" && mv "$RUN/word.tmp" "$RUN/listen.request"
  within 3 '[[ ! -e $RUN/listen.request ]]'
}
talk() {   # talk WORDS: hold the keys, talk, let go
  local n=$(grep -c opened "$D/state/listen.log")
  box hold; within 3 '(( $(grep -c opened "$D/state/listen.log") > n ))'
  box "say $1"; sleep 0.2; box "let go"
}
slot() { while (( ${(M)#${(v)jobstates}:#running*} >= 3 )); do sleep 0.05; done; }   # no more than 3 at a time: each window starts several helpers
INTERRUPTED='(I interrupted you to say this.)' STOPPED='(I had stopped you. The stop is over now, and this is my next message.)'
left_over() { ps -axww -o command= | grep -F "$D/state" | grep -vE '^(/usr/bin/|/bin/)?(grep|ps) |/usr/bin/(swift|clang|ld)' > /dev/null; }   # a part of Offhand. Apple's compiler may still build a helper for this new folder
DURING='(I say this while you are working.)'
ANSWER='(This is my spoken answer to the question you just asked in the dialog. The dialog is closed now.)'

thinking_part() (   # while you pause, the AI already thinks about what you have said
  started() { within 10 'shows /quit && RUN=($D/state/run.*) && [[ -n $RUN ]]' || print "FAIL  the window didn't start"; RUN=$RUN[1]; }
  INSTANT=1 open_window thinking --no-bubble --no-voice   # with the instant commands: they never go to the AI
  waiting() { pgrep -f "$T/brain .*$RUN/warm.*stream-json" > /dev/null; }
  speak() { print -r -- '🎤 “so then I' > "$RUN/sign"; within 4 waiting; }
  pauses() { print -rn -- "$1" > "$RUN/early.tmp" && mv "$RUN/early.tmp" "$RUN/early"; }
  sends() { says "$1"; rm -f "$RUN/early" "$RUN/sign"; }   # in this order, as lib/listen.js does it
  speak; pauses "look at the news"; check "in the pause, the AI gets your words" 3 '[[ $(last_task) == "look at the news" ]]'
  sleep 0.6; check "but its tools have to wait, and nothing is shown" 1 '[[ -s $RUN/unsure && ! -e $RUN/sure ]] && ! shows "All done." && free'
  sends "look at the news"; check "once you have finished, the same one goes on" 5 'shows "All done." && free && (( $(tasks) == 1 )) && [[ ! -e $RUN/unsure && -s $RUN/sure ]]'
  check "and what counts as asked for is what you said" 2 '[[ $(<"$RUN/asked") == "look at the news" ]]'
  speak; pauses "delete the note"; within 3 '(( $(tasks) == 2 ))'; first=$(tail -n 1 "$D/brains"); rm -f "$RUN/early"
  check "if you go on speaking, that one is ended" 4 '! kill -0 $first'
  within 4 waiting; pauses "delete the note about the trip"; check "and the next one gets everything" 4 '[[ $(last_task) == "(You may have got the beginning of this message before. This is all of it.) delete the note about the trip" ]]'
  sends "delete the note about the trip"; check "and does it once" 5 'free && (( $(tasks) == 3 )) && [[ $(<"$RUN/asked") == "delete the note about the trip" ]]'
  speak; pauses "look at the weather"; within 3 '(( $(tasks) == 4 ))'; sends "look at the weather in Boston"
  check "if other words are sent than expected, those count" 6 '[[ $(last_task) == *"look at the weather in Boston" ]] && free && (( $(tasks) == 5 ))'
  for line in "scroll down" "never open my bank" "set up for calc" "stop" "effort high"; do speak; pauses "$line"; sleep 0.3; rm -f "$RUN/early"; done
  check "what Offhand does by itself never gets there" 1 '(( $(tasks) == 5 ))'
  speak; pauses "count my tabs"; within 3 '(( $(tasks) == 6 ))'; last=$(tail -n 1 "$D/brains"); print -r -- "$(( ${$(/usr/bin/perl -MTime::HiRes=time -e 'printf "%d", time * 1000')} )) Esc held down" > "$RUN/halted"
  check "a stop in the pause ends it" 3 '! kill -0 $last'; sleep 3.2
  speak; pauses "read my mail"; within 3 '(( $(tasks) == 7 ))'; last=$(tail -n 1 "$D/brains"); types "/quit"; check "closing Offhand ends it" 5 'gone $WINDOW && ! kill -0 $last && ! left_over'
)

spoken_part() (
  export ANTHROPIC_API_KEY=made-up ANTHROPIC_BASE_URL=http://127.0.0.1:9 CLAUDE_CODE_USE_BEDROCK=1 CODEX_API_KEY=made-up
  open_window spoken --no-bubble
  check "the listener has all three shortcuts" 3 'heard "ready.*right Shift.*right Control.*Cmd+Comma"'
  odd='He said "hi" & paid $5 for `café` \n 👋'
  talk "$odd"
  check "Offhand is marked busy while a task runs, with its process ID" 4 '[[ -e $RUN/busy && $(<"$RUN/busy") == $WINDOW ]]'
  check "a spoken task reaches the AI word for word" 4 '[[ "$(<"$D/tasks")" == "$odd" ]]'
  check "Offhand is free again afterwards" 6 'free'
  check "the window shows what was said" 1 'shows "🎤 $odd"'
  check "the AI can only use your plan's login, no API key or other account" 1 '[[ -s $D/env ]] && ! grep -qE "^(ANTHROPIC_|CLAUDE_CODE_USE_|CODEX_)" "$D/env"'
  says "Stop."; check "saying Stop when nothing runs starts nothing" 3 'shows "Nothing is running." && (( $(tasks) == 1 ))'
  says "Quit."; check "saying Quit closes Offhand" 4 'gone $WINDOW'
  check "its listener goes too" 5 '! left_over'
  check "nothing is left in the state folder" 2 '[[ ! -d $RUN && ! -e $D/state/listener && ! -e $D/state/listening ]]'
)

talking_part() (   # talking while a task runs
  open_window talking
  types "wait for the report"; within 6 'shows "Working on it."'
  types "typed meanwhile"
  talk "Make it short."
  check "the listening box opens during a task" 3 'heard "opened (hold) during a task"'
  check "what you say interrupts the AI, and it goes on with that" 6 '[[ $(sed -n 2p "$D/tasks") == "$INTERRUPTED Make it short." ]]'
  check "it still knows the conversation" 1 'grep -qx -- --resume "$D/args" && grep -qx talk-1 "$D/args"'
  check "a line typed during the task comes after that" 6 '[[ $(sed -n 3p "$D/tasks") == "typed meanwhile" ]]'
  within 6 'free && (( $(grep -c "✅" "$D/out") == 2 ))'
  check "the window shows your words, without the note for the AI" 1 'shows "🎤 Make it short." && ! shows "interrupted you"'
  check "it doesn't look like an error or an emergency stop" 1 '! grep -qiE "stopp|error|✖" "$D/out" "$D/bubble"'
)

stopping_part() (   # stopping by voice, in the window and with the emergency stop
  open_window stopping
  for word in "Stop." "never mind!" "CANCEL"; do
    types "wait $word"; within 6 '[[ $(last_task) == *"wait $word" ]] && grep -q "live Working" "$D/bubble"'
    says "$word"; check "\"$word\" stops the task and starts nothing" 6 'shows "Stopping: you said \"$word\"" && [[ $(bubble | tail -n 1) == "end ■ Stopped: you said \"$word\"" ]] && free && [[ $(last_task) == *"wait $word" ]]'
    : > "$D/bubble"
  done
  types "wait again"; within 6 '[[ $(last_task) == "$STOPPED wait again" ]]'
  check "the next task tells the AI that the stop is over" 1 '[[ $(last_task) == "$STOPPED wait again" ]] && grep -qx talk-1 "$D/args"'
  types "typed too late"; types "and this"; sleep 0.2
  print "Esc held down" > "$RUN/STOP"; says "Now the news."
  check "after an emergency stop, a spoken task still runs" 6 '[[ $(last_task) == "$STOPPED Now the news." ]]'
  within 6 'free'; types "/new"; types "fresh start"
  check "but what was typed during the task doesn't" 6 'shows "What you typed during the task was dropped." && [[ $(tail -n 2 "$D/tasks") == "$STOPPED Now the news."$'\''\n'\''"fresh start" ]]'
  check "/new starts a conversation without the old one" 1 '! grep -qx talk-1 "$D/args"'
  within 6 free; types "hello again"; within 6 '[[ $(last_task) == *"hello again" ]] && free && [[ $(bubble | tail -n 1) == "end ✅ All done." ]]'
  says "Stop."; check "\"stop\" after a task ends the answer that is still being shown" 3 '[[ $(bubble | tail -n 1) == "end ■ Stopped." ]]'
  types "and hello"; within 6 '[[ $(last_task) == *"and hello" ]] && free && [[ $(bubble | tail -n 1) == "end ✅ All done." ]]'; halts "you said \"stop\""
  check "so does a stop that only the listener or the watcher has noticed" 3 '[[ $(bubble | tail -n 1) == "end ■ Stopped." ]]'
)

halts() { local -i ms="EPOCHREALTIME * 1000 + ${2:-0}"; print -r -- "$ms $1" > "$RUN/halted"; }   # what the listening box and the watcher do
just_before_part() (   # a stop just before a task begins: that one must not run, and the next one must
  zmodload zsh/datetime; open_window just_before; local n=0 i bad=0
  for i in {1..8}; do   # stopped while the line or the words are on their way
    if (( i % 2 )); then halts "Esc held down"; types "typed $i"; else says "spoken $i"; halts "Esc held down"; fi
    within 3 '(( $(grep -c "Stopped before it began" "$D/out") == i ))' || bad=1
  done
  check "stop, 8 times just before a task begins: none of them runs" 1 '(( ! bad && $(tasks) == 0 )) && free'
  bad=0
  for i in {1..8}; do   # typed or spoken after the stop
    halts "Esc held down" -500; if (( i % 2 )); then types "after $i"; else says "after $i"; fi
    within 5 '[[ $(last_task) == *"after $i" ]]' || bad=1; within 5 free
  done
  check "8 times a new task half a second after a stop: all of them run" 1 '(( ! bad && $(tasks) == 8 ))'
  bad=0
  for i in {1..4}; do   # you say something new during a task, and then stop: neither goes on
    types "wait $i"; within 5 '[[ $(last_task) == *"wait $i" ]] && [[ -s $RUN/session ]]'
    says "instead $i"; within 3 '[[ -s $RUN/STOP ]]'
    if (( i % 2 )); then halts "Esc held down"; else kill -INT $WINDOW; fi
    within 5 'free && (( $(grep -c "Stopped before it began" "$D/out") == 8 + i ))' || bad=1
  done
  check "new words during a task, and then a stop: 4 times, neither goes on" 1 '(( ! bad && $(tasks) == 12 )) && ! grep -q instead "$D/tasks"'
  types "and now"; check "the next task runs, and the AI knows about the stop" 6 '[[ $(last_task) == "$STOPPED and now" ]]'
)

asking_part() (   # "Can I ...?": the question appears in this window, and the task goes on with the answer. No window opens, and nothing is interrupted.
  open_window asking; : > "$D/replies"; got() { [[ "$(tail -n 1 "$D/replies")" == $1 ]]; }
  types "needs permission one"; check "the question is in the window, with what \"always\" means" 6 'shows "❓ Can I run “deskdive doctor” in Terminal?" && shows "never asks again about normal commands in Terminal"'
  check "the tools know that they can ask here" 1 'grep -qF "\"OFFHAND_ASK_HERE\":\"1\"" "$D/args"'
  types "yes"; check "a typed answer goes to the tools, and the same task goes on" 5 'got yes && free && (( $(tasks) == 1 )) && ! shows "Stopping" && [[ $(grep -c "✅" "$D/out") == 1 ]]'
  types "needs permission two"; within 6 '(( $(grep -c "Can I run" "$D/out") == 2 ))'; says "Always."; check "so does a spoken one" 5 'got "Always." && free && (( $(tasks) == 2 )) && shows "🎤 Always."'
  types "needs permission three"; sleep 0.1; types "yes, and this is my next task"; within 6 '(( $(grep -c "Can I run" "$D/out") == 3 ))'; sleep 0.4; check "what you had typed before the question is no answer" 1 '(( $(wc -l < "$D/replies") == 2 ))'
  types "use the other folder"; check "but the next words are, whatever they say" 5 'got "use the other folder"'; check "and the earlier line is the next task" 6 '[[ $(last_task) == *"yes, and this is my next task" ]] && free && (( $(tasks) == 4 ))'
  types "needs permission four"; within 6 '(( $(grep -c "Can I run" "$D/out") == 4 ))'; types "stop"; check "\"stop\" stops the task" 5 'shows "Stopping: you typed \"stop\"" && free && (( $(wc -l < "$D/replies") <= 4 ))'
  within 3 free; types "needs careful permission"; check "about money and security, it says that it asks every time" 6 'shows "money, security and dangerous commands are asked every time"'; types "no"; check "a No arrives, too" 5 'got no && free'
  types "/always"; check "/always: nothing yet" 3 'shows "Nothing is allowed for good"'; printf 'run\tTerminal\t\tdeskdive\nrun\tTerminal\t\t= date\nsend\tGoogle Chrome\tcanvas.example.edu\t\nchange\tDiscord\t\tleave group\n' > "$D/state/always"
  types "/always"; check "/always shows it in plain words" 3 'shows "1. in Terminal, run normal commands" && shows "2. send on canvas.example.edu" && shows "3. click \"leave group\" in Discord"'
  types "/always forget 2"; check "and takes one back" 3 'shows "Offhand asks again before it may: send on canvas.example.edu" && (( $(wc -l < "$D/state/always") == 2 )) && ! grep -q canvas "$D/state/always"'
  types "Always ask me before you send something"; check "a rule to be asked ends all of it" 6 'shows "also about what you had allowed for good" && [[ ! -e $D/state/always ]] && free'
  printf 'run\tTerminal\t\tdeskdive\n' > "$D/state/always"; types "/always forget"; check "or all at once" 3 '[[ ! -e $D/state/always ]]'
)
listens_part() (   # hands-free mode is on from the start, unless you don't want that
  export OFFHAND_EARS=$T/ears; ears_here; LISTENS=1 open_window listens; check "it listens as soon as it has started" 6 'heard "hands-free: listening" && shows "or just talk"'
  says "remember this"; within 6 '(( $(tasks) == 1 )) && free'; first=$RUN w1=$WINDOW d1=$D; D2=$T/listens2; mkdir "$D2"; : > "$D2/tasks"; : > "$D2/bubble"; mkfifo "$D2/in"
  D=$D2 BUBBLE_LOG=$D2/bubble "${command[@]}" < "$D2/in" > "$D2/out" 2>&1 & second=$!; exec 4> "$D2/in"; check "a second window doesn't listen as well, and says so" 10 'grep -q "Another Offhand window is already listening" "$D2/out" && (( $(grep -c "^on" "$d1/ears-log") == 1 )) && [[ ! -s $D2/ears-log ]]'
  exec 4>&-; within 8 '! kill -0 $second 2>/dev/null'
  types "/hands-free at start off"; check "it can be switched off for good" 3 'shows "starts without listening" && [[ -e $D/state/starts-quiet ]]'; print "talk off" > "$RUN/listen.request"; within 20 'heard "microphone is off" && [[ ! -e $RUN/ears ]]'; types "/restart"; within 20 'shows "Our conversation goes on"'; sleep 1.5
  check "/restart leaves it off if you had switched it off" 1 '(( $(grep -c "^on" "$D/ears-log") == 1 ))'; within 8 '(( $(grep -c ready "$D/state/listen.log") >= 3 ))'; types "/quit"; within 6 'gone $WINDOW'
  "${command[@]}" < /dev/null > "$D/out" 2>&1; check "then the next start is quiet" 1 '(( $(grep -c "^on" "$D/ears-log") == 1 )) && shows "press Cmd+Comma and talk"'
  mkfifo "$D/in2"; "${command[@]}" < "$D/in2" > "$D/out" 2>&1 & WINDOW=$!; exec 3> "$D/in2"; within 10 'shows /quit'; types "/hands-free at start on"; check "and on again" 3 'shows "listens as soon as it starts" && [[ ! -e $D/state/starts-quiet ]]'; types "/quit"; within 6 'gone $WINDOW'
)
restart_part() (   # /restart: the same window and the same conversation, with the newest version. And by itself when there is one.
  export OFFHAND_EARS=$T/ears OFFHAND_VERSION_FILE=$T/restart.version OFFHAND_VERSION_EVERY=1 OFFHAND_AWAKE_FOR=1; print one > "$OFFHAND_VERSION_FILE"; ears_here
  cp -Rp "$A" "$T/new copy"; A="$T/new copy"; open_window restart; types "remember the blue door"; within 6 '(( $(tasks) == 1 )) && free'; types "/limit 33 300"; within 3 'shows "after 33 steps"'
  first=$RUN; types "/restart"; check "/restart: the same window goes on, in a folder of its own" 12 'shows "Offhand has restarted. Our conversation goes on." && RUN=($D/state/run.*(N)) && [[ $#RUN == 1 && $RUN[1] != $first ]] && kill -0 $WINDOW'; RUN=$RUN[1]
  check "it doesn't greet you again, and nothing is left of the old one" 3 '! shows "Last time" && (( $(grep -c "/quit" "$D/out") == 1 )) && [[ -z "$(print $D/state/restart.*(N))" ]] && (( $(pgrep -f "listen.js.*$D/state" | wc -l) == 1 ))'
  within 8 '[[ -s $D/state/listener ]] && (( $(grep -c ready "$D/state/listen.log") >= 2 ))'; : > "$D/args"; types "and open it"; check "the AI still has the conversation" 8 '(( $(tasks) == 2 )) && free && grep -qx -- --resume "$D/args" && grep -qx talk-1 "$D/args" && [[ $(last_task) == "and open it" ]]'
  print press > "$RUN/listen.request"; within 6 'heard "hands-free: listening"'; n=$(grep -c "hands-free: listening" "$D/state/listen.log"); says "Restart Offhand."; check "by voice, too, and hands-free mode is on again afterwards" 15 '(( $(grep -c "hands-free: listening" "$D/state/listen.log") == n + 1 && $(grep -c "Our conversation goes on" "$D/out") == 2 ))'
  check "with only one microphone: the old one was off before" 2 '[[ "$(cat "$D/ears-log")" == $'"'"'on\noff\non'"'"' ]]'; RUN=($D/state/run.*(N)); RUN=$RUN[1]
  sed -i '' 's/^banner() {/banner() { # newer/; s/This is the new version of Offhand/This is version two/' "$A/offhand"; types "wait for it"; within 6 '[[ $(last_task) == *"wait for it" ]] && ! free'; print two > "$OFFHAND_VERSION_FILE"; sleep 2.5; check "a new version waits until the task is over" 1 '! shows "version two" && ! free'
  says "Stop."; check "then the window takes it over by itself" 15 'shows "This is version two. Our conversation goes on."'; RUN=($D/state/run.*(N)); RUN=$RUN[1]
  within 8 '(( $(grep -c ready "$D/state/listen.log") >= 4 ))'; print "if then (" >> "$A/lib/asking.zsh"; print three > "$OFFHAND_VERSION_FILE"; check "one with an error isn't taken over, and it says so once" 6 'shows "it has an error, so this window stays with the old one"'
  types "still there"; check "and the window goes on working" 8 '[[ $(last_task) == *"still there" ]] && free && (( $(grep -c "it has an error" "$D/out") == 1 ))'
  types "/quit"; check "quitting still quits" 8 'gone $WINDOW && ! left_over'
  sed -i '' '$d' "$A/lib/asking.zsh"; open_terminal restart_tty; first=$RUN; types "/restart"; within 12 'shows "Our conversation goes on"'; RUN=($D/state/run.*(N)); RUN=$RUN[1]; within 8 '(( $(grep -c ready "$D/state/listen.log") >= 2 ))'
  types "hello there"; check "the same in a real terminal" 8 '[[ $(last_task) == *"hello there" && $RUN != $first ]] && free'; types "/quit"; within 6 'gone $WINDOW'
)
button_stop_part() (   # finding 6 of the review of 26 December 2026: what was typed into the round button before a stop must not start after it
  zmodload zsh/datetime; heard() { return 0; }; open_window button_stop --no-voice   # without voice there is no listener that could tidy up
  clicked() { print -r -- "$1" > "$RUN/clicked.tmp"; [[ -n ${2:-} ]] && touch -t "$(strftime %Y%m%d%H%M.%S $(( EPOCHSECONDS - $2 )))" "$RUN/clicked.tmp"; mv "$RUN/clicked.tmp" "$RUN/voice-task"; }   # what lib/button.swift does: the file says when
  for how in watcher Ctrl+C; do
    types "wait $how"; within 6 '[[ $(last_task) == *"wait $how" ]] && ! free'
    # The words are on their way, then comes the stop, and only then does the launcher look.
    print -r -- "Open YouTube" > "$RUN/clicked.tmp"; sleep 0.05
    if [[ $how == watcher ]]; then halts "Esc held down"; print "Esc held down" > "$RUN/STOP"; mv "$RUN/clicked.tmp" "$RUN/voice-task"
    else kill -INT $WINDOW; sleep 0.02; mv "$RUN/clicked.tmp" "$RUN/voice-task"; fi
    within 6 free; sleep 0.6; check "$how: what was sent before the stop doesn't start after it" 1 '! grep -q "Open YouTube" "$D/tasks" && free && [[ ! -e $RUN/voice-task ]]'
  done
  clicked "an old one" 3; sleep 0.5; check "nor what turns up even later" 1 '! grep -q "an old one" "$D/tasks" && free'
  clicked "and this is new"; check "what is sent after the stop does, once" 6 '(( $(grep -c "and this is new" "$D/tasks") == 1 )) && free'
  types "wait once more"; within 6 '[[ $(last_task) == *"wait once more" ]] && ! free'; halts "Esc held down"; print "Esc held down" > "$RUN/STOP"; sleep 0.4; clicked "right after it"
  check "also if the stop is still going on" 6 '[[ $(last_task) == "$STOPPED right after it" ]] && free'
)

limits_part() (   # pausing to save AI usage, and who may allow more
  open_window limits
  pauses() { grep -c "Paused to save your AI usage" "$D/out"; }
  types "/limit 10 40"; check "a lower limit counts at once" 3 'shows "pauses and asks after 10 steps in one task, and after 40 in one window"'
  types "do the steps"; check "a task pauses at the limit, and says why" 6 'free && shows "This task has taken 10 steps." && shows "Say or type \"continue\"" && (( $(tasks) == 1 ))'
  check "it is not called an emergency stop" 1 '! grep -qi "stopp" "$D/out" && bubble | tail -n 1 | grep -q "end ⏸ Paused"'
  types "Continue."; check "\"continue\" goes on, and the AI must ask again before risky steps" 6 '(( $(pauses) == 2 || $(tasks) == 2 )) && [[ $(last_task) == "(You were paused, only to save"*"ask again, even if I said yes"*"Continue." ]]'
  within 6 free; types "a question comes"; check "a question to you is never cut off by the limit" 6 'shows "asking you: Send it?" && free'
  types "more steps"; within 6 '(( $(tasks) == 4 )) && free'; types "even more steps"; within 6 '(( $(tasks) == 5 )) && free'
  check "a window has a limit of its own" 2 'shows "This window has used 4"'
  n=$(pauses); types "hello"; check "an answer without any steps still works then" 6 '(( $(tasks) == 6 )) && free && (( $(pauses) == n ))'

  types "/limit 100"$'\n'"yes"; check "a \"yes\" that was typed before the question doesn't count" 3 'shows "Type yes to allow it"'
  types "no"; check "without your yes, nothing changes" 3 'shows "Nothing was changed." && [[ $(<"$D/state/limit") == "10 40" ]]'
  types "wait here"; within 6 'grep -q "wait here" "$D/tasks" && shows "Working on it."'
  types "/long 500"; types "yes"; says "stop now please"; within 6 '[[ $(last_task) == *"stop now please" ]] && free'
  check "nor does one typed during a task, for example by the AI" 3 '(( $(grep -c "Type yes to allow it" "$D/out") == 2 )) && ! shows "Now type or say the long job"'
  types "no"; within 3 '(( $(grep -c "Nothing was changed" "$D/out") == 2 ))'
  n=$(tasks); says "/long 500"; sleep 0.3; check "a voice can't allow a long job" 3 '(( $(grep -c "Type yes to allow it" "$D/out") == 2 && $(tasks) == n ))'
  mkdir "$D/state/run.other"; print $$ > "$D/state/run.other/busy"; types "/long 500"; check "nor can anyone while an Offhand is working" 3 'shows "Offhand is working on a task right now"'; rm -r "$D/state/run.other"
  types "/long 70"; within 3 '(( $(grep -c "Type yes to allow it" "$D/out") == 3 ))'; types "yes"; within 3 'shows "Now type or say the long job"'
  n=$(pauses); types "all the steps"; check "a long job that you have allowed runs to its end" 8 '[[ $(last_task) == *"all the steps" ]] && free && (( $(pauses) == n )) && shows "60 steps"'
  types "/limit 10 1000"; within 3 '(( $(grep -c "Type yes to allow it" "$D/out") == 4 ))'; types "yes"; within 3 '[[ $(<"$D/state/limit") == "10 1000" ]]'
  types "steps once more"; check "after it, the usual limit counts again" 6 '[[ $(last_task) == *"steps once more" ]] && free && (( $(pauses) == n + 1 ))'
  types "/usage"; check "/usage shows what this window has used" 3 'shows "This window so far: "'
)
afresh_part() (   # a long conversation starts afresh, and keeps every word of yours
  open_window afresh; local rule='Rule: never press "Send" & never spend more than $20, even if I ask later.'
  types "$rule This one is big."; within 6 '(( $(tasks) == 1 )) && free'
  types "wait for the invoices"; within 6 '(( $(tasks) == 2 )) && [[ $(grep -c "Working on it." "$D/out") == 1 ]]'; says "Stop."; within 6 'free && shows "Stopped."'
  types "next, also big"; within 6 '(( $(grep -c "All done" "$D/out") >= 2 )) && free'; : > "$D/tasks"; : > "$D/args"
  types "What now?"; check "a long conversation starts afresh" 6 'grep -q "What now?" "$D/tasks" && ! grep -qx -- --resume "$D/args"'
  check "an early rule is still there, word for word" 1 'grep -qF -- "User: $rule This one is big." "$D/tasks"'
  check "so is a task that you stopped, as unfinished" 1 '[[ "$(<"$D/tasks")" == *"User: wait for the invoices"$'\''\n'\''"You: (The user stopped this before it was finished.)"* ]]'
  check "and what you allowed in a dialog, only for what it was about" 1 '[[ "$(<"$D/tasks")" == *"You asked in a dialog: Send \"Hi\" to Ann?"$'\''\n'\''"She is waiting."$'\''\n'\''"The user answered: Yes"* ]] && grep -q "A yes in a dialog counted only for what it was about" "$D/tasks"'
  within 6 free; types "And then?"; check "the one after that goes on normally" 6 '[[ $(last_task) == "And then?" ]] && grep -qx -- --resume "$D/args"'
)

questions_part() (   # the AI asks something in a dialog, and you say the answer
  open_window questions --no-bubble
  types "ask me"; within 6 'shows "Working on it."'
  says "No."; check "a spoken answer reaches the AI as the answer" 6 '[[ $(last_task) == "$ANSWER No." ]]'
  within 6 'free'; types "wait a bit"; within 6 '(( $(grep -c "Working on it." "$D/out") == 2 ))'
  says "Hurry up."; check "an old question doesn't count any more" 6 '[[ $(last_task) == "$INTERRUPTED Hurry up." ]]'
  within 6 'free'; types "ask again"; within 6 '(( $(grep -c "Working on it." "$D/out") == 3 ))'
  says "Cancel."; check "\"cancel\" is not an answer: it stops the task" 6 'shows "you said \"Cancel.\"" && free && [[ $(last_task) == "ask again" ]]'
)

ends_part() (   # tasks that end in unusual ways
  open_window ends
  types "slowly open the mail"; within 6 '(( $(tasks) == 1 ))'
  says "And read it."; check "if the AI hadn't read the task yet, it hears about it" 6 '[[ $(last_task) == "(I interrupted you to say this. You hadn'\''t read my message before it yet: \"slowly open the mail\") And read it." ]]'
  within 6 'free'; types "trail off"; check "a bubble doesn't stay if the AI ends without a result" 6 'bubble | grep -qx "end The end is missing."'
  within 6 'free'; types "drag it"; within 6 '[[ -s $D/other\ window ]] && shows "Working on it."'
  says "stop"; check "a tool server that is left behind can still let go of the mouse button" 6 '[[ -s $D/let\ go && $(<"$D/let go") == "offhand-run-$WINDOW" ]] && free'
  types "offline now"; check "without internet it says so once, in plain words" 6 '(( $(grep -c "No connection to Claude. Is the internet on?" "$D/out") == 1 )) && shows "Check the internet, then give the task again."'
  within 6 free; types "and now"; check "and the next task works" 6 '[[ $(last_task) == *"and now" ]] && free'
  other=$(<"$D/other window"); check "and the one of another Offhand is left alone" 1 '! gone $other && ! pgrep -f "offhand-run-$WINDOW\$" > /dev/null'
  kill -KILL $other
  exec 3>&-; check "Offhand closes at the end of the input" 5 'gone $WINDOW'
)

typed_part() (   # in a real terminal, where half a line waits for Return
  open_terminal typed --no-bubble
  zpty -w -n W "typed ta"; within 4 'zpty -r -t W seen "*typed ta"'
  says "spoken first"
  check "a spoken task runs while a line is half typed" 5 '[[ "$(<"$D/tasks")" == "spoken first" ]]'
  within 6 'free'; check "the terminal then shows the half-typed line again" 3 'zpty -r -t W seen "*typed ta"'
  types "sk"; check "and it arrives whole" 4 '[[ $(last_task) == "typed task" ]]'
  within 6 'free'; types ""; types "- wait"; within 6 'shows "Working on it."'
  check "a task may start with a dash, and an empty line isn't one" 1 '[[ $(last_task) == "- wait" ]] && (( $(tasks) == 3 ))'
  zpty -w W "too late"; zpty -w -n W "half a li"; sleep 0.2; zpty -w -n W $'\x03'
  check "Ctrl+C stops the task" 5 'shows "Stopped." && free'
  types "go on"; check "what was typed before that is gone, also half a line" 5 '[[ $(last_task) == "$STOPPED go on" ]] && (( $(tasks) == 4 ))'
  within 6 'free'; types "/foo bar"; check "an unknown command says so" 5 'shows "There is no command /foo."'
  types "/tmp/a.txt is a file"; check "but a task may start with a path" 5 '[[ $(last_task) == "/tmp/a.txt is a file" ]] && (( $(tasks) == 5 ))'
  within 6 'free'; types "help"; check "\"help\" shows the help" 5 'shows "Hands-free: press Cmd+Comma" && (( $(tasks) == 5 ))'
  types "/quit"; check "typing /quit closes Offhand" 5 'gone $WINDOW'
)

piped_part() (
  prepare piped --no-bubble --no-voice
  print -rn -- $'first task\nsecond task' | $command > "$D/out" 2>&1 &
  WINDOW=$!
  check "piped-in tasks run one after another, also the last line without a line end" 10 '[[ "$(<"$D/tasks")" == $'\''first task\nsecond task'\'' ]]'
  check "Offhand closes at the end of the input" 5 'gone $WINDOW'
  prepare "no input" --no-bubble --no-voice
  $command <&- > "$D/out" 2>&1 & WINDOW=$!
  check "it also closes if it has no input at all" 6 'gone $WINDOW && shows /quit'; kill $WINDOW 2>/dev/null
)

one_task_part() (   # offhand "task": both AIs
  for brain in claude gpt; do (
    prepare "one $brain" --$brain; words="wait for the secret $brain word"
    $command "$words" > "$D/out" 2>&1 < /dev/null & WINDOW=$!
    within 8 'shows "Working on it."'; RUN=($D/state/run.*); RUN=$RUN[1]; running=$(ps -axww -o command=)
    check "$brain: a single task marks Offhand as busy too" 1 '[[ $(<"$RUN/busy") == $WINDOW ]]'
    check "$brain: the AI's command line doesn't show the task" 1 '[[ $(last_task) == "$words" ]] && ! grep -q secret "$D/args" && (( $(grep "secret $brain word" <<<"$running" | sort -u | wc -l) == 1 ))'
    check "$brain: its tools know when you speak" 1 'grep -F OFFHAND_LISTENING_FILE "$D/args" | grep -qF "$D/state/listening"'
    kill -INT $WINDOW; wait $WINDOW; code=$?
    check "$brain: Ctrl+C ends it, and nothing is left" 5 '(( code == 130 )) && [[ ! -d $RUN ]] && gone $(<"$D/brains") && ! left_over'
  ) done
  prepare "one failed"; $command "fail" > "$D/out" 2>&1 < /dev/null; code=$?
  check "an error of the AI's command ends with its code and a bubble" 1 '(( code == 3 )) && shows "exited with an error (code 3)" && bubble | grep -q "^end ✖"'
)

two_windows_part() (
  disarmed "$A/lib/listen.js" || { refuse "the listener isn't disarmed"; exit 2; }
  D="$T/two"; mkdir -p "$D/a" "$D/b"
  export OFFHAND_LISTEN_TEST=1
  sleep 40 & a=$!
  sleep 40 & b=$!
  osascript -l JavaScript "$A/lib/listen.js" "$D/a" $a "$D/owner" 2> "$D/a.log" &
  within 5 'grep -q ready "$D/a.log"'
  osascript -l JavaScript "$A/lib/listen.js" "$D/b" $b "$D/owner" 2> "$D/b.log" &
  check "a second window gets all shortcuts" 5 'grep -q "ready.*right Shift.*right Control.*Cmd+Comma" "$D/b.log"'
  check "the first window gives them up" 4 'grep -q another "$D/a.log"'
  rm -rf "$D/b"
  check "the first window gets them back when the second closes" 5 '(( $(grep -c "ready.*right Shift.*right Control.*Cmd+Comma" "$D/a.log") == 2 ))'
  kill $a $b 2>/dev/null
  check "a listener leaves when its Offhand is gone" 4 '! pgrep -f "listen.js $D/a" > /dev/null'
)

leaving_part() (   # every way out, at the prompt and during a task: is everything gone?
  leave() (   # leave "WAY" HOW [during a task]
    open_terminal "leaving $1"; [[ -n $3 ]] && { types "wait"; within 8 '[[ -s $D/brains ]] && grep -q "live Working" "$D/bubble"'; }
    case $2 in
      HUP|TERM|KILL) kill -$2 $WINDOW ;;
      close) zpty -d W ;;
      *) zpty -w -n W "$2" ;;
    esac
    if [[ $2 == KILL ]]; then check "$1: the listener and the bubble leave" 6 'gone $WINDOW && ! pgrep -f "(listen|bubble).js $D/state" > /dev/null'; kill $(<"$D/brains"); return; fi
    check "$1: everything is gone" 8 'gone $WINDOW && ! left_over && [[ ! -d $RUN && ! -e $D/state/listener ]] && { [[ ! -s $D/brains ]] || gone $(<"$D/brains"); } && [[ $(bubble | tail -n 1) == hide ]]'
  )
  for way in "typing quit" "Ctrl+C" "Ctrl+D" "closing the window" "a hangup" "terminate" {"closing the window","a hangup","terminate","a crash"}" during a task"; do
    slot
    case $way in
      typing*) how=$'quit\n' ;; Ctrl+C) how=$'\x03' ;; Ctrl+D) how=$'\x04' ;; closing*) how=close ;;
      *hangup*) how=HUP ;; terminate*) how=TERM ;; *crash*) how=KILL ;;
    esac
    leave "$way" "$how" ${(M)way:#*task} &
  done
  wait
)

# A stand-in for lib/ears: it "hears" the lines that a test puts into $D/hears, and writes down what it is told.
ears_here
hears() { print -r -- "$1"$'\t'"$2" > "$D/hears.tmp" && mv "$D/hears.tmp" "$D/hears"; within 3 '[[ ! -e $D/hears ]]'; }

quick_part() (   # two prompts in quick succession, on a Mac so busy that Offhand needs a second to begin with the first
  export OFFHAND_EARS=$T/ears
  cp -Rp "$A" "$T/slow copy"; A="$T/slow copy"
  sed -i '' 's/^  (( PICKED )) || PICKED=$EPOCHREALTIME$/&; [[ -n $BRAIN_PID ]] || sleep 1/' "$A/offhand"; grep -q '^  (( PICKED )) || PICKED=$EPOCHREALTIME; ' "$A/offhand" || print "FAIL  the slow copy isn't slow"
  open_window quick --hands-free; within 5 'heard "hands-free: listening"'
  hears prompt "wait for the first"; within 4 'grep -q "wait for the first" "$D/out" || [[ ! -e $RUN/voice-task ]]'; sleep 0.2   # Offhand has taken it, but not begun
  hears prompt "And the second."; within 6 '[[ $(last_task) == "wait for the first" ]]'; sleep 0.5
  within 5 '[[ -s $RUN/STOP ]]'   # an interruption would show there first
  check "the second of two quick prompts reaches the AI in the middle of the first, which goes on" 3 '[[ $(last_task) == "$DURING And the second." ]] && ! free && (( $(tasks) == 2 && $(wc -l < "$D/brains") == 1 )) && [[ ! -e $RUN/STOP ]]'
  hears stop "Stop."; within 6 free
  types "/quit"; within 6 'gone $WINDOW'
)
hands_free_part() (   # talking without holding a key
  export OFFHAND_EARS=$T/ears
  open_window hands_free --hands-free
  check "--hands-free listens right away" 5 'heard "hands-free: listening"'
  check "the round button can see for certain that it is on" 2 '[[ "$(<"$RUN/hands-free")" == on ]]'
  hears prompt "Open the news."; check "what you said reaches the AI when you pause" 5 '[[ $(last_task) == "Open the news." ]] && shows "🎤 Open the news."'
  within 6 'free'; hears prompt "wait for me"; within 6 '[[ $(last_task) == "wait for me" ]] && grep -q "live Working" "$D/bubble"'
  hears prompt "Now the weather."; check "what you say during a task reaches it at once, and nothing starts anew" 2 '[[ $(last_task) == "$DURING Now the weather." ]] && ! free && (( $(wc -l < "$D/brains") == 2 ))'
  hears stop "Stop."; check "but \"stop\" stops it, and drops the rest" 5 'shows "Stopping: you said \"stop\"" && free && sleep 0.6 && [[ $(last_task) == "$DURING Now the weather." ]]'
  hears prompt "wait again"; within 6 '[[ $(last_task) == "$STOPPED wait again" ]]'; box press
  check "Cmd+Comma stops the task and switches the microphone off" 6 'shows "you switched hands-free mode off" && heard "the microphone is off" && free'
  types "/pause 3"; types "/hands-free"; check "/hands-free switches it on again, with the new /pause" 6 'grep -qx -- "start --pause 3 --level 5" "$D/told"'
  within 6 'heard "ready" && (( $(grep -c "hands-free: listening" "$D/state/listen.log") >= 2 ))'; types "/limit 5 50"; hears prompt "All the steps."
  check "a pause to save AI usage leaves the microphone on" 6 'shows "Paused to save your AI usage" && free && sleep 0.5 && (( $(grep -c "the microphone is off" "$D/state/listen.log") == 1 ))'
  check "so the button still says that it is on, and offers to go on" 1 '[[ "$(<"$RUN/hands-free")" == on && "$(<"$RUN/resume")" == <->* ]]'
  hears prompt "Continue."; check "so you can just say \"continue\"" 6 '[[ $(last_task) == *"Go on with the task now."*"Continue." ]] && free'
  print "talk off" > "$RUN/listen.request"; check "\"Turn Off\" beside \"Hands-free on\": the button sees that it is off once the microphone is" 5 '[[ ! -e $RUN/hands-free && ! -e $RUN/ears ]]'
  types "/quit"; check "closing Offhand switches the microphone off" 6 'gone $WINDOW && ! pgrep -f "${T#/private}/ears" > /dev/null'
)

commands_part() (   # Offhand's own commands, spoken in plain words
  export OFFHAND_EARS=$T/ears; ears_here
  open_window commands --hands-free; within 5 'heard "hands-free: listening"'
  hears prompt "Set noise 4."; check "\"set noise 4\" does what /noise 4 does, and no AI starts" 4 '[[ "$(<"$D/state/noise")" == 4 ]] && grep -q "Noise filter: 4" "$D/bubble" && [[ ! -s $D/tasks ]]'
  check "the microphone listens again with the new value" 5 'grep -q -- "level 4" "$D/told"'
  hears prompt "wait for me"; within 6 '[[ $(last_task) == "wait for me" && -e $RUN/takes-words ]]'
  hears prompt "Set noise to six."; check "in the middle of a task it counts at once, and the task goes on" 3 '[[ "$(<"$D/state/noise")" == 6 && $(last_task) == "wait for me" && ! -e $RUN/STOP ]] && ! free'
  hears stop "Stop."; within 5 free; hears prompt "Start a fresh conversation."; check "so does a fresh conversation" 4 'shows "Fresh conversation"'
  hears prompt "Search for noise 4."; check "but a task that only mentions it is still a task" 6 '[[ $(last_task) == *"Search for noise 4." && "$(<"$D/state/noise")" == 6 ]]'
  within 6 free; hears prompt "Only listen to your name."; check "\"only listen to your name\"" 4 '[[ "$(<"$D/state/listens")" == name ]] && grep -q "only react when you begin with" "$D/bubble"'
  rm -f "$D/state/listens"; within 6 free; n=$(wc -l < "$D/bubble"); hears prompt "This is room talk."; check "what the AI says isn't for it leaves no answer in the bubble" 6 'free && shows "(not for Offhand)" && tail -n +$(( n + 1 )) "$D/bubble" | grep -q "^hide" && ! grep -q "wasn" "$D/bubble"'
  types "/quit"; within 6 'gone $WINDOW'
)
aloud_part() (   # Offhand says its answers, but only to what you have spoken (a stand-in for lib/voice writes them down)
  export OFFHAND_EARS=$T/ears OFFHAND_SPEAKER=$T/speaker; ears_here
  print -r -- $'#!/bin/zsh\nprint "ready\tTest"; while read -r l; do print -r -- "$l" >> "$TEST_VOICED"; [[ $l == say* ]] && print "begins\nends"; done' > "$T/speaker"; chmod +x "$T/speaker"; export TEST_VOICED=$T/voiced; : > "$TEST_VOICED"
  open_window aloud --hands-free; within 5 'heard "hands-free: listening"'; voiced() { grep -qxF -- "$1" "$TEST_VOICED"; }; lines() { local n=$(grep -c '^say' "$TEST_VOICED"); print $(( n )); }
  hears prompt "Tell me something."; check "the answer to what you have spoken is said" 6 'voiced "say All done."'; within 5 free
  n=$(lines); types "typed this time"; within 6 '[[ $(last_task) == *"typed this time" ]] && free'; sleep 0.6; check "what you have typed is answered in writing" 1 '(( $(lines) == n ))'
  hears prompt "This is room talk."; within 6 '[[ $(last_task) == *"room talk." ]] && free'; sleep 0.6; check "\"that wasn't for me\" is never said" 1 '(( $(lines) == n ))'
  hears prompt "Ask and wait."; within 6 '[[ -e $RUN/takes-words ]] && grep -q "live Working" "$D/bubble"'; hears prompt "No, never mind that."; check "what you ask in the middle of a task is answered at once" 4 'voiced "say All right."'; within 6 free
  hears prompt "Stop talking to me."; check "\"stop talking to me\"" 4 '[[ "$(<"$D/state/speaks")" == off ]]'; n=$(lines); hears prompt "Tell me more."; within 6 '[[ $(last_task) == *"Tell me more." ]] && free'; sleep 0.6; check "then it only shows its answers" 1 '(( $(lines) == n ))'
  hears prompt "Talk to me."; check "\"talk to me\" brings the voice back, and it says so" 4 'voiced "say I say my answers now." && [[ ! -e $D/state/speaks ]]'
  types "/quit"; within 6 'gone $WINDOW'
)
later_part() (   # "tell me when ...": the AI gives an order, its task is over, and a small process looks (here a stand-in: the test writes the orders and what happens)
  export OFFHAND_EARS=$T/ears OFFHAND_SPEAKER=$T/speaker2 OFFHAND_WATCHER=$T/looks; ears_here
  print -r -- $'#!/bin/zsh\nprint "ready\tTest"; while read -r l; do print -r -- "$l" >> "$TEST_VOICED"; [[ $l == say* ]] && print "begins\nends"; done' > "$T/speaker2"; chmod +x "$T/speaker2"; export TEST_VOICED=$T/voiced2; : > "$TEST_VOICED"
  print -r -- $'#!/bin/zsh\nprint $$ >> "$D/looking"; while [[ -s $1 ]] && kill -0 $2 2>/dev/null; do sleep 0.1; done' > "$T/looks"; chmod +x "$T/looks"
  open_window later --hands-free; within 5 'heard "hands-free: listening"'; voiced() { grep -qxF -- "$1" "$TEST_VOICED"; }
  order() { print -r -- "$1"$'\t'"$2"$'\t'"$3"$'\t'"$4"$'\t'"$5"$'\t{"id":"'"$1"'"}' >> "$RUN/watch.new"; }; happened() { print -r -- "$1"$'\t'"$2"$'\t'"$3" >> "$RUN/watched"; }
  looks() { [[ -s $D/looking ]] && kill -0 $(tail -1 "$D/looking") 2>/dev/null; }; waits() { [[ -s $RUN/watching && "$(<"$RUN/watching")" == "$1" ]] && looks; }; nothing() { [[ ! -e $RUN/watching && ! -e $RUN/watches ]] && ! looks; }
  hears prompt "Tell me when the download is done."; within 6 '(( $(tasks) == 1 )) && free'; order 11 tell 0 "Waiting for the download" "The download is done."
  check "after the task, something else goes on looking, and the bubble says what for" 4 'waits "Waiting for the download" && shows "Waiting for the download. \"Stop\" ends it." && free'
  happened 11 hit "The download is done: x.pdf."; check "when it has happened, it rings and says so, and then it is over" 4 'voiced bell && voiced "say The download is done: x.pdf." && shows "🔔 The download is done: x.pdf." && grep -q "^live 🔔 The download is done" "$D/bubble" && nothing'
  sleep 0.5; check "it stays in the bubble until you are back" 1 '! grep -q "^end 🔔" "$D/bubble"'; happened 0 seen ""; check "and then it goes" 3 'grep -q "^end 🔔 The download is done" "$D/bubble"'
  hears prompt "When Claude is finished, read me the answer."; within 6 '(( $(tasks) == 2 )) && free'; order 12 go_on 0 "Waiting for Claude to finish" "Claude is finished."; within 4 'waits "Waiting for Claude to finish"'; n=$(grep -cx "say All done." "$TEST_VOICED"); happened 12 hit "Claude is finished."
  check "the AI goes on with your own words, and hears that it has happened" 6 '[[ $(last_task) == "(You were watching for something for me, and it has happened just now: Claude is finished. Do now what was to come after that in my words below, and only that. If it turns out to be something else, watch for it again. Otherwise don'"'"'t.) When Claude is finished, read me the answer." ]] && nothing'
  check "those words decide what it may do, and it answers aloud as before" 4 '[[ "$(<"$RUN/asked")" == "When Claude is finished, read me the answer." ]] && (( $(grep -cx "say All done." "$TEST_VOICED") > n )) && free'
  order 13 tell 0 "Waiting for Claude to finish" x; within 4 'waits "Waiting for Claude to finish"'; types "wait for it"; within 6 '! free && [[ $(last_task) == *"wait for it" ]]'; says "stop"; within 6 free; sleep 0.6; check "\"stop\" during a task is about the task" 1 'waits "Waiting for Claude to finish"'
  halts 'you said "stop" to its voice'; sleep 0.6; check "\"stop\" while it speaks is about its voice" 1 'waits "Waiting for Claude to finish"'
  says "Stop."; check "\"stop\" while nothing runs ends it, and the bubble says so" 4 'nothing && grep -q "^end ■ Stopped: waiting for Claude to finish." "$D/bubble"'
  order 14 tell 0 "Waiting for news in Mail" x; within 4 'waits "Waiting for news in Mail"'; halts "Esc held down"; check "Esc ends it" 4 nothing
  order 15 tell 0 "At 5:30 PM" x; order 16 tell 0 "Waiting for “Done”" x; check "two at once" 4 'waits "At 5:30 PM, and 1 more"'; says "/watch stop"; check "a click on Stop in the bubble ends both" 4 'nothing && ! shows "🎤 /watch"'
  types "wait for it"; within 6 '! free'; order 17 tell 0 "Waiting for the download" x; sleep 0.4; check "an order only counts once the task is over" 1 nothing; says "stop"; within 6 free; sleep 0.8; check "a task that you stop leaves nothing behind that looks" 1 nothing
  order 18 click 1 "Clicking “Skip” each time" x; within 4 'waits "Clicking “Skip” each time"'; happened 18 did "“Skip”"; happened 18 did "“Skip”"; check "each click is counted, without a bell" 4 'waits "Clicking “Skip” each time · 2" && (( $(grep -cx bell "$TEST_VOICED") == 1 ))'
  first=$RUN; types "/restart"; within 12 'RUN=($D/state/run.*(N)) && [[ $#RUN == 1 && $RUN[1] != $first ]]'; RUN=$RUN[1]; check "a restart takes it along" 8 'waits "Clicking “Skip” each time"'
  hears prompt "What are you waiting for?"; check "it says what it is waiting for, without the AI" 4 'grep -q "^end Clicking “Skip” each time." "$D/bubble"'; hears prompt "Stop waiting."; check "\"stop waiting\" ends it at any time" 4 nothing
  order 19 tell 0 "Waiting for the download" x; within 4 'waits "Waiting for the download"'; types "/quit"; check "with the window, it ends as well" 6 'gone $WINDOW && ! looks && ! left_over'
)
plan_part() (   # an app that a plan begins with opens while the AI is still writing the rest (dry run: it is only written down)
  export OFFHAND_TEST_APPS=1; open_window plan; early() { local n=$(grep -c "DRY open $1 behind the other windows, while the AI is still writing its plan" "$RUN/actions.log" 2>/dev/null); print ${n:-0}; }
  types "make a plan"; check "it opens before the plan is written" 6 '(( $(early Notes) == 1 )) && [[ ! -s $D/written ]]'; within 6 '[[ -s $D/written ]] && free'; check "once, and no app that comes later in the plan" 1 '(( $(early Notes) == 1 && $(early Mail) == 0 ))'
  types "make a plan with keys"; within 8 '(( $(wc -l < "$D/written") == 2 )) && free'; check "not if the plan begins with something else" 1 '(( $(early Notes) == 1 && $(early Mail) == 0 ))'
  types "make a plan after a click"; within 8 '(( $(wc -l < "$D/written") == 3 )) && free'; check "nor while a step before it is still being done: the app could come in its way" 1 '(( $(early Notes) == 1 ))'
  print "no app Notes" > "$D/state/apps"; types "make a plan"; within 8 '(( $(wc -l < "$D/written") == 4 )) && free'; check "never a locked app" 1 '(( $(early Notes) == 1 ))'; : > "$D/state/apps"
  types "make a plan"; within 6 '(( $(early Notes) == 2 ))'; check "and otherwise again" 1 '(( $(early Notes) == 2 ))'; within 6 free
  check "how long the AI needed is written down" 2 'awk "\$2 >= 300 && \$2 < 3000 && \$3 > 1400 && \$3 < 5000 && \$4 == 87 { n++ } END { exit n != NR || NR < 4 }" "$D/state/times-ai"'; print "1 100 100 10 10 10" > /dev/null; print "$(date +%s) click 100 100 300 100" > "$D/state/times"; types "/speed"; check "and /speed shows it" 3 'grep -qE "Claude: [0-9.]+ until its first word, [0-9.]+ to write an answer of 87 tokens .the middle of [0-9]+ answers" "$D/out"'
  types "/quit"; within 6 'gone $WINDOW'; check "it leaves nothing behind" 2 '! left_over'
)
streaming_part() (   # what you say while a task runs goes to it between two steps (26 December 2026)
  export OFFHAND_EARS=$T/ears; ears_here
  open_window streaming --hands-free; within 5 'heard "hands-free: listening"'; brains() { local n=$(wc -l < "$D/brains"); print $(( n )); }
  hears prompt "Ask ChatGPT and wait for its answer."; within 6 'grep -q "live Working" "$D/bubble" && [[ -e $RUN/takes-words ]]'
  hears prompt "And tell me the time."; check "it gets there within a second" 1 '[[ $(last_task) == "$DURING And tell me the time." ]]'
  check "the task goes on, in the same program" 1 '! free && (( $(brains) == 1 )) && [[ ! -e $RUN/STOP ]]'
  check "it counts as your own words, so nothing has to be asked again" 1 '[[ "$(<"$RUN/asked")" == "Ask ChatGPT and wait for its answer."*"And tell me the time." ]]'
  hears prompt "One."; within 2 '[[ $(last_task) == *One. ]]'; hears prompt "Two."; hears prompt "Three."; check "several, one after another: none is lost, and in that order" 3 '[[ "$(tail -n 2 "$D/meanwhile" | tr "\n" " ")" == *"Two."*"Three."* ]]'
  hears prompt "No, never mind that, pause ChatGPT."; check "so you can change your mind in the middle of it" 3 'free && shows "All right." && (( $(brains) == 1 ))'
  check "Offhand remembers what you said, and when" 2 'grep -q "While you were working, I also said: .*And tell me the time.*never mind that, pause ChatGPT" "$D/state/memory"'
  hears prompt "What now?"; check "the next task is a new one" 6 '[[ $(last_task) == "What now?" ]] && free && (( $(brains) == 2 )) && [[ ! -e $RUN/takes-words && ! -e $RUN/words ]]'
  hears prompt "wait once more"; within 6 '[[ $(last_task) == "wait once more" ]] && [[ -e $RUN/takes-words ]]'; within 3 '(( $(grep -c "live Working" "$D/bubble") >= 2 ))'; hears prompt "Effort high."; check "a setting is still for Offhand itself, and the task goes on with it" 8 'shows "Effort" && (( $(brains) == 4 )) && ! grep -q "$DURING Effort" "$D/tasks"'
  hears prompt "And this."; within 3 '[[ $(last_task) == *"And this." ]]'; hears stop "Stop."; check "\"stop\" stops all of it" 5 'free && sleep 0.5 && free && [[ $(last_task) == *"And this." ]]'
  sleep 0.6; bad=0; for i in {1..6}; do
    n=$(grep -c "at the end $i" "$D/tasks"); hears prompt "Something short $i."; within 6 '[[ $(last_task) == *"Something short $i." ]]'; sleep 0.$(( i + 2 )); hears prompt "And at the end $i."; within 8 'grep -q "at the end $i" "$D/tasks" && free' || bad=1; (( $(grep -c "at the end $i" "$D/tasks") == 1 )) || bad=2
  done; check "said just when the answer comes: six times, never lost and never twice" 1 '(( bad == 0 ))'
  types "/gpt"; within 4 'shows "Brain: ChatGPT"'; within 3 free; hears prompt "wait for ChatGPT"; within 6 '[[ $(last_task) == *"wait for ChatGPT" ]] && ! free'; hears prompt "Then this."; sleep 1.2; check "with ChatGPT, it waits for the end as before" 1 '[[ $(last_task) == *"wait for ChatGPT" && ! -e $RUN/takes-words ]] && ! free'
  hears stop "Stop."; within 5 free; types "/quit"; check "nothing is left running" 6 'gone $WINDOW && ! left_over'
)

listening_part() (   # hands-free mode with the real lib/ears, which hears computer-made speech instead of the microphone
  cat > "$T/real ears" <<'EOE'
#!/bin/zsh
OFFHAND_EARS_SPEED=2 OFFHAND_EARS_SOUND=$D/sound OFFHAND_STATE=$T/compiled exec "$F/lib/ears" "$@" --file "$D/one.aiff" --file "$D/noise.wav" --file "$D/two.aiff"
EOE
  chmod +x "$T/real ears"; export F OFFHAND_EARS="$T/real ears"
  prepare listening
  say -o "$D/one.aiff" "Open the calculator [[slnc 1200]] and add twelve and thirty. [[slnc 5000]] Please wait for me. [[slnc 5000]] Then read the news. [[slnc 4000]] Stop. [[slnc 4000]]"
  say -o "$D/two.aiff" "[[slnc 3000]] What is the weather today? [[slnc 5000]]"
  # four seconds of noise that comes and goes, like a chair or a door
  perl -e 'srand 1; $s = pack "(s<)*", map { int((rand(6000) - 3000) * (int($_ / 4000) % 3 == 0)) } 1 .. 64000;
    print "RIFF", pack("V", 36 + length $s), "WAVEfmt ", pack("VvvVVvv", 16, 1, 1, 16000, 32000, 2, 16), "data", pack("V", length $s), $s' > "$D/noise.wav"
  "$T/real ears" --check > /dev/null            # compiles it
  open_window listening --hands-free
  check "a prompt with a short thinking pause arrives in one piece" 12 '[[ $(last_task) == (#i)"open the calculator"*"and add 12 and 30." ]] && (( $(tasks) == 2 ))'
  check "the AI had only thought about its beginning, and that one was ended" 3 '[[ $(head -n 1 "$D/tasks") == (#i)"open the calculator." ]] && ! kill -0 $(head -n 1 "$D/brains") 2>/dev/null && (( $(grep -cF "🎤" "$D/out") == 1 ))'
  check "the next one belongs to the same conversation" 10 '[[ $(last_task) == (#i)*"wait for me." ]] && (( $(tasks) == 3 )) && grep -q -- --resume "$D/args"'
  check "what is said during the task reaches the AI, and doesn't interrupt it" 10 '[[ $(last_task) == (#i)"$DURING then read the news." ]] && (( $(tasks) == 4 && $(wc -l < "$D/brains") == 3 )) && ! free'
  check "\"stop\" stops it" 8 'shows "Stopping: you said" && free'
  check "noise and silence send nothing" 15 '(( $(tasks) == 5 ))'
  check "after that, it goes on listening" 3 '[[ $(last_task) == "$STOPPED"*"hat is the weather today?" ]]'
  within 6 free; box press; check "Cmd+Comma switches it off, and its process is gone" 5 'heard "the microphone is off" && ! pgrep -f "compiled/ears.*$D/" > /dev/null'
  exec 3>&-; within 6 'gone $WINDOW'
)

early_part() (   # the AI's program starts when you begin to speak, and waits for your words
  started() { within 10 'shows /quit && RUN=($D/state/run.*) && [[ -n $RUN ]]' || print "FAIL  the window didn't start"; RUN=$RUN[1]; }   # there is no listener here
  open_window early --no-bubble --no-voice
  speak() { print -r -- '🎤 “so then I' > "$RUN/sign"; }; quiet() { [[ -e $RUN/sign ]] && mv "$RUN/sign" "$RUN/was-sign"; }
  waiting() { pgrep -f "$T/brain .*$RUN/warm.*stream-json" > /dev/null; }; early() { local n=0; [[ -e $D/early ]] && n=$(wc -l < "$D/early"); print $(( n )); }
  sleep 0.6; check "while nobody speaks, no AI is started" 1 '! waiting'
  speak; check "as soon as you speak, it starts and waits, without a task" 3 'waiting && (( $(tasks) == 0 )) && free'
  odd='He said "hi" & paid $5 for `café` \n 👋'
  quiet; says "$odd"; check "it gets your words, exactly" 4 '[[ $(last_task) == "$odd" ]] && (( $(early) == 1 && $(tasks) == 1 ))'
  check "it answers as usual" 6 'free && shows "All done." && ! waiting'
  speak; within 3 waiting; quiet; says "go on then"; check "the next one goes on with the same conversation" 6 '(( $(early) == 2 )) && [[ $(last_task) == "go on then" ]] && grep -qx -- --resume "$D/args" && free'
  speak; within 3 waiting; quiet; types "/effort high"; types "with more care"; check "if something else is needed by then, it starts anew" 6 '(( $(early) == 2 && $(tasks) == 3 )) && grep -qx high "$D/args" && ! waiting && free'
  speak; within 3 waiting; quiet; says "stop"; check "\"stop\" starts nothing" 3 'shows "Nothing is running." && (( $(tasks) == 3 ))'
  says "wait for it"; check "and what you say after that still arrives" 6 '[[ $(last_task) == *"wait for it" ]] && ! free'
  types ""; says "stop"; within 6 free; speak; within 3 waiting; types "/quit"; check "closing Offhand ends one that is still waiting" 5 'gone $WINDOW && ! waiting && ! left_over'
)

parts=(early thinking spoken talking stopping just_before button_stop asking listens restart limits afresh questions quick hands_free commands aloud later plan streaming listening ends typed piped one_task two_windows leaving) expected=227
(( $# )) && parts=("$@") expected=0
for part in $parts; do
  slot; [[ $part == leaving ]] && wait   # that part starts up to 3 windows by itself
  { ${part}_part > "$T/$part.result" 2>&1; (( $? > 128 )) && print "FAIL  this part ended early" >> "$T/$part.result"; } &
done
wait
for part in $parts; do print -r -- "[$part]"; cat "$T/$part.result"; done
if grep -q '^FAIL' "$T"/*.result; then
  print "FAIL"
  for log in "$T"/*/{out,tasks,bubble,state/listen.log} "$T"/two/*.log; do [[ -s $log ]] && { print -r -- "--- ${log#$T/}"; tail -n 15 "$log"; }; done
  exit 1
fi
passed=$(cat "$T"/*.result | grep -c '^ok')
(( passed > 0 && (expected == 0 || passed == expected) )) && print "PASS" || { print "FAIL: $passed checks ran, not $expected"; exit 1; }
