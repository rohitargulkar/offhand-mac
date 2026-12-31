#!/bin/zsh
# Tests the launcher's limits, long jobs, fresh starts and stops, with a stand-in for the AI. About 40 seconds.
# Can't reach the microphone, Dictation, the keyboard or the shortcuts: the copy of Offhand that runs here doesn't have
# those files at all (lib/listen.js, lib/ears, ...), and is started with --no-voice. It shows no window either: in place
# of the bubble there is a script that only writes them down. The screen is a file, and no action is ever done.
# The checks themselves are shared with voice-flow-test.sh, which also needs the listener.
#   limits-test.sh [PART...]     all parts by default: just_before limits afresh review instant spoken_yes
#                                  one_at_a_time race fresh fresh_gpt voice_hint locks own_words ahead setups offers
emulate -R zsh
setopt null_glob no_bg_nice extended_glob
zmodload zsh/datetime || exit 1
F=${0:A:h:h}
T=$(mktemp -d "${TMPDIR:-/tmp}/offhand limits test.XXXXXX") || exit 1
T=${T:A}
trap 'rm -rf "$T"' EXIT
source "$F/test/refuse.zsh" && (( $+functions[refuse] )) || exit 2

A="$T/a copy"
mkdir -p "$A/lib" && cp -p "$F/offhand" "$A/" && cp -p "$F"/lib/{mac-mcp.js,printer.js,watcher.js,prompt.md,careful.md,choice.zsh,{memory,apps,setups,asking,restart,words,commands,watching}.zsh} "$A/lib/" || exit 1
from="$F/test/voice-flow-test.sh"
piece() { local s=$(sed -n "$1" "$from"); [[ -n $s ]] || refuse "voice-flow-test.sh has changed: $1"; print -r -- "$s"; }
piece '/bubble.js" <<.EOF.$/,/^EOF$/p' | sed '1d;$d' > "$A/lib/bubble.js"
piece '/^cat > "\$T\/brain" <<.EOF.$/,/^EOF$/p' | sed '1d;$d' > "$T/brain"; chmod +x "$T/brain"
eval "$(piece '/^within() {/,/^slot() /p')"
eval "$(piece "/ STOPPED='/p")"
eval "$(piece '/^halts() {/,/^questions_part() /p' | sed '$d')"
started() {
  within 10 'shows /quit && RUN=($D/state/run.*) && [[ -n $RUN ]] && grep -q ready "$D/bubble"' || print "FAIL  ${D:t}: the window didn't start"
  RUN=$RUN[1]
}
disarmed() { [[ ! -e $1 ]]; }   # there is no listener in this copy at all
functions -c prepare prepare_any
prepare() { prepare_any "$@" --no-voice; }
[[ -z $(print -rl -- "$A"/lib/(listen*|ears*|starter*|offhand-*)) && "$(<"$A/lib/bubble.js")" != *(NSWindow|NSPanel|Cocoa|AppKit)* ]] || refuse "the copy isn't free of the listener and of windows"
[[ "$(functions prepare)" == *--no-voice* ]] && grep -q '^  (( voice )) || return 0$' "$A/offhand" || refuse "--no-voice may no longer keep the listener off"

review_part() (   # found by reading the code
  open_window review; local rule='Rule: never send anything.'
  types "$rule This is big."; within 6 '(( $(tasks) == 1 )) && free'
  types "silent one"; within 6 '(( $(tasks) > 1 )) && free'; : > "$D/tasks"
  types "What now?"; check "if a fresh start fails, the next task still brings your rules along" 6 'grep -qF -- "User: $rule This is big." "$D/tasks" && grep -q "What now?" "$D/tasks"'
  within 6 'free && shows "All done"'; : > "$D/tasks"; types "And then?"; check "once the AI has them, they aren't repeated" 6 '[[ "$(<"$D/tasks")" == "And then?" ]]'
  within 6 free; types "/long 70"; within 3 'shows "Type yes to allow it"'; types "yes"; within 3 'shows "Now type or say the long job"'
  halts "Esc held down"; types "a long one"; check "a stop just before a long job also ends the permission for it" 4 'shows "The long job is off again" && free'
  sleep 0.6; types "all the steps"; check "so the next task pauses at the usual limit" 8 'shows "This task has taken 40 steps."'
  within 6 free; types "wait for it"; within 6 '[[ $(last_task) == *"wait for it" ]] && ! free'; sleep 0.5
  pkill -KILL -P $WINDOW -f "watcher.js $RUN/STOP"; check "if the emergency stop crashes, the task stops, and says why" 4 'shows "Stopping: the emergency stop had stopped working" && free'
  types "one more"; check "and the next task works" 6 '[[ $(last_task) == *"one more" ]] && free'
  types "wait again"; within 6 '[[ $(last_task) == *"wait again" ]] && shows "Working on it."'; sleep 0.3; n=$(tasks)
  says "and then this"; within 3 '[[ -e $RUN/STOP ]]'; says "words that wait"; kill -INT $WINDOW; within 6 free; sleep 1
  check "after Ctrl+C, words that were waiting don't start by themselves" 1 'free && [[ ! -e $RUN/voice-task ]] && ! grep -q "words that wait" "$D/tasks"'
  types "the steps"; within 6 '[[ $(last_task) == *"the steps" ]] && ! free'; types "continue"; within 8 '(( $(grep -c "Paused to save" "$D/out") == 2 )) && free'; sleep 0.6
  check "a \"continue\" typed before a pause doesn't count" 1 'free && [[ $(last_task) == *"the steps" ]]'
  types "/gpt"; check "with the other AI, it says that the conversation comes along" 4 'shows "ChatGPT gets what was said so far, without the pictures."'
  within 6 free; types "the steps"; check "during a task, the button hears what the AI is doing" 4 '[[ "$(<"$RUN/phase")" == (thinking|working|typing) ]]'; within 8 free
  exec 3>&-; check "nothing is left running" 6 'gone $WINDOW && ! pgrep -f "$D/state" > /dev/null'
)

