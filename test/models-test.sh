#!/bin/zsh
# Tests which model and effort a task gets, and when a bigger model takes over, with a stand-in for the AI. Nothing here uses Claude, ChatGPT, the internet, the
# microphone, the mouse or the real screen: see limits-test.sh, whose safe copy of Offhand this uses.
#   models-test.sh [PART...]
emulate -R zsh
setopt null_glob no_bg_nice extended_glob
zmodload zsh/datetime || exit 1
F=${0:A:h:h}
T=$(mktemp -d "${TMPDIR:-/tmp}/offhand models test.XXXXXX") || exit 1
T=${T:A}
trap 'rm -rf "$T"' EXIT
source "$F/test/refuse.zsh" && (( $+functions[refuse] )) || exit 2
head=$(sed -n '/^A="\$T\/a copy"$/,/^\[\[ "\$(functions prepare)" ==/p' "$F/test/limits-test.sh"); [[ $head == *'no-voice'* ]] || refuse "limits-test.sh has changed"
eval "$head"
unset OFFHAND_EFFORT OFFHAND_TERRA OFFHAND_MODEL
arg() { grep -xA1 -- "$1" "$D/args" 2>/dev/null | tail -n 1; }   # what the AI's program was started with
runs_on() { [[ $(arg $([[ -n $GPT ]] && print -- -m || print -- --model)) == $1 && $(arg --effort) == $2 ]]; }
SONNET=claude-sonnet-5-6 OPUS=claude-opus-5-6 HAIKU=claude-haiku-5-5 TERRA=gpt-6.1-terra SOL=gpt-6.1-sol ASTRA=gpt-6.3-astra
task() { local end=${1##* }; : > "$D/args"; types "$1"; within 8 '[[ -s $D/args && $(last_task) == *"$end" ]] && free'; }   # and wait until it is done

words_part() (   # what counts as a setting, without starting anything
  brain=gpt; say() { :; }; source "$F/lib/choice.zsh"
  hears() { local got=no; setting_words "$1" && got="$SAYS_MODEL/$SAYS_EFFORT/$SAYS_ONCE/$SAYS_ASK"; [[ $got == $2 ]] && print "ok    \"$1\" -> $2" || print "FAIL  \"$1\" -> $got, not $2"; }
  hears "Effort high." /high/0/0;               hears "set the effort to extra high" /xhigh/0/0
  hears "Offhand, effort automatic, please" /auto/0/0; hears "high effort" /high/0/0
  hears "use high effort for this" /high/1/0;   hears "Use Sol." sol//0/0
  hears "switch to soul" sol//0/0;              hears "use Astra" astra//1/0
  hears "automatic model" auto//0/0;            hears "Which model are you using?" //0/1
  hears "what effort" //0/1;                    hears "maximum effort" /max/0/0
  hears "open the high effort workout" no;      hears "use sol to open notes" no
  hears "text Saul" no;                         hears "effort" no
  hears "write about effort high and low" no;   hears "stop" no
  once() { local got=no; ONCE_MODEL="" ONCE_EFFORT=""; once_words "$1" && got="$ONCE_MODEL/$ONCE_EFFORT"; [[ $got == $2 ]] && print "ok    in a task: \"$1\" -> $2" || print "FAIL  in a task: \"$1\" -> $got, not $2"; }
  once "Use Astra for this: build a game" astra/;       once "use sol with high effort to sort my notes" sol/high
  once "use high effort for this: sort my notes" /high; once "sort my notes, use max effort" /max
  once "sort my notes with extra high effort for this" /xhigh
  once "open notes, use terra" terra/;                  once "search for astra" no
  once "write a high effort essay" no;                  once "find a video on sol" no
  once "open the page on low effort recipes" no
)
claude_part() (   # Claude: always Sonnet 5.6 at low effort, unless you say otherwise
  open_window claude
  says "Which model are you using?"; check "asked before the first task, it says Sonnet 5.6 at low effort, and that Opus takes over if it gets stuck" 3 'bubble | grep -q "🧠 Sonnet 5.6 · low" && shows "Model: Sonnet 5.6 (automatic) · effort: low (automatic)" && shows "If it gets stuck, Opus 5.6 takes over that task."'
  task "first"; check "Claude runs on Sonnet 5.6 at low effort" 1 'runs_on $SONNET low && shows "Sonnet 5.6 · low (automatic)"'
  check "the bubble says so, too" 1 'bubble | grep -q "On it… Sonnet 5.6 · low"'
  types "/effort high"; task "second"; check "/effort high counts from the next task on, in the same conversation" 1 'runs_on $SONNET high && grep -qx -- --resume "$D/args"'
  task "third"; check "and stays" 1 'runs_on $SONNET high'
  task "use low effort for this: fourth"; check "for one task, your words with it win" 1 'runs_on $SONNET low'
  task "fifth"; check "after that, your setting is back" 1 'runs_on $SONNET high'
  : > "$D/args"; n=$(tasks); says "Effort automatic."; check "by voice: automatic again, and no task starts for that" 3 'shows "effort: low (automatic)" && (( $(tasks) == n )) && [[ ! -s $D/args ]]'
  task "sixth"; check "so it is low again" 1 'runs_on $SONNET low'
  types "/model sol"; check "a ChatGPT model isn't taken for Claude" 3 'shows "Sol runs on ChatGPT. Type /gpt first."'
  types "/effort banana"; check "nor a level that doesn't exist" 3 'shows "Like this: /effort high."'
  types "wait for it"; within 6 '[[ $(last_task) == "wait for it" ]] && ! free'; : > "$D/args"; says "Effort high."
  check "said in the middle of a task, it goes on with the new effort and the same conversation" 6 'runs_on $SONNET high && grep -qx -- --resume "$D/args" && [[ $(last_task) == *"I only said something to Offhand itself. Go on with the task."* ]]'
  within 6 free; types "ask me"; within 6 '[[ $(last_task) == "ask me" ]] && ! free'; says "Effort low."
  check "while a question is open, that is no answer to it" 6 '[[ $(last_task) == *"I haven'\''t answered your question yet"* ]] && [[ ! -e $RUN/said-yes ]] && runs_on $SONNET low'
  within 6 free; types "/effort automatic"; types "use max effort for this: wait here"; within 6 '[[ $(last_task) == *"wait here" ]] && ! free'; : > "$D/args"; says "And scroll down."
  check "what you add to a task keeps the effort of that task" 6 'runs_on $SONNET max'
  within 6 free; types "/effort automatic"; types "use max effort for this: wait there"; within 6 '[[ $(last_task) == *"wait there" ]] && ! free'; : > "$D/args"; says "Effort low."
  check "\"effort low\" in the middle of a task wins over what you said with it" 6 'runs_on $SONNET low'
  within 6 free; types "/effort automatic"; task "seventh"; check "but the next task doesn't" 1 'runs_on $SONNET low'
  types "/model opus"; task "eighth"; check "/model opus counts from the next task on, at medium effort, in the same conversation" 1 'runs_on $OPUS medium && shows "Opus 5.6 · medium (model: you chose this, effort: automatic)" && grep -qx -- --resume "$D/args"'
  types "/model haiku"; task "ninth"; check "/model haiku, at low effort" 1 'runs_on $HAIKU low && shows "Haiku 5.5 · low"'
  types "/model automatic"; task "tenth"; check "automatic is Sonnet again" 1 'runs_on $SONNET low'
  task "use Opus for this: eleventh"; check "for one task, by its name" 1 'runs_on $OPUS medium'
  task "twelfth"; check "and only for that one" 1 'runs_on $SONNET low'
  says "Use Opus."; within 3 '(( $(grep -c "Model: Opus 5.6 (you chose this)" "$D/out") == 2 ))'; task "thirteenth"; check "by voice, too" 1 'runs_on $OPUS medium'
)
gpt_part() (   # ChatGPT: Sol unless you say otherwise
  export OFFHAND_TERRA=0; GPT=1; open_window gpt --gpt   # the rules for Terra have a part of their own
  task "first"; check "ChatGPT runs on Sol at medium effort, not on Astra" 1 'runs_on $SOL medium && shows "Sol · medium (automatic)"'
  types "/model terra"; task "second"; check "/model terra" 1 'runs_on $TERRA medium && shows "Terra · medium (model: you chose this, effort: automatic)"'
  types "/model automatic"; task "third"; check "/model automatic" 1 'runs_on $SOL medium'
  types "/model astra"; task "fourth"; check "Astra, by name, at low effort" 1 'runs_on $ASTRA low'
  task "fifth"; check "and only for one task" 1 'runs_on $SOL medium'
  says "Use Astra."; within 3 '(( $(grep -c "Astra for the next task only" "$D/out") == 2 ))'; task "sixth"; check "by voice, too" 1 'runs_on $ASTRA low'
  types "/model astra"; task "use high effort for this: sixth and a half"; check "an effort that you say with a task doesn't drop the model you chose for it" 1 'runs_on $ASTRA high'
  types "/claude"; within 5 'shows "Brain: Claude"'; GPT=""; task "seventh"; check "/claude goes back to Sonnet" 1 'runs_on $SONNET low'
  types "/gpt"; within 5 'shows "Brain: ChatGPT"'; GPT=1; task "eighth"; check "/gpt takes Sol, not the program's own choice" 1 'runs_on $SOL medium'
)
launch_part() (   # at the start
  one() { : > "$D/args"; "${command[@]}" "$@" > "$D/out" 2>&1 < /dev/null; }
  prepare launch; GPT=1; one --gpt -m sol --effort high "one"; check "offhand --gpt -m sol --effort high" 1 'runs_on $SOL high'
  one --gpt -m astra "two"; check "-m astra" 1 'runs_on $ASTRA low'
  GPT=""; one -m opus "three"; check "-m opus, at medium effort" 1 'runs_on $OPUS medium && shows "Opus 5.6 · medium (model: you chose this, effort: automatic)"'
  one -m sonnet "three and a half"; check "-m sonnet is the same model as the usual one, but then it stays" 1 'runs_on $SONNET low && shows "Sonnet 5.6 · low (model: you chose this, effort: automatic)"'
  OFFHAND_EFFORT=max one "four"; check "OFFHAND_EFFORT" 1 'runs_on $SONNET max'
  CLAUDE_CODE_EFFORT_LEVEL=max one "five"; check "a setting of Claude Code can't change it behind your back" 1 'runs_on $SONNET low && ! grep -q CLAUDE_CODE_EFFORT_LEVEL "$D/env"'
  one -m sol "six"; code=$?; check "-m sol without --gpt is refused" 1 '(( code == 2 )) && shows "Add --gpt" && [[ ! -s $D/args ]]'
  one --effort banana "seven"; code=$?; check "so is an unknown effort" 1 '(( code == 2 )) && [[ ! -s $D/args ]]'
)

rules_part() (   # which model the rules pick
  brain=gpt; say() { :; }; SESSION_ID="" TALK="" NOTE=""; OFFHAND_TERRA=1; source "$F/lib/choice.zsh"; source "$F/lib/memory.zsh"; source "$F/lib/apps.zsh"
  picks() { choose "$1"; local got=$(model_name $NOW_MODEL); [[ $got == $2 ]] && print -r -- "ok    $2: $1" || print -r -- "FAIL  $1 -> $got, not $2"; }
  for s in "open YouTube" "Open YouTube and play some jazz." "search YouTube for jazz and play it" "show me the weather" "play lofi music" "pause the video" "search for pasta recipes" \
    "open Spotify" "find a video about volcanoes" "go to wikipedia" "what's the weather today" "mute the sound" "look up the capital of Peru" "Please open the calculator" "check the weather"; do picks "$s" Terra; done
  for s in "open ChatGPT and build me a mini game" "text Mom I'm late" "delete that file" "buy it" "sort this out" "open Mail and reply to Ann" "send the report" "open Amazon and order batteries" \
    "make a playlist" "open settings" "open Terminal" "log in to my bank" "open the notes and write a poem" "find the best laptop" "compare these prices" "download the file" "open Chrome then clear history" \
    "open the form and fill it in" "rename the folder" "cancel my subscription" "do my homework" "scroll" "hello" "open YouTube, find a long video about the history of Rome and start it at minute five" \
    "show me the page. Accept the cookies" "find a gift for \$20" "accept the invitation" "book a table" "post this" "quit Safari" "move the window" "open my email and unsubscribe" "install Zoom" "öffne YouTube"; do picks "$s" Sol; done
  SESSION_ID=x SESSION_BRAIN=gpt TALK="User: a"; SESSION_MODEL=$TERRA
  picks "play it again" Terra; picks "now send it to Ann" Sol; picks "make it bigger" Sol; picks "open the second one" Terra
  SESSION_MODEL=$SOL; picks "play it again" Sol; picks "open the cheaper one" Sol; picks "open YouTube" Terra
  [[ $HOW == new ]] && print "ok    down to Terra is a new conversation" || print "FAIL  down to Terra is a new conversation"
  NOTE="(I had stopped you.)"; picks "open YouTube" Sol; NOTE=""; TALK=${(l:30001::x:)}; picks "open YouTube" Sol; TALK=""
  SESSION_MODEL=$ASTRA; picks "make it bigger" Sol; SESSION_MODEL=$SOL
  SESSION_MODEL=$TERRA RAISED=1; choose "open YouTube" same; [[ $NOW_MODEL == $SOL ]] && print "ok    Sol keeps a task that it has taken over" || print "FAIL  Sol keeps a task that it has taken over"; RAISED=0 SESSION_MODEL=$SOL
  choose "open YouTube" same; [[ $NOW_MODEL == $SOL ]] && print "ok    in the middle of a task, never down" || print "FAIL  in the middle of a task, never down"
  SET_MODEL=$SOL; picks "open YouTube" Sol; SET_MODEL=$TERRA; picks "send it" Terra; SET_MODEL=""
  TERRA_ON=0; SESSION_ID=""; picks "open YouTube" Sol; brain=claude; picks "open YouTube" "Sonnet 5.6"; picks "buy it" "Sonnet 5.6"
  # when Opus has taken over from Sonnet
  keeps() { [[ "$NOW_MODEL · $NOW_EFFORT" == "$2" ]] && print -r -- "ok    $1" || print -r -- "FAIL  $1: $NOW_MODEL · $NOW_EFFORT, not $2"; }
  SESSION_ID=x SESSION_BRAIN=claude SESSION_MODEL=$OPUS NOW_MODEL=$OPUS NOW_EFFORT=medium MODEL_BY=rules EFFORT_BY=rules RAISED=1; choose "and scroll down" same; keeps "Opus keeps a task that it has taken over" "$OPUS · medium"
  SESSION_MODEL=$SONNET; choose "and scroll down" same; keeps "also if you say something before it has begun" "$OPUS · medium"
  RAISED=0; choose "the next task"; keeps "the next task is for Sonnet" "$SONNET · low"
  NOW_MODEL=$OPUS NOW_EFFORT=medium MODEL_BY=you RAISED=1; choose "go on" same; keeps "Opus that you had chosen goes when you hand the choice back" "$SONNET · low"
  NOW_MODEL=$OPUS NOW_EFFORT=medium MODEL_BY=rules RAISED=1 SET_MODEL=$SONNET; choose "go on" same; keeps "what you have set wins over Opus" "$SONNET · low"; SET_MODEL="" RAISED=0
  # the ladder for the AI
  brain=gpt; step() { local got; NOW_MODEL=$1 NOW_EFFORT=$2 MODEL_BY=$3 EFFORT_BY=$4; got=$(ladder $5) || got=no; [[ $got == $6 ]] && print -r -- "ok    ladder $5 from ${(j: :)@[1,4]}: $6" || print -r -- "FAIL  ladder $5 from ${(j: :)@[1,4]}: $got, not $6"; }
  step $TERRA medium rules rules up "$SOL medium"; step $SOL medium rules rules up "$SOL high"; step $SOL high rules AI up no
  step $SOL medium rules you up no;                step $TERRA low rules you up "$SOL low";     step $TERRA medium you rules up "$TERRA high"
  step $ASTRA low you rules up no;                 step $OPUS medium rules rules up "$OPUS high"; step $OPUS high rules AI up no
  step $OPUS xhigh rules rules up no;              step $OPUS medium rules rules down "$OPUS low"; step $OPUS low rules AI down no
  step $OPUS max rules you down no
  brain=claude
  step $SONNET low rules rules up "$OPUS medium";  step $SONNET high rules you up "$OPUS high";   step $SONNET low you rules up "$SONNET medium"
  step $SONNET low you you up no;                  step $SONNET low rules rules down no;         step $OPUS medium rules rules down "$OPUS low"
  step $HAIKU low you rules up "$HAIKU medium"
)

# The handover with the real tool server in dry-run mode: test/fake-brain.py is a stand-in for the AI that uses it.
tools_window() { prepare "$@"; osascript -l JavaScript "$F/test/make-fake-screen.js" "$D/screen.png" > /dev/null; command[4]=$D/screen.png; export OFFHAND_CLAUDE="$F/test/fake-brain.py" OFFHAND_CODEX="$F/test/fake-brain.py"; mkfifo "$D/in"; $command < "$D/in" > "$D/out" 2>&1 & WINDOW=$!; exec 3> "$D/in"; started; }
runs() { grep -c "^run" "$D/calls"; }
run_nr() { grep "^run" "$D/calls" | sed -n "$1p"; }
does() { : > "$D/calls"; : > "$D/tasks"; n=$(grep -c "Done in" "$D/out"); types "$1"; within ${2:-20} '(( $(grep -c "Done in" "$D/out") > n )) && free'; }
handover_part() (
  export OFFHAND_TERRA=1; GPT=1; tools_window handover --gpt
  does "open risky page"; check "before a risky step, Terra hands over to Sol, in the same conversation" 1 '[[ "$(run_nr 1)" == "run $TERRA medium new"* && "$(run_nr 2)" == "run $SOL medium resume"* ]] && (( $(runs) == 2 ))'
  check "nothing risky was done, and Terra got nothing more done after that" 1 'grep -q "^$TERRA click Send -> .*Offhand now changes" "$D/calls" && grep -q "^$TERRA click After -> Nothing was done" "$D/calls" && ! grep -q "DRY .*After" "$RUN/actions.log"'
  check "Sol gets the log, and hears that a Yes doesn't count and nothing is to be repeated" 1 'grep -q "Don'\''t repeat what is already done" "$D/tasks" && grep -q "DRY click.*Menu" "$D/tasks" && grep -q "ask again" "$D/tasks"'
  check "you see it" 1 'shows "🔁 Switching to Sol · medium: this step needs more care" && bubble | grep -q "Switching to Sol"'
  types "/new"; does "open stuck page"; check "two failed steps: Sol takes over" 1 '[[ "$(run_nr 2)" == "run $SOL medium resume"* ]] && shows "two steps didn'\''t work" || shows "two steps didn’t work"'
  types "/new"; does "open endless page"; check "twelve steps: Sol takes over" 1 '[[ "$(run_nr 2)" == "run $SOL medium resume"* ]] && (( $(grep -c "^$TERRA scroll -> Done" "$D/calls") == 12 ))'
  types "/new"; : > "$D/quiet-end"; does "open risky page"; rm -f "$D/quiet-end"; check "even if Terra ends by itself at that moment" 1 '(( $(runs) == 2 )) && [[ "$(run_nr 2)" == "run $SOL medium resume"* ]]'
  types "/new"; : > "$D/no-takeover"; does "open risky page"; rm -f "$D/no-takeover"
  check "if Sol can't take over the conversation, Terra takes notes, and Sol starts a new one with them" 1 '[[ "$(run_nr 2)" == "run $SOL medium resume"* && "$(run_nr 3)" == "run $TERRA "*" resume notes" && "$(run_nr 4)" == "run $SOL medium new"* ]]'
  check "with your words, the notes and the log" 1 'grep -q "in the user'\''s words: open risky page" "$D/tasks" && grep -q "Clicked Menu, then came to Send" "$D/tasks" && grep -q "Another AI model began it" "$D/tasks" && (( $(runs) == 4 ))'
  types "/new"; : > "$D/no-takeover"; : > "$D/no-notes"; does "open risky page"; rm -f "$D/no-takeover" "$D/no-notes"
  check "and without notes, it goes by the log" 1 '[[ "$(run_nr 4)" == "run $SOL medium new"* ]] && grep -q "(none: go by the log" "$D/tasks" && grep -q "DRY click.*Menu" "$D/tasks"'
  types "/new"; types "/model terra"; does "open risky page"; check "if you chose Terra yourself, there is no handover" 1 '(( $(runs) == 1 )) && [[ "$(run_nr 1)" == "run $TERRA medium new"* ]] && ! grep -q "Offhand now changes" "$D/calls"'
  types "/model automatic"; types "/new"; : > "$D/calls"; types "open lazy page"; within 10 'grep -q "^$TERRA scroll" "$D/calls"'; says "Stop."; within 6 free
  check "a stop is still a stop" 1 '(( $(runs) == 1 )) && shows "Stopped."'
  types "/new"; : > "$D/calls"; : > "$D/slow-takeover"; types "open risky page"; within 15 '(( $(runs) == 2 ))'; halts "Esc held down"; within 6 free; rm -f "$D/slow-takeover"
  check "also while Sol takes over" 1 '(( $(runs) == 2 )) && ! grep -q "^$SOL" "$D/calls"'
)
effort_part() (   # the AI asks for more or less, with a model that you have chosen
  tools_window effort; types "/model opus"
  does "greedy job"; check "more effort: once, in the same conversation, and never above high" 1 '[[ "$(run_nr 1)" == "run $OPUS medium new"* && "$(run_nr 2)" == "run $OPUS high resume"* ]] && (( $(runs) == 2 )) && shows "Switching to Opus 5.6 · high: this is hard"'
  check "then the AI doesn't even have the tool for more any longer" 1 'grep "^tools" "$D/calls" | sed -n 1p | grep -q "more,less" && [[ $(grep "^tools" "$D/calls" | sed -n 2p) == "tools less" ]]'
  does "plain job"; check "the next task is at medium again" 1 '[[ "$(run_nr 1)" == "run $OPUS medium resume"* ]]'
  does "lowering job"; check "less effort works, too" 1 '[[ "$(run_nr 2)" == "run $OPUS low resume"* ]] && (( $(runs) == 2 ))'
  types "/effort medium"; does "greedy job"; check "if you have set the effort, the AI can't change it" 1 '(( $(runs) == 1 )) && [[ $(grep "^tools" "$D/calls") == "tools none" ]]'
  types "/effort automatic"; types "/long 100"; within 4 'shows "Type yes to allow it"'; types "yes"; within 4 'shows "Now type or say the long job"'
  does "greedy endless job" 40; check "in a long job, more effort ends after 20 steps" 1 '[[ "$(run_nr 2)" == "run $OPUS high resume"* && "$(run_nr 3)" == "run $OPUS medium resume"* ]] && (( $(runs) == 3 ))'
  : > "$D/calls"; types "asking job"; within 10 'grep -q "^run" "$D/calls"'; within 10 free; check "a made-up request in the file can't get Astra or max" 1 '! grep -qE "astra|max" "$D/calls"'
)

signs_part() (   # when does a task count as stuck? x: a step didn't work, .: it did, n: you said No, l: locked by you, u: you were busy
  # and a plan: p: a step in it didn't work, q: it only needs a look, P: locked by you
  signs() {
    local d="$T/signs-$1-$2-${4:-}" c i=0 text got=no; mkdir -p "$d"
    for c in ${(s::)2}; do
      case $c in x) text='There is nothing named X in the front window, so nothing was clicked.' ;; n) text="Nothing was done, because the user didn't agree to it." ;;
        l) text='Nothing was done: the user has locked X, so you must not use it.' ;; u) text='The user was using the mouse or keyboard for so long that this was not done.' ;;
        p) text='Done: open app X. Never do that again. Not done: click Y, type Z. Why it ended there, an error: Y isn'"'"'t there. Go on from this picture.' ;;
        q) text='Nothing was done. Not done: press return. Why it ended there: this step is hard to undo, so look at the picture first. Go on from this picture.' ;;
        P) text='Nothing was done. Not done: click Y. Why it ended there, an error: the user has locked X, so you must not use it. Go on from this picture.' ;;
        *) text='Done: click.' ;; esac
      print -r -- '{"type":"assistant","message":{"content":[{"type":"tool_use","id":"'$((++i))'","name":"mcp__mac__'$([[ $c == [pqP] ]] && print do_plan || print click)'","input":{}}]}}'
      print -r -- '{"type":"user","message":{"content":[{"type":"tool_result","tool_use_id":"'$i'","is_error":'$([[ $c == [.pqP] ]] && print false || print true)',"content":[{"type":"text","text":"'$text'"}]}]}}'
    done | OFFHAND_REQUEST_FILE=$d/request OFFHAND_HANDOVER=$1 OFFHAND_STEPS=${4:-} osascript -l JavaScript "$F/lib/printer.js" "$d/session" "$d/STOP" --plain > "$d/out" 2>&1
    [[ -s $d/request ]] && got=${"$(<"$d/request")"#up$'\t'}
    [[ $got == $3 ]] && print -r -- "ok    ${1:-no} rule, steps $2: $3" || print -r -- "FAIL  ${1:-no} rule, steps $2: $got, not $3"
  }
  local three="three steps didn’t work" two="two steps didn’t work"
  signs stuck xx no;        signs stuck xxx $three;    signs stuck x.x..x $three;  signs stuck x.....xx $three
  signs stuck x......xx no; signs stuck nnnn no;       signs stuck lnux no;        signs stuck ${(l:30::.:)} no
  signs stuck xxx no 8;     signs "" xxxxxx no;        signs 1 xx $two;            signs 1 nn no
  signs stuck ppp $three;   signs stuck p.q.xp $three; signs stuck qqqq no;        signs stuck PPPP no
  # A plan says what it does, and counts as so many steps. If that is more than are left, it isn't begun.
  local d="$T/plan" plan='{"type":"assistant","message":{"content":[{"type":"tool_use","id":"9","name":"mcp__mac__do_plan","input":{"steps":[{"quit_app":"Safari"},{"open_app":"Notes"},{"keys":"cmd+n"},{"type":"Milk","enter":true},{"click":"Done"}]}}]}}' quit='{"type":"assistant","message":{"content":[{"type":"tool_use","id":"8","name":"mcp__mac__quit_app","input":{"except":["Claude","Terminal"]}}]}}' click='{"type":"assistant","message":{"content":[{"type":"tool_use","id":"1","name":"mcp__mac__click","input":{"x":1,"y":1}}]}}'
  mkdir -p "$d/a" "$d/b"
  print -rl -- "$plan" "$quit" | OFFHAND_USAGE_FILE=$d/a/usage osascript -l JavaScript "$F/lib/printer.js" "$d/a/session" "$d/a/STOP" --plain > "$d/a/out" 2>&1
  [[ "$(<"$d/a/out")" == *'📋 quit Safari, open Notes, press cmd+n, type "Milk" ↵, click "Done"'*'🚪 quit everything except Claude, Terminal'* && "$(<"$d/a/usage")" == "6 "* && ! -e $d/a/STOP ]] && print "ok    a plan says what it does, and counts as 5 steps, and quitting as one" || print -r -- "FAIL  a plan: $(<"$d/a/out") $(<"$d/a/usage")"
  print -rl -- "$click" "$click" "$click" "$plan" | OFFHAND_STEPS=6 OFFHAND_USAGE_FILE=$d/b/usage osascript -l JavaScript "$F/lib/printer.js" "$d/b/session" "$d/b/STOP" --plain > "$d/b/out" 2>&1
  [[ "$(<"$d/b/STOP")" == "paused after 3 steps" && "$(<"$d/b/usage")" == "3 "* ]] && print "ok    5 more steps aren't begun if only 3 are left" || print -r -- "FAIL  the limit: $(<"$d/b/STOP") $(<"$d/b/usage")"
  # Finding 20 of the review of 26 December 2026: also if it is the first thing that the AI does. And 0 steps left isn't the same as no limit.
  left() {   # left NAME STEPS WANTED EVENTS...
    local name=$1 steps=$2 wanted=$3 d="$T/left-$RANDOM" got; shift 3; mkdir -p "$d"
    print -rl -- "$@" | OFFHAND_STEPS=$steps OFFHAND_USAGE_FILE=$d/usage osascript -l JavaScript "$F/lib/printer.js" "$d/session" "$d/STOP" --plain > "$d/out" 2>&1
    got="$(cat "$d/STOP" 2>/dev/null) $(cut -d' ' -f1 "$d/usage" 2>/dev/null)"; [[ $got == "$wanted" ]] && print -r -- "ok    $name" || print -r -- "FAIL  $name: $got, not $wanted"
  }
  local tool='{"type":"item.started","item":{"type":"mcp_tool_call","id":"1","tool":"do_plan","arguments":{"steps":[{"keys":"tab"},{"keys":"tab"},{"keys":"tab"},{"keys":"tab"},{"keys":"tab"}]}}}' ask='{"type":"assistant","message":{"content":[{"type":"tool_use","id":"7","name":"mcp__mac__ask_user","input":{"question":"OK?"}}]}}'
  left "5 steps at once aren't begun as the first ones, either, if only 3 are left" 3 "paused after 0 steps " "$plan"
  left "the same with ChatGPT" 4 "paused after 0 steps 0" "$tool"
  left "if there are just enough, they are" 5 " 5" "$plan"
  left "without any left, not even one" 0 "paused after 0 steps " "$click"
  left "but a question always" 0 " 1" "$ask"
  left "and nothing at all means no limit" "" " 6" "$plan" "$click"
  # The AI's answers are counted for the tools: what came in the same answer as the step before it was sent without a look.
  turns() {   # turns NAME WANTED EVENTS...
    local name=$1 wanted=$2 d="$T/turns" got=none; shift 2; mkdir -p "$d"; print -r -- 9 > "$d/turn"   # from the last task
    print -rl -- "$@" | osascript -l JavaScript "$F/lib/printer.js" "$d/session" "$d/STOP" --plain > "$d/out" 2>&1
    [[ -e $d/turn ]] && got=$(<"$d/turn")
    [[ $got == $wanted ]] && print -r -- "ok    $name" || print -r -- "FAIL  $name: $got, not $wanted"
  }
  local begins='{"type":"stream_event","event":{"type":"message_start"}}' step='{"type":"assistant","message":{"content":[{"type":"tool_use","id":"1","name":"mcp__mac__click","input":{}}]}}'
  turns "the AI's answers are counted, not its steps" 2 "$begins" "$step" "$step" "$begins" "$step"
  turns "ChatGPT's program doesn't say, and the count of the last task is gone" none '{"type":"item.started","item":{"type":"mcp_tool_call","id":"1","tool":"click","arguments":{}}}'
)
stuck_part() (   # Claude: Opus takes over from Sonnet when that is stuck
  tools_window stuck
  does "greedy job"; check "if Sonnet asks for more, Opus takes over in the same conversation" 1 '[[ "$(run_nr 1)" == "run $SONNET low new"* && "$(run_nr 2)" == "run $OPUS medium resume"* ]] && (( $(runs) == 2 )) && shows "🔁 Switching to Opus 5.6 · medium: this is hard"'
  check "only once" 1 '[[ $(grep "^tools" "$D/calls" | sed -n 1p) == "tools more" && $(grep "^tools" "$D/calls" | sed -n 2p) == "tools less" ]]'
  check "it hears that it takes over, and that your own words are your Yes" 1 'grep -q "You are another AI model, and take over the task" "$D/tasks" && grep -q "ask again, unless the user'\''s own words for this task ask for exactly that" "$D/tasks"'
  does "plain job"; check "the next task is for Sonnet again, and it knows the conversation" 1 '[[ "$(run_nr 1)" == "run $SONNET low resume"* ]] && (( $(runs) == 1 ))'
  does "jammed page"; check "if three steps don't work, Opus takes over by itself" 1 '[[ "$(run_nr 1)" == "run $SONNET low resume"* && "$(run_nr 2)" == "run $OPUS medium resume"* ]] && (( $(runs) == 2 )) && shows "Switching to Opus 5.6 · medium: three steps didn’t work"'
  does "stuck page"; check "but not after two" 1 '(( $(runs) == 1 )) && [[ "$(run_nr 1)" == "run $SONNET low resume"* ]]'
  does "endless page"; check "nor because a task takes long" 1 '(( $(runs) == 1 )) && (( $(grep -c "^$SONNET scroll -> Done" "$D/calls") == 30 ))'
  does "risky page"; check "nor before a risky step: there the tools ask you, whichever model it is" 1 '(( $(runs) == 1 )) && ! grep -q "Offhand now changes" "$D/calls" && grep -q "WOULD ASK.*Send" "$RUN/actions.log"'
  types "/new"; : > "$D/no-takeover"; does "jammed page"; rm -f "$D/no-takeover"
  check "if Opus can't take over the conversation, Sonnet takes notes, and Opus starts a new one with them" 1 '[[ "$(run_nr 2)" == "run $OPUS medium resume"* && "$(run_nr 3)" == "run $SONNET medium resume notes" && "$(run_nr 4)" == "run $OPUS medium new"* ]] && (( $(runs) == 4 ))'
  types "/new"; : > "$D/calls"; : > "$D/slow-takeover"; types "jammed page"; within 15 '(( $(runs) == 2 ))'; rm -f "$D/slow-takeover"; says "And scroll down."
  check "what you say while Opus takes over is for Opus, too, if it has to interrupt" 8 '(( $(runs) == 3 )) && [[ "$(run_nr 3)" == "run $OPUS medium resume"* ]] && free'
  types "/new"; : > "$D/calls"; : > "$D/slow-takeover"; types "jammed page"; within 15 '(( $(runs) == 2 ))'; rm -f "$D/slow-takeover"; within 5 '[[ -e $RUN/takes-words ]]'; print -r -- "And scroll down." > "$RUN/words.new"; mv "$RUN/words.new" "$RUN/words"
  check "and if it doesn't, it reaches Opus in the same go" 15 '(( $(runs) == 2 )) && [[ "$(run_nr 2)" == "run $OPUS medium resume"* ]] && grep -q "^heard $OPUS: .*And scroll down." "$D/calls" && free'
  types "/effort high"; does "greedy job"; check "with an effort that you have set, Opus keeps to it" 1 '[[ "$(run_nr 1)" == "run $SONNET high"* && "$(run_nr 2)" == "run $OPUS high resume"* ]] && (( $(runs) == 2 ))'
  types "/effort automatic"; types "/model sonnet"; does "jammed page"; check "if you have chosen Sonnet yourself, it stays" 1 '(( $(runs) == 1 )) && [[ "$(run_nr 1)" == "run $SONNET low"* ]]'
  does "greedy job"; check "and may only think harder" 1 '[[ "$(run_nr 1)" == "run $SONNET low"* && "$(run_nr 2)" == "run $SONNET medium resume"* ]] && (( $(runs) == 2 ))'
)

parts=(words claude gpt launch rules handover effort signs stuck) expected=219
(( $# )) && parts=("$@") expected=0
for part in $parts; do
  (( $+functions[${part}_part] )) || refuse "there is no part $part"
done
for part in $parts; do
  slot
  { ${part}_part > "$T/$part.result" 2>&1; (( $? > 128 )) && print "FAIL  this part ended early" >> "$T/$part.result"; } &
done
wait
for part in $parts; do print -r -- "[$part]"; cat "$T/$part.result"; done
if grep -q '^FAIL' "$T"/*.result; then
  print "FAIL"
  for log in "$T"/*/{out,tasks,bubble,calls}; do [[ -s $log ]] && { print -r -- "--- ${log#$T/}"; tail -n 25 "$log"; }; done
  exit 1
fi
passed=$(cat "$T"/*.result | grep -c '^ok')
(( passed > 0 && (expected == 0 || passed == expected) )) && print "PASS: $passed checks" || { print "FAIL: $passed checks ran, not $expected"; exit 1; }