instant_part() (   # simple commands without the AI. The tools are in dry-run mode and only write down what they would do.
  mkdir -p "$T/apps/Notes.app" "$T/apps/Google Chrome.app"; export OFFHAND_APPS=$T/apps; INSTANT=1 open_window instant
  dry() { grep -o "DRY .*" "$RUN/actions.log" 2>/dev/null; }
  types "Scroll down"; check "\"scroll down\" works at once, without the AI" 5 'shows "⚡ Scrolled down." && dry | grep -q "scroll down x5" && free && (( $(tasks) == 0 ))'
  types "again"; check "\"again\" does the same again" 5 'shows "⚡ Scrolled again." && (( $(dry | grep -c "scroll down x5") == 2 )) && free'
  says "Open Notes."; check "\"open Notes\" opens the app" 5 'dry | grep -qx "DRY open app Notes" && free'
  types "open YouTube"; check "\"open YouTube\" opens the website, as there is no such app" 5 'dry | grep -qx "DRY open https://www.youtube.com" && free'
  says "Search YouTube for black holes."; check "a plain search opens the results" 5 'dry | grep -qxF "DRY open https://www.youtube.com/results?search_query=black%20holes" && shows "⚡ Searched YouTube for “black holes”." && free'
  says "Look up café & 50% \"x\" on Wikipedia"; check "odd signs in it arrive as they are" 5 'dry | grep -qxF "DRY open https://en.wikipedia.org/w/index.php?search=caf%C3%A9%20%26%2050%25%20%22x%22" && free'
  says "Open YouTube and search for sea otters"; check "also in two halves" 5 'dry | grep -qxF "DRY open https://www.youtube.com/results?search_query=sea%20otters" && free'
  says "Next tab."; check "a spoken \"next tab\" presses the right keys" 5 'dry | grep -q "press ctrl+tab" && free'
  says "Turn it down a bit."; check "\"turn it down\" changes the volume" 5 'dry | grep -qx "DRY volume - 6" && free'
  says "Again."; check "and \"again\" then means the volume" 5 '(( $(dry | grep -cx "DRY volume - 6") == 2 )) && free'
  check "none of this went to the AI" 1 '(( $(tasks) == 0 ))'
  types "next tab"; check "typed, that goes to the AI: this window would get the keys" 6 '(( $(tasks) == 1 )) && [[ $(last_task) == *"next tab" ]] && free'
  check "and the AI hears what was done without it" 1 '[[ $(last_task) == *"I also said \"Scroll down\" \"again\" \"Open Notes.\" \"open YouTube\" \"Search YouTube for black holes.\" \"Look up café & 50% \"x\" on Wikipedia\" \"Open YouTube and search for sea otters\" \"Next tab.\" \"Turn it down a bit.\" \"Again.\", and Offhand did that at once"* ]]'
  # Quitting needs the list of open apps, which these tests don't have. So this only checks what is understood; mcp-smoke.sh checks the rest.
  mkdir -p "$T/apps/Safari.app"
  means() { ( eval "$(sed -n '/^find_app()/,/^}/p; /^volume_words()/,/^}/p; /^media_words()/,/^}/p; /^fact_words()/,/^}/p; /^without_fillers()/,/^}/p; /^search_words()/,/^}/p; /^instant()/,/^}/p; /^json_str()/,/^}/p; /^url_words()/,/^}/p' "$F/offhand")"; typeset -A SITES=(youtube www.youtube.com) SEARCHES=(youtube 'yt/%s' wikipedia 'wiki/%s' google 'g/%s') SITE_NAMES=(youtube YouTube wikipedia Wikipedia google Google); SPOKEN=0; instant "$1" && print -r -- "$TOOL $ARGS $DONE" || print no ) }
  loud() { local w=$1 x bad=""; shift; for x; do [[ "$(means "$x")" == "$w"* ]] || bad+="$x: $(means "$x"); "; done; [[ -z $bad ]] || { print -r -- "$bad"; return 1; }; }
  check "what people say to begin doesn't matter" 1 'loud "open_url {\"url\":\"https://wiki/otters\"}" "Okay, go to Wikipedia and search for otters." "I want you to open Wikipedia and I want you to search for otters." "Um, so go on Wikipedia and look up otters" "open wikipedia on com and search for otters" && loud "open_url {\"url\":\"https://www.youtube.com\"}" "Okay, open YouTube" "Can you open YouTube please"'
  check "a video on something: the results on YouTube" 1 'loud "open_url {\"url\":\"https://yt/ai\"}" "Find me a video on AI." "Okay, open YouTube and find me a video on AI" "search for videos about AI on YouTube"'
  check "anything more particular is for the AI" 1 'loud no "Go on Wikipedia and look for giraffes and what they eat" "find me a video that explains AI" "find me a video on it" "find me a video on otters and play it" "yeah it is open" "so open the door"'
  check "\"go to\" a website just opens it" 1 'loud "open_url {\"url\":\"https://www.youtube.com\"}" "go to youtube" "Okay, now go back to YouTube."'
  check "ways to say louder" 1 'loud "volume + 12" "turn it up" "Turn up the music." "louder" "turn the volume up" "volume up" && loud "volume + 6" "a bit louder" "turn it up a little bit" && loud "volume + 25" "turn it up a lot" "way louder"'
  check "and quieter" 1 'loud "volume - 12" "turn it down please" "Offhand, turn down the volume" "quieter" "make it quieter" "lower the volume" && loud "volume - 25" "turn it way down"'
  check "a number, half, all the way, off and on" 1 'loud "volume = 30 " "volume 30" "set the volume to 30%" "turn the volume down to 30 percent" && loud "volume = 50 " "volume to half" && loud "volume = 100 " "full volume" && loud "volume mute" "mute" "mute it" "turn the sound off" && loud "volume unmute" "unmute" "turn the sound back on"'
  check "anything else about sound is for the AI" 1 'loud no "turn my mic volume up" "mute the mic" "turn down the brightness" "turn down the offer" "turn it off" "mute this tab" "mute anna" "volume 300" "turn it down and play jazz" "turn up the volume in spotify" "dont mute it" "reduce the text"'
  check "pause, play, next and previous song" 1 'loud "media pause" "pause" "Pause the music." "stop the music" && loud "media play" "play" "resume" "play the music" && loud "media next" "next song" "skip this song" "play the next track" && loud "media previous" "previous song" "go back a song"'
  check "but what to play is for the AI" 1 'loud no "play some jazz" "play the next video on the list" "pause for a minute" "skip the intro" "stop"'
  says "Next song."; check "\"next song\" needs no AI" 5 'dry | grep -qx "DRY media next" && shows "⚡ Next song." && free'
  check "\"quit\" with one or more apps is understood" 1 '[[ "$(means "Quit Notes.")" == "quit_app {\"names\":[\"Notes\"]} Quit Notes" && "$(means "quit the notes app, chrome and safari please")" == "quit_app {\"names\":[\"Notes\",\"Google Chrome\",\"Safari\"]} Quit Notes, Google Chrome, Safari" ]]'
  check "anything else with \"quit\" is a task for the AI" 1 '[[ "$(means "quit everything")$(means "quit notes and open safari")$(means "quit it")$(means "quit spotify")$(means "quit notes but save it")$(means "quit")$(means "dont quit notes")" == nonononononono ]]'
  types "quit notes"; check "if it can't be done at once, the AI hears it" 6 '[[ $(last_task) == *"quit notes" ]] && free'
  types "scroll down and send it"; check "a longer sentence is a task for the AI, and it hears that only once" 6 '[[ $(last_task) == "scroll down and send it" ]] && free'
  for words in "Search YouTube for cats and play the first one" "Search YouTube for that" "Look up otters on Wikipedia and tell me what they eat" "Find my order on Amazon" "Google it"; do n=$(dry | wc -l); says "$words"; check "for the AI: $words" 6 '[[ $(last_task) == "$words" ]] && free && (( $(dry | wc -l) == n ))'; done
  types "open the pod bay doors"; check "so is an app that isn't installed" 6 '[[ $(last_task) == "open the pod bay doors" ]] && free'
  n=$(dry | wc -l); halts "Esc held down"; types "scroll up"; check "a stop just before it wins" 4 'shows "Stopped before it began" && free && (( $(dry | wc -l) == n ))'
  sleep 0.5; types "wait here"; within 6 'shows "Working on it."'; n=$(tasks); says "Scroll down."
  check "during a task, it belongs to that task" 6 '(( $(tasks) == n + 1 )) && [[ $(last_task) == *"Scroll down." ]]'
)
facts_part() (   # step 6 of 27 December 2026: small things that needed the AI, and don't
  mkdir -p "$T/apps5/Notes.app" "$T/apps5/Google Chrome.app"; export OFFHAND_APPS=$T/apps5 OFFHAND_TEST_FACT="Now drawing from 'Battery Power' -InternalBattery-0 (id=1) 85%; discharging; 3:45 remaining present: true"; INSTANT=1 open_window facts
  dry() { grep -o "DRY .*" "$RUN/actions.log" 2>/dev/null; }; count() { local n=$(dry | grep -cx "$1"); print ${n:-0}; }
  says "Okay, open YouTube."; check "\"okay\" in front doesn't matter" 5 '(( $(count "DRY open https://www.youtube.com") == 1 )) && free'
  says "Um, so, Offhand, open Notes, please."; check "nor \"um\", the name and \"please\"" 5 '(( $(count "DRY open app Notes") == 1 )) && free'
  says "Okay, that's the other thing. Open YouTube."; check "talk in front of it doesn't, either" 5 '(( $(count "DRY open https://www.youtube.com") == 2 )) && free'
  says "Scroll down. Open Notes."; check "two simple ones after each other are both done, in this order" 5 '[[ "$(dry | tail -n 2)" == "DRY scroll down x5"*"DRY open app Notes" ]] && free && shows "⚡ Scrolled down. Opened Notes."'
  says "Go to Chrome."; check "\"go to\" an app" 5 '(( $(count "DRY open app Google Chrome") == 1 )) && free'
  check "none of this went to the AI" 1 '(( $(tasks) == 0 ))'
  says "What's my battery at?"; check "the battery, at once" 5 'shows "⚡ Your battery is at 85 percent. That is enough for about 3 hours." && free && (( $(tasks) == 0 ))'
  check "and aloud, if you have asked aloud" 2 '[[ "$(<"$RUN/aloud")" == $'"'"'answer\n'"'"'"Your battery is at 85 percent. That is enough for about 3 hours. " ]]'
  n=0; for words in "Turn it on. Open YouTube." "Open YouTube. And tell me what is new." "It is the note about the party on Friday. Open Notes." "Go to the second page" "Open Notes. Can you?" "Don't open YouTube. Open Notes." "what time is it in Tokyo" "how much storage does Notes use" "what's my battery like compared to yours"; do n=$(( n + 1 )); says "$words"; check "for the AI: $words" 6 '(( $(tasks) == n )) && [[ $(last_task) == *"$words" ]] && free'; done
  says "What did you say?"; check "\"what did you say?\" repeats it without the AI" 5 '(( $(tasks) == n )) && shows "⚡ All done." && free'
  answers() { ( eval "$(sed -n '/^tell_fact()/,/^}/p; /^fact_words()/,/^}/p' "$F/offhand")"; local OFFHAND_TEST_FACT=$2; fact_words "$1" && tell_fact "$ARGS" && print -r -- "$DONE" || print no ); }; same_() { local got=$(answers "$1" "$2"); [[ $got == "$3" ]] || { print -r -- "        $1 -> $got" >&2; return 1; }; }
  check "the battery in every state" 1 'same_ "what'"'"'s my battery" "88%; charging; 0:59 remaining" "Your battery is at 88 percent, and it is charging" && same_ "how much battery do i have left" "100%; charged; 0:00 remaining" "Your battery is full" && same_ "battery" "9%; discharging; 0:25 remaining" "Your battery is at 9 percent. That is enough for about 25 minutes" && same_ "battery level" "50%; discharging; (no estimate)" "Your battery is at 50 percent" && same_ "is my mac charging" "AC Power 80%; AC attached; not charging" "Your battery is at 80 percent, plugged in, but not charging" && same_ battery "no battery here" no'
  check "the storage, as Finder counts it" 1 'same_ "what'"'"'s my storage" "23456789012 245107195904" "You have 23 of 245 gigabytes free" && same_ "how much space do i have left on this mac" "1500000000 994662584320" "You have 2 of 995 gigabytes free" && same_ "how much storage do i have" "0 0" no && same_ "how much storage do i have" "x y" no'   # always with a made-up answer: the test never asks the disk
  check "Wi-Fi" 1 'same_ "is my wifi working" "Wi-Fi Power (en0): On 10.0.0.7 Reachable" "Wi-Fi is on, and you are online" && same_ "am i on wi-fi" "Wi-Fi Power (en0): On  Not Reachable" "Wi-Fi is on, but not connected to a network" && same_ "is the wifi on" "Wi-Fi Power (en0): Off  Not Reachable" "Wi-Fi is off" && same_ "is the internet working" "Wi-Fi Power (en0): On 10.0.0.7 Not Reachable" "You are connected to Wi-Fi, but there is no internet"'
  check "the time and the date" 1 '[[ "$(answers "what time is it" x)" == "It is "<1-12>:[0-5][0-9]" "[AP]M && "$(answers "what day is it today" x)" == "Today is "*"day, "*" "<1-31> ]]'
  types "/quit"; within 6 'gone $WINDOW'
)
spoken_yes_part() (   # a yes that you say to a question in a dialog reaches the next tool server
  open_window spoken_yes
  types "ask me"; within 6 'shows "Working on it."'; says "Yes, please!"
  check "a spoken yes is kept, with the question that it was about" 6 'grep -q "Delete \"report.pdf\"?" "$RUN/said-yes" && [[ $(head -1 "$RUN/said-yes") == <1700000000000-> ]]'
  within 6 '(( $(tasks) == 2 )) && free'; types "hello"; check "it is gone with the next task" 6 '(( $(tasks) == 3 )) && [[ ! -e $RUN/said-yes ]] && free'
  types "ask once more"; within 6 '(( $(grep -c "Working on it." "$D/out") == 2 ))'; sleep 0.2; halts "Esc held down" 700; says "Yes."; within 6 'shows "Stopped before it began"'; sleep 0.8
  check "a stop takes a spoken yes back" 2 '[[ ! -e $RUN/said-yes ]] && free'; n=$(tasks); types "go on then"; within 6 '(( $(tasks) == n + 1 ))'
  check "and the next task doesn't bring it again" 1 '[[ $(last_task) != *"spoken answer"* && $(last_task) == *"I had stopped you"* && ! -e $RUN/said-yes ]]'; within 6 free
  types "ask again"; within 6 '(( $(grep -c "Working on it." "$D/out") == 3 ))'; says "Yes, but not the second one"
  check "anything but a plain yes isn't" 6 '(( $(tasks) == n + 3 )) && [[ ! -e $RUN/said-yes ]]'
)

one_at_a_time_part() (   # two windows: only one may work, however the tasks were given
  open_window one; local first=$D firstrun=$RUN shared=$D/state
  types "wait for a while"; within 6 'shows "Working on it."'
  D2="$T/one-b"; mkdir -p "$D2"; : > "$D2/tasks"; : > "$D2/bubble"; mkfifo "$D2/in"
  D=$D2 BUBBLE_LOG=$D2/bubble $command < "$D2/in" > "$D2/out" 2>&1 & second=$!
  exec 4> "$D2/in"; within 8 'grep -qF /quit "$D2/out"'
  two() { grep -c "Another Offhand window is working on a task" "$D2/out"; }
  print "typed in the second" >&4; check "a typed task doesn't start while another window works" 5 '(( $(two) == 1 )) && [[ ! -s $D2/tasks ]]'
  R2=(${shared}/run.*(om)); R2=${R2:#$firstrun}; print -r -- "said in the second" > "$R2/x" && mv "$R2/x" "$R2/voice-task"
  check "nor does a spoken one" 5 '(( $(two) == 2 )) && [[ ! -s $D2/tasks ]]'
  out=$(D=$D2 $command "a single task" 2>&1 < /dev/null); code=$?
  check "nor does offhand \"task\", and it says so" 1 '[[ $out == *"Another Offhand window is working"* ]] && (( code == 1 )) && [[ ! -s $D2/tasks ]]'
  says "and one more thing, wait"; within 6 '(( $(tasks) == 2 ))'; print "in between" >&4
  check "what you add in the first window keeps its turn" 5 '(( $(two) == 3 )) && [[ ! -s $D2/tasks ]]'
  says "stop"; within 6 'free'; print "now it is free" >&4
  check "once the first is done, the second may" 6 '[[ $(<"$D2/tasks") == "now it is free" ]]'
  types "wait once more"; within 6 '(( $(tasks) == 3 )) && ! free'; kill -KILL $WINDOW; within 3 '! kill -0 $WINDOW 2>/dev/null'
  print "after the crash" >&4; check "a window that was ended by force doesn't block the others" 6 '[[ "$(tail -n 1 "$D2/tasks")" == "after the crash" ]]'
  kill $(tail -n 1 "$first/brains") 2>/dev/null; sleep 0.8
  mkdir "$shared/run.older"; print $second > "$shared/run.older/busy"; print "third" >&4
  check "a window of an older version, without the lock, counts too" 5 '(( $(two) == 4 ))'
  rm -r "$shared/run.older"; print "last" >&4; check "and then it works again" 6 '[[ "$(tail -n 1 "$D2/tasks")" == *last ]]'
  exec 4>&-; within 6 '! kill -0 $second 2>/dev/null'
)
race_part() (   # both start at the same moment, 10 times: never both at once
  prepare race; both=0 none=0
  for i in {1..10}; do
    : > "$D/tasks"
    $command "wait a" > "$D/out.a" 2>&1 < /dev/null & a=$!
    $command "wait b" > "$D/out.b" 2>&1 < /dev/null & b=$!
    within 8 '(( $(tasks) >= 1 )) && grep -q "Another Offhand" "$D/out.a" "$D/out.b"'; sleep 0.2
    (( $(tasks) > 1 )) && both=1; (( $(tasks) == 0 )) && none=1
    kill -INT $a $b 2>/dev/null; wait $a 2>/dev/null; wait $b 2>/dev/null; within 5 '! kill -0 $a 2>/dev/null && ! kill -0 $b 2>/dev/null'
  done
  check "two that start at the same moment: always exactly one works" 1 '(( ! both && ! none ))'
)
settings_part() (   # /ask and /look: what new users begin with, and how they change it
  export OFFHAND_ASK=more; open_window settings
  check "it is told to ask first" 3 'grep -q "This user wants to be asked first" "$D/state/AGENTS.md"'
  types "/look on"; check "/look on" 3 '[[ -e $D/state/looks-first ]] && shows "goes to the AI together with each task"'; types "/look off"; check "/look off" 3 '[[ ! -e $D/state/looks-first ]]'
  types "/ask"; check "/ask says how it is" 3 'shows "/ask less: what you ask for in plain words is enough"'
  types "/ask less"; within 3 'shows "Type yes to allow it"'; check "/ask less changes nothing without your yes" 1 '[[ ! -e $D/state/asks-less ]]'; types "yes"; check "with it, it does" 3 '[[ -e $D/state/asks-less ]] && shows "now counts as your yes"'
  types "/ask more"; check "/ask more takes it back" 3 '[[ ! -e $D/state/asks-less ]]'
)
fresh_part() (   # a long job goes on in a fresh conversation, with the AI's notes and all of your words
  export OFFHAND_FRESH_DURING=80000; open_window fresh
  types "/limit 200 300"; within 3 'shows "Type yes"'; types "yes"; within 3 'shows "after 200 steps"'
  types "Rule: never send anything."; within 6 '(( $(tasks) == 1 )) && free'
  types "a long job with letters"; check "in the middle of a long job, it takes notes and goes on" 15 'shows "Offhand takes notes" && [[ "$(<"$D/tasks")" == *"Go on with the task." ]] && free'
  notes=$(sed -n '/^(You are in the middle/,$p' "$D/tasks")
  check "the AI is asked for the notes in the old conversation" 1 'grep -q "^(This is from Offhand, not from the user" "$D/tasks"'
  check "the new one has your earlier words and the task, word for word" 1 '[[ $notes == *"User: Rule: never send anything."* && $notes == *"in the user'\''s words: a long job with letters"* ]]'
  check "and the notes, and the last things from the log" 1 '[[ $notes == *"Ann owes 42.17 dollars"* && $notes == *"click \"Next letter\" number 15"* ]]'
  check "and all that you answered in dialogs, however long, and what failed" 1 '[[ $notes == *"only under 20 dollars, never Bob"* && $notes == *"ERROR click: it failed"* ]]'
  check "an earlier Yes doesn't count for the next step" 1 '[[ $notes == *"before anything hard to undo, ask again"* ]]'
  check "it really is a new conversation, and nothing was done between the stop and the notes" 1 '! grep -qx -- --resume "$D/args" && [[ ! -s $D/after-stop ]]'
  within 6 free; types "/usage"; check "all the steps count" 3 'shows "This window so far: 2 tasks, 27 steps"'
  within 6 free; : > "$D/tasks"; types "a long job, and words"; within 15 '[[ -e $RUN/takes-words ]] && grep -q "phase\|working\|thinking" "$RUN/phase"'; print -r -- "Only the first ten letters." > "$RUN/x" && mv "$RUN/x" "$RUN/words"
  check "what you say just before a fresh start isn't lost, and comes only once" 20 'free && (( $(grep -c "while you are working.) Only the first ten" "$D/tasks") == 1 ))'
  types "/limit 25 300"; within 3 'shows "after 25 steps"'; : > "$D/tasks"
  types "another long job"; check "the limit for one task counts across a fresh start" 15 'shows "This task has taken 25 steps." && free'
  # Finding 17 of the review of 26 December 2026: the AI's notes may quote anything from the screen, so they are only for going on with this task.
  check "the AI's notes aren't kept on the disk" 2 '[[ -s $D/state/memory ]] && ! grep -q "42.17" "$D/state/memory" && [[ ! -e $RUN/notes-answer ]]'
  types "/gpt"; within 4 'shows "gets what was said so far"'; : > "$D/tasks"; types "hello you"; check "and another AI doesn't get them" 6 '[[ "$(<"$D/tasks")" == *"User: another long job"*"hello you" && "$(<"$D/tasks")" != *42.17* ]] && free'
  types "/claude"; within 4 '(( $(grep -c "gets what was said so far" "$D/out") == 2 ))'; types "back again"; within 6 '[[ $(last_task) == *"back again" ]] && free'
  types "/limit 200 900"; within 3 '(( $(grep -c "Type yes" "$D/out") == 2 ))'; types "yes"; within 3 'shows "after 900 in one"'
  : > "$D/notes-fail"; : > "$D/tasks"; n=$(grep -c "takes notes" "$D/out")
  types "the third long job"; check "if the notes don't work out, the old conversation goes on, once and for all" 15 'shows "it goes on in the old conversation" && [[ "$(tail -n 1 "$D/tasks")" == *"go on with the task. Don'\''t repeat"* ]] && free && grep -qx -- --resume "$D/args" && (( $(grep -c "takes notes" "$D/out") == n + 1 ))'
  rm -f "$D/notes-fail"; : > "$D/notes-slow"
  for how in "Ctrl+C" "Esc" "word"; do
    : > "$D/tasks"; types "a long job, $how"; within 15 'grep -q "^(This is from Offhand, not" "$D/tasks"'; sleep 0.3
    case $how in Ctrl+C) kill -INT $WINDOW ;; Esc) halts "Esc held down" ;; word) says "Stop." ;; esac
    check "a stop while it takes notes ends the job: $how" 6 'free && [[ "$(tail -n 1 "$D/tasks")" != *"Go on with the task." ]] && (( $(grep -c "^Stopped" "$D/out") >= 1 ))'; sleep 0.6; free || print "FAIL  it went on"
  done
  rm -f "$D/notes-slow"; : > "$D/slow-end"; : > "$D/tasks"; types "a long job, once more"; within 15 'grep -q "getting a fresh" "$RUN/STOP"'; halts "Esc held down"
  check "a stop just before it takes notes ends the job, too" 6 'free && ! grep -q "^(You are in the middle" "$D/tasks"'; sleep 0.6; free || print "FAIL  it went on"
  rm -f "$D/slow-end"; types "and now"; check "the next task then works, and the AI knows about the stop" 6 '[[ $(last_task) == "$STOPPED and now" ]] && free'
  exec 3>&-; check "nothing is left running after all that" 6 'gone $WINDOW && ! pgrep -f "$D/state" > /dev/null'
)
fresh_gpt_part() (   # the same with ChatGPT, whose program doesn't tell the size: it is estimated from the pictures
  export OFFHAND_FRESH_DURING=30000 OFFHAND_FRESH_ABOVE=10000 JOB_STEPS=30; open_window fresh_gpt --gpt
  types "a long job"; check "ChatGPT: a long job goes on in a fresh conversation, too" 15 'shows "takes notes" && [[ "$(<"$D/tasks")" == *"Go on with the task." ]] && free'
  types "/usage"; check "ChatGPT: the size of the conversation is known" 3 'grep -oE "about [0-9]+,000 tokens" "$D/out" | grep -vq "about 0,"'
  : > "$D/tasks"; types "What now?"; check "ChatGPT: and between two tasks as well" 6 '[[ "$(<"$D/tasks")" == *"starts afresh"*"User: a long job"*"What now?" ]] && free'
)
voice_hint_part() (   # the tools know whether anybody listens in this window
  open_window voice_hint; types "hello"; within 6 '(( $(tasks) == 1 ))'
  check "without voice, a question doesn't suggest to speak" 2 'grep -qF "\"OFFHAND_NO_VOICE\":\"1\"" "$D/args"'
  check "and the first click needs a look at the screen" 1 'grep -q OFFHAND_LOOK_FIRST "$D/args"'
)

locks_part() (   # /lock, /unlock and /apps, and the same by voice
  mkdir -p "$T/apps2/Notes.app" "$T/apps2/Google Chrome.app" "$T/apps2/Robinhood.app"; export OFFHAND_APPS=$T/apps2; open_window locks; local F="$D/state/apps"
  types "/lock robinhood"; check "/lock takes an app that is installed" 4 'shows "Locked: Robinhood" && grep -qx "no app Robinhood" "$F"'
  types "/lock https://www.Coinbase.com/buy"; check "and a website by its address" 4 'grep -qx "no site coinbase.com" "$F"'
  says "Never touch Chrome."; check "\"never touch Chrome\" locks it, and leaves no rule that would stay behind" 4 'grep -qx "no app Google Chrome" "$F" && ! grep -qs "Never touch Chrome" "$D/state/rules" && (( $(tasks) == 0 )) && free'
  types "hello there"; check "the AI hears about it with the next task" 6 '[[ $(last_task) == *"hello there" ]] && grep -q "can.t use them: .*Robinhood.*coinbase.com" "$D/tasks" && free'
  print -r -- "Never send anything." > "$D/state/rules"; says "Forget that rule."; check "\"forget that rule\" after a lock doesn't delete another rule instead" 4 'shows "Google Chrome is locked, which is more than a rule" && [[ "$(<"$D/state/rules")" == "Never send anything." ]] && grep -qx "no app Google Chrome" "$F" && free'
  says "Forget the rule about Chrome."; check "\"forget the rule about Chrome\" says how to unlock it" 4 '(( $(grep -c "Google Chrome is locked, which is more" "$D/out") == 2 )) && grep -qx "no app Google Chrome" "$F" && free'
  says "Forget everything."; check "\"forget everything\" keeps the locks, and says so" 6 'shows "Still locked: Robinhood, Google Chrome, coinbase.com" && [[ ! -e $D/state/rules ]] && grep -qx "no app Google Chrome" "$F" && free'
  says "Unlock Chrome."; check "a voice can't take a lock away" 4 'shows "Only you can unlock that" && grep -qx "no app Google Chrome" "$F" && free'
  types "/unlock chrome"; check "typing can" 4 'shows "Unlocked: Google Chrome" && ! grep -q Chrome "$F"'
  types "lock the door in the game"; check "\"lock the door\" is a task like any other" 6 '[[ $(last_task) == *"lock the door in the game" ]] && free'
  types "never use exclamation marks"; check "and so is a rule about something else" 6 '[[ $(last_task) == *"never use exclamation marks" ]] && ! grep -q exclam "$F" && free'
  types "/apps"; check "no app needs a question, and /apps shows what is locked" 4 'shows "without asking" && shows "🔒 coinbase.com"'
  types "/apps ask on"; check "/apps ask on brings the questions back" 4 'grep -qx "ask on" "$F" && shows "asks before it uses any other app"'
  types "/apps ask off"; check "and /apps ask off ends them" 4 '! grep -q "ask o" "$F" && (( $(grep -c "without asking" "$D/out") == 2 ))'
)

own_words_part() (   # what you say yourself needs no question. So the tools get your own words, and only those of this task
  open_window own_words; words() { local f=("$D"/state/run.*/asked(N)); [[ -n $f ]] && print -r -- "$(<$f[1])"; }
  types "delete this note"; check "the tools get your own words" 6 '[[ "$(words)" == "delete this note" ]] && grep -q "OFFHAND_ASKED_FILE" "$D/args" && free'
  check "and know which app Offhand itself runs in" 1 'grep -qE "\"OFFHAND_OWN_APP\":\"[0-9]{2,}\"" "$D/args"'
  print "delete 1" > "$(print "$D"/state/run.*(N))/asked-done"
  types "open safari and look at the news"; check "with the next task, those of the last one are gone" 6 '[[ "$(words)" == "open safari and look at the news" ]] && [[ -z "$(print "$D"/state/run.*/asked-done(N))" ]] && free'
  types "wait for it"; within 6 '[[ $(last_task) == *"wait for it" ]] && ! free'; says "And delete the old one."
  check "what you say during a task is added" 6 '[[ "$(words)" == "wait for it"$'"'\\n'"'"And delete the old one." ]]'; within 6 free
)
ahead_part() (   # "open YouTube and ...": it opens while you are still speaking. Everything is in dry-run mode, and only written down.
  mkdir -p "$T/apps/Notes.app" "$T/apps/Google Chrome.app" "$T/apps/Tide Tables.app"; export OFFHAND_APPS=$T/apps OFFHAND_TEST_APPS=1; INSTANT=1 open_window ahead
  hear() { print -r -- "$1" > "$RUN/speaking.tmp" && mv "$RUN/speaking.tmp" "$RUN/speaking"; }   # what the listening box writes
  over() { rm -f "$RUN/speaking"; says "$1"; }; early() { local n=$(grep -c "behind the other windows, while" "$RUN/actions.log" 2>/dev/null); print ${n:-0}; }
  front() { local n=$(grep -c "DRY to the front" "$RUN/actions.log" 2>/dev/null); print ${n:-0}; }
  hear "free Open YouTube"; sleep 0.8; check "the name alone could still go on, so nothing opens" 1 '(( $(early) == 0 ))'
  hear "free Open YouTube and"; check "with \"and\", it opens while you speak, before any task" 4 '(( $(early) == 1 && $(tasks) == 0 )) && grep -q "open https://www.youtube.com behind" "$RUN/actions.log" && free'
  hear "free Open YouTube and look for cats and open Notes and"; sleep 0.8; check "only once, and only what comes first" 1 '(( $(early) == 1 && $(front) == 0 ))'
  over "Open YouTube and play something calm."; check "then it comes to the front, and the AI works as usual" 6 '(( $(front) == 1 && $(tasks) == 1 )) && [[ $(last_task) == "Open YouTube and play something calm." ]]'
  within 6 free; says "Now play the second one."; check "the next task hears nothing of it" 6 '[[ $(last_task) == "Now play the second one." ]] && (( $(tasks) == 2 ))'
  within 6 free; hear "free Open Notes and"; within 4 '(( $(early) == 2 ))'; over "Open votes and count them."; check "if it had misheard you, that stays behind, and the AI is told" 6 '(( $(early) == 2 && $(front) == 1 )) && [[ $(last_task) == *"misheard me"*"Open votes and count them." ]]'
  within 6 free; hear "free Open Notes and"; within 4 '(( $(early) == 3 ))'; rm -f "$RUN/speaking"; sleep 0.3; says "What is new there?"; within 6 '(( $(tasks) == 4 ))'; check "nothing comes to the front if you then say something else" 1 '(( $(front) == 1 ))'
  within 6 free; for words in "Delete the note and" "Don't open YouTube and" "Tell Anna to open YouTube and" "Open the front door and" "Open YouTube android" "Send it and open Notes and" "Scroll down and"; do hear "free $words"; sleep 0.25; rm -f "$RUN/speaking"; sleep 0.15; done
  sleep 0.6; check "nothing else is ever done early" 1 '(( $(early) == 3 && $(tasks) == 4 ))'
  hear "free Open YouTube and"; within 4 '(( $(early) == 4 ))'; over "Open YouTube and look for cats."; check "a plain search after that needs no AI" 6 'grep -q "DRY open https://www.youtube.com/results?search_query=cats" "$RUN/actions.log" && free && (( $(tasks) == 4 && $(front) == 1 ))'
  print "no site youtube.com" > "$D/state/apps"; hear "free Open YouTube and"; sleep 1.2; over "Open YouTube and wave."; check "a locked website isn't opened, and the AI isn't told that it was" 6 '(( $(early) == 4 && $(front) == 1 )) && [[ $(last_task) == "(Since your last task, I also said \"Open YouTube and look for cats.\", and Offhand did that at once, without you.) Open YouTube and wave." ]]'
  within 6 free; print "ask on" > "$D/state/apps"; hear "free Open Notes and"; sleep 1.2; rm -f "$RUN/speaking"; check "with /apps ask on, it doesn't open anything, and doesn't ask while you speak" 1 '(( $(early) == 4 )) && ! grep -qE "^[^ ]+ +(ASK|WOULD ASK)" "$RUN/actions.log"'
  : > "$D/state/apps"; sleep 0.2; hear "box Open Tide Tables and"; sleep 1.2; rm -f "$RUN/speaking"; check "with the box open, an app that isn't running has to wait" 1 '(( $(early) == 4 ))'
  # Finding 18: not right after a stop, and not while another window is working
  sleep 0.2; halts "Esc held down"; hear "free Open YouTube and"; sleep 1.2; rm -f "$RUN/speaking"; check "right after a stop, nothing opens early" 1 '(( $(early) == 4 ))'
  mkdir -p "$D/state/run.other"; sleep 30 & other=$!; print $other > "$D/state/run.other/busy"; sleep 2; hear "free Open YouTube and"; sleep 1.2; rm -f "$RUN/speaking"; check "nor while another window is working" 1 '(( $(early) == 4 ))'
  kill $other; wait $other 2>/dev/null; rm -r "$D/state/run.other"; sleep 0.2; hear "free Open YouTube and"; check "but afterwards it does again" 4 '(( $(early) == 5 ))'; rm -f "$RUN/speaking"; sleep 0.2
  types "/quit"; within 6 'gone $WINDOW'
  OFFHAND_AHEAD=0 INSTANT=1 open_window ahead_off; hear "free Open YouTube and"; sleep 1.2; check "OFFHAND_AHEAD=0 switches it off" 1 '(( $(early) == 0 ))'; types "/quit"; within 6 'gone $WINDOW'
)

pausing_part() (   # "open Notes" and a pause: it isn't certain that this was all, but Notes is needed in any case, so it may already start
  mkdir -p "$T/apps6/Notes.app"; export OFFHAND_APPS=$T/apps6 OFFHAND_TEST_APPS=1; INSTANT=1 open_window pausing
  hear() { print -r -- "$1" > "$RUN/speaking.tmp" && mv "$RUN/speaking.tmp" "$RUN/speaking"; }; paused() { print -r -- "$1" > "$RUN/early.tmp" && mv "$RUN/early.tmp" "$RUN/early"; }; over() { rm -f "$RUN/early" "$RUN/speaking"; says "$1"; }
  dry() { local n=$(grep -c "DRY $1" "$RUN/actions.log" 2>/dev/null); print ${n:-0}; }
  hear "free Open Notes"; sleep 0.6; check "the name alone: nothing yet" 1 '(( $(dry "open Notes behind") == 0 ))'; paused "Open Notes."; check "after a pause, it begins to open, although you may go on" 4 '(( $(dry "open Notes behind") == 1 && $(dry "to the front") == 0 && $(tasks) == 0 ))'
  over "Open Notes."; check "if that was all, it only comes to the front, and is not opened a second time" 6 '(( $(dry "to the front") == 1 && $(dry "open app Notes") == 0 && $(tasks) == 0 )) && shows "⚡ Opened Notes." && free'
  hear "free Open Notes"; paused "Open Notes."; within 4 '(( $(dry "open Notes behind") == 2 ))'; rm -f "$RUN/early"; hear "free Open Notes and read"; sleep 0.3; over "Open Notes and read the first one."; check "if you go on, the AI works in it as usual" 6 '(( $(dry "open Notes behind") == 2 && $(dry "to the front") == 2 && $(tasks) == 1 )) && [[ $(last_task) == *"Open Notes and read the first one." ]]'
  within 6 free; hear "free Open Notes"; paused "Open Notes."; within 4 '(( $(dry "open Notes behind") == 3 ))'; over "Open YouTube."; check "if it was something else in the end, that is opened" 6 '(( $(dry "to the front") == 2 && $(dry "open https://www.youtube.com") == 1 && $(tasks) == 1 )) && free'
  hear "free Okay, open YouTube"; paused "Okay, open YouTube."; check "a website, too, and after \"okay\"" 4 '(( $(dry "open https://www.youtube.com behind") == 1 ))'; over "Okay, open YouTube."; check "and it isn't opened twice" 6 '(( $(dry "to the front") == 3 && $(dry "open https://www.youtube.com") == 2 )) && free'
  hear "free Open the door"; paused "Open the door."; sleep 0.6; over "Never mind."; check "nothing for what is no app" 1 '(( $(dry "open") == 5 ))'; types "/quit"; within 6 'gone $WINDOW'
)
offers_part() (   # "Resume" and "Retry" in the bubble. A click there sends "/resume NUMBER", as lib/button.swift does
  open_window offers; offered() { [[ -s $RUN/$1 && "$(<"$RUN/$1")" == <->$'\t'* ]] || [[ -s $RUN/$1 && "$(<"$RUN/$1")" == <-> ]]; }
  number() { cut -f 1 "$RUN/$1"; }; again() { grep -c "That button was from before" "$D/out"; }
  types "all the steps"; check "after a pause, the bubble offers to go on" 8 'shows "Paused to save" && free && offered resume && [[ ! -e $RUN/retry ]]'; local n=$(tasks) old=$(number resume)
  says "/resume 123"; check "a click on some other offer does nothing" 4 '(( $(again) == 1 && $(tasks) == n )) && free && offered resume'
  types "effort high"; check "a setting in between leaves the offer" 4 'shows "igh" && free && offered resume'
  says "/resume $(number resume)"; check "a click goes on, exactly like \"continue\"" 6 '[[ $(last_task) == *"Go on with the task now."*"I said yes before the pause"*"continue" ]] && free && [[ ! -e $RUN/resume ]]'
  n=$(tasks); says "/resume $old"; check "the second click of a double one does nothing" 4 '(( $(again) == 2 && $(tasks) == n )) && free'
  types "wait for it"; within 6 '[[ $(last_task) == *"wait for it" ]] && shows "Working on it."'; n=$(tasks); says "/resume $old"; sleep 0.8
  check "an old click never interrupts what is running now" 1 '(( $(tasks) == n )) && ! free && [[ ! -e $RUN/STOP && ! -e $RUN/voice-task ]]'; says "stop"; within 6 free
  sleep 0.6; types "one that needs permission"; within 6 '[[ -s $RUN/question ]]'; says "/resume $old"; sleep 0.6; check "nor does it answer a question" 1 '[[ -s $RUN/question && ! -s $D/replies ]]'; says "no"; within 6 free
  types "all the steps"; within 8 'offered resume && free'; sleep 0.4; says "stop"; check "\"stop\" takes the offer away, and the bubble no longer says that something is paused" 4 '[[ ! -e $RUN/resume && ! -e $RUN/STOP ]] && free'
  types "continue"; check "\"continue\" still works then" 6 '[[ $(last_task) == *"Go on with the task now."*"continue" ]] && free'
  types "all the steps"; within 8 'offered resume && free'; sleep 0.4; halts "Esc held down"; check "so does the emergency stop" 4 '[[ ! -e $RUN/resume && ! -e $RUN/STOP ]] && free'
  sleep 0.6; types "all the steps"; within 8 'offered resume && free'; sleep 0.4; halts "you switched hands-free mode off"; sleep 0.5; check "but not switching the microphone off" 1 'offered resume'
  types "/new"; check "a new conversation has nothing to go on with" 4 '[[ ! -e $RUN/resume && ! -e $RUN/STOP ]] && free'

  types "tell me something offline"; check "without internet, and before anything was done, it offers to try again" 8 'shows "No connection to Claude" && free && offered retry && [[ "$(<"$RUN/retry")" == *$'"'\\t'"'"No connection to Claude"$'"'\\t'"'"Check the internet." ]]'
  n=$(tasks); says "/retry $old"; check "a click on some other offer does nothing here, either" 4 '(( $(again) == 3 && $(tasks) == n )) && free && offered retry'
  old=$(number retry); says "/retry $old"; check "a click gives the same task again, word for word" 6 '(( $(tasks) == n + 1 )) && [[ $(last_task) == *"tell me something offline" ]]'
  check "still no internet: it offers that again, with another number" 8 'free && offered retry && [[ $(number retry) != $old ]]'
  : > "$D/online"; n=$(tasks); says "/retry $(number retry)"; check "with internet, it is done, and nothing more is offered" 8 '(( $(tasks) == n + 1 )) && free && [[ ! -e $RUN/retry && ! -e $RUN/resume ]]'; rm "$D/online"
  types "once more offline"; within 8 'free && offered retry'; old=$(number retry); types "hello"; check "another task takes its place" 6 '[[ $(last_task) == *hello ]] && free && [[ ! -e $RUN/retry ]]'
  n=$(tasks); says "/retry $old"; check "and then the old click does nothing" 4 '(( $(again) == 4 && $(tasks) == n )) && free'
  types "once more offline"; within 8 'free && offered retry'; sleep 0.4; says "stop"; check "\"stop\" takes it away" 4 '[[ ! -e $RUN/retry ]] && free'
  sleep 0.6; types "send it and get cut off"; check "if something had been done before, it is never offered" 6 '[[ $(last_task) == *"cut off" ]] && free && sleep 0.4 && [[ ! -e $RUN/retry ]] && (( $(grep -c "No connection to Claude" "$D/out") >= 5 ))'
  exec 3>&-; within 6 'gone $WINDOW'
  OFFHAND_RETRY_FOR=1 open_window offers_old; types "say something offline"; within 8 'offered retry'; check "after a while, the offer ends by itself" 6 '[[ ! -e $RUN/retry ]] && free'
  types "all the steps"; within 8 'offered resume && free'; sleep 0.4; : > "$D/no-net"; says "/resume $(number resume)"; check "if \"Resume\" finds no internet, it can be tried again" 8 'free && offered retry && [[ $(last_task) == *"Go on with the task now."*continue ]]'
  rm "$D/no-net"; : > "$D/tasks"; says "/retry $(number retry)"; check "and then it still goes on after the pause" 8 '[[ $(last_task) == *"Go on with the task now."*continue ]] && free && [[ ! -e $RUN/retry && ! -e $RUN/resume ]]'
  exec 3>&-; within 6 'gone $WINDOW'
)

setups_part() (   # "set up for calc". The tools are in dry-run mode and only write down what they would open.
  mkdir -p "$T/apps3/Notes.app" "$T/apps3/Mail.app" "$T/setups/home/Documents/School/Calc 3"; export OFFHAND_APPS=$T/apps3 OFFHAND_TEST_APPS=1 HOME="$T/setups/home"; INSTANT=1 open_window setups; local F="$D/state/setups"
  dry() { grep -o "DRY .*" "$RUN/actions.log" 2>/dev/null; }; opened() { local n=$(dry | wc -l); print $(( n )); }
  says "Set up for calc."; check "one that doesn't exist yet: it says how to make it" 4 'shows "There is no setup called \"calc\" yet" && free && (( $(tasks) == 0 && $(opened) == 0 ))'
  says "When I say set up for calc, open Notes, Google Docs and my Calc 3 folder."; check "you teach it with one sentence, and nothing opens yet" 4 '[[ $(wc -l < "$F") -eq 3 ]] && shows "Saved \"calc\": Notes, docs.google.com, Documents/School/Calc 3" && (( $(tasks) == 0 && $(opened) == 0 ))'
  check "it isn't kept as a rule for the AI" 1 '[[ ! -s $D/state/rules ]]'
  says "Set up for my calc class."; check "then it opens everything, in that order, without the AI" 8 '[[ "$(dry)" == "DRY open app Notes"$'"'\\n'"'"DRY open https://docs.google.com"$'"'\\n'"'"DRY open the file Documents/School/Calc 3" ]] && shows "Set up for calc: Notes, docs.google.com, Documents/School/Calc 3." && free && (( $(tasks) == 0 ))'
  says "Add Mail and Canvas to my calc setup"; check "adding to it, and it says what it doesn't know" 4 'grep -qx "calc.app.Mail" "$F" && shows "I don'"'"'t know what to open for: Canvas" && (( $(wc -l < "$F") == 4 ))'
  types "/setup calc + canvas.example.edu/Course?id=5"; check "an address can be typed" 4 'grep -qF "https://canvas.example.edu/Course?id=5" "$F" && (( $(wc -l < "$F") == 5 ))'
  types "/setup lab = Mail"; types "/setup"; check "/setup shows them all" 4 'shows "📌 lab: Mail" && shows "canvas.example.edu/Course?id=5"'
  print "no app Mail" > "$D/state/apps"; n=$(opened); says "Set up for lab"; check "a locked app stays locked, and it says that it didn't open" 6 'shows "This didn'"'"'t open: Mail" && free && (( $(opened) == n ))'; : > "$D/state/apps"
  n=$(opened); says "Set up for calc and play some music."; check "with more in the sentence it is for the AI, which hears what the setup means" 6 '[[ $(last_task) == *"My setup \"calc\" means opening: Notes, "*"Set up for calc and play some music." ]] && free && (( $(opened) == n ))'
  types "When I say goodbye, wave"; check "\"when I say\" something else is a task as before" 6 '[[ $(last_task) == *"When I say goodbye, wave" ]] && free'
  n=$(opened); halts "Esc held down"; says "Set up for calc"; check "a stop just before it wins" 4 'shows "Stopped before it began" && free && (( $(opened) == n ))'
  sleep 0.6; says "Forget my calc setup."; check "forgetting one leaves the others" 4 '[[ "$(<"$F")" == "lab"*"Mail" ]] && shows "Forgot the setup \"calc\""'
  types "wait here"; within 6 'shows "Working on it."'; n=$(tasks); says "Set up for lab"; check "during a task it belongs to that task" 6 '(( $(tasks) == n + 1 )) && [[ $(last_task) == *"Set up for lab" ]]'
)

parts=(just_before limits afresh review instant facts spoken_yes one_at_a_time race fresh fresh_gpt voice_hint locks own_words ahead pausing setups offers settings) expected=217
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
  for log in "$T"/*/{out,tasks,bubble}; do [[ -s $log ]] && { print -r -- "--- ${log#$T/}"; tail -n 25 "$log"; }; done
  exit 1
fi
passed=$(cat "$T"/*.result | grep -c '^ok')
(( passed > 0 && (expected == 0 || passed == expected) )) && print "PASS: $passed checks" || { print "FAIL: $passed checks ran, not $expected"; exit 1; }
