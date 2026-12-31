#!/bin/zsh
# Draws Offhand's button into image files, in each of its states, and checks what its clicks do.
#   button-test.sh [IMAGE_FOLDER]     keeps the images there; without it they go away with the test's own folder
# Nothing appears on the screen, and nothing takes the focus. It doesn't start Offhand, its listener or the microphone:
# it compiles the button without the code that shows it, and stops if that code is in the program after all.
emulate -R zsh
F=${0:A:h:h}
T=$(mktemp -d "${TMPDIR:-/tmp}/offhand-button.XXXXXX") || exit 1; T=${T:A}
trap '[[ $T == */offhand-button.* ]] && rm -rf -- "$T"' EXIT
images=${1:-$T/images}; mkdir -p "$images" || exit 1; images=${images:A}
tools=/Library/Developer/CommandLineTools
refuse() { print -u2 -r -- "REFUSED, nothing was run: $1"; exit 2; }

[[ -x $tools/usr/bin/swiftc && -d $tools/SDKs/MacOSX.sdk ]] || refuse "Apple's Command Line Tools are missing"
"$tools/usr/bin/swiftc" -sdk "$tools/SDKs/MacOSX.sdk" -parse-as-library -D RENDER_ONLY "$F/lib/button.swift" -o "$T/button" 2> "$T/errors" || { cat "$T/errors"; refuse "the button doesn't compile"; }
shows='orderFront|makeKeyWindow|makeKeyAndOrder|activateIgnoringOtherApps|startDictation|AVCapture|AVAudioEngine|CGEventPost'
/usr/bin/strings -a "$T/button" > "$T/strings" || refuse "can't look into the program"
grep -q "This build can't show the button" "$T/strings" || refuse "this isn't the build that only draws"
grep -qE "$shows" "$T/strings" && refuse "the program could show a window or listen: $(grep -oE "$shows" "$T/strings" | sort -u | tr '\n' ' ')"

passed=0 failed=0
check() { if eval "$2"; then print -r -- "ok    $1"; (( ++passed )); else print -r -- "FAIL  $1"; (( ++failed )); fi; }
state() { R=$T/state-$1/run; mkdir -p "$R"; }   # state NAME: an empty run folder for the next image
draw() {   # draw NAME [open [TEXT]]: light and dark
  local name=$1; shift
  "$T/button" --render "$images/$name-light.png" "$R" "$@"
  if (( $# > 1 )); then "$T/button" --render "$images/$name-dark.png" "$R" dark "$@"; else "$T/button" --render "$images/$name-dark.png" "$R" "$@" dark; fi
  check "$name: drawn in light and dark" '[[ -s $images/$name-light.png && -s $images/$name-dark.png ]] && ! cmp -s "$images/$name-light.png" "$images/$name-dark.png"'
}
phase() { print 1 > "$R/busy"; print $1 > "$R/phase"; }

state 01-ready; draw 01-ready
state 02-listening; print -r -- '🎤 Listening  ·  ⌘, turns it off' > "$R/sign"; draw 02-listening
state 03-words; print -r -- '🎤 “open the calculator and add twelve”' > "$R/sign"; draw 03-words
state 04-thinking; phase thinking; draw 04-thinking
state 05-working; phase working; draw 05-working
state 06-typing; phase typing; draw 06-typing
state 07-question; phase asking; draw 07-question
state 08-too-quiet; print -r -- '🎤 Too quiet, so ignored (3 of 15, needs 6)' > "$R/sign"; draw 08-too-quiet
state 29-not-for-me; print -r -- '🎤 Not for me? Say “Offhand” first.' > "$R/sign"; draw 29-not-for-me; print -r -- '🎤 “Offhand” first.”' > "$R/sign"; draw 30-its-end; check "a message with a quotation mark in it is shown whole, not only its end" '! cmp -s "$images/29-not-for-me-light.png" "$images/30-its-end-light.png"'; rm -f "$images"/30-*
state 09-field; draw 09-field open; draw 10-text open "Open YouTube and play jazz"
state 11-stop; phase working; draw 11-stop open
state 12-next; phase thinking; print -r -- '💭 Thinking  ·  next: “Then read the news.”' > "$R/sign"; draw 12-next
state 13-stopping; phase working; print 'you said "stop"' > "$R/STOP"; draw 13-stopping
state 14-problem; print -r -- '⚠️ Hands-free mode stopped working. The microphone is off.' > "$R/sign"; draw 14-problem
state 17-answer; print -rn -- '✅ I opened YouTube, and the first jazz video is playing.' > "$R/said"; draw 17-answer
state 18-long; print -rn -- '(2/4) In 1783, Louis-Sébastien Lenormand demonstrated a parachute by jumping from a tower in France. He wanted to help people escape from burning buildings.' > "$R/said"; draw 18-long
state 19-note; phase working; print -rn -- 'Opening Safari' > "$R/said"; draw 19-note
state 20-left; print -rn -- 'The button is near the left edge, so the text goes to the right.' > "$R/said"; draw 20-left right
state 21-top; print -rn -- '(1/2) Near the top edge, a longer answer grows downwards, so that it always stays whole on the screen, wherever the button is.' > "$R/said"; draw 21-top top
check "the images of different states differ, only thinking, working and the start of an answer are all just the wheel" '(( $(cksum "$images"/*-light.png | awk "{print \$1}" | sort -u | wc -l) == 18 )) && cmp -s "$images/04-thinking-light.png" "$images/05-working-light.png" && cmp -s "$images/04-thinking-light.png" "$images/06-typing-light.png"'

state again; print -r -- '🎤 Listening  ·  ⌘, turns it off' > "$R/sign"; draw 15-same; check "a state looks the same every time" 'cmp -s "$images/15-same-light.png" "$images/02-listening-light.png"'
print 1 > "$R/busy"; print 'the user said something new' > "$R/STOP"; draw 16-goes-on; check "what you say during a task doesn't look like a stop" 'cmp -s "$images/16-goes-on-light.png" "$images/04-thinking-light.png"'

state heard; print -rn -- 'The answer' > "$R/said"; print -r -- '🎤 “open the calculator and add twelve”' > "$R/sign"; draw 22-both; check "your own words come before an answer" 'cmp -s "$images/22-both-light.png" "$images/03-words-light.png"'
state onit; phase thinking; print -rn -- '👋 On it… Sol · medium' > "$R/said"; draw 23-onit; check "\"On it\" adds nothing to the bubble" 'cmp -s "$images/23-onit-light.png" "$images/04-thinking-light.png"'
state 24-hold; phase working; print "the user is using the mouse or keyboard" > "$R/hold"; draw 24-hold
state 25-showing; phase showing; draw 25-showing
state 26-can-i; phase working; printf 'check\tevery command with deskdive\nCan I run “deskdive doctor” in Terminal?\n' > "$R/question"; draw 26-can-i; draw 27-other open
printf 'careful\t\nCan I run “deskdive doctor” in Terminal?\n' > "$R/question"; draw 28-every-time; check "without \"Always\" where that isn't possible" '! cmp -s "$images/28-every-time-light.png" "$images/26-can-i-light.png"'
print -r -- '❓ Offhand is asking you something. Just say it' > "$R/sign"; draw 59-just-say-it; check "nothing more under a question that you can simply answer" 'cmp -s "$images/59-just-say-it-light.png" "$images/28-every-time-light.png"'
print -r -- '❓ Was that you? Say it again, or click.' > "$R/sign"; draw 60-was-that-you; check "but why a yes wasn't taken" '! cmp -s "$images/60-was-that-you-light.png" "$images/28-every-time-light.png"'; rm "$R/sign"
rm "$R/busy"; draw 29-over; check "a question of a task that has ended isn't shown" 'cmp -s "$images/29-over-light.png" "$images/01-ready-light.png"'

# The action in the bubble: one at a time, and only what is possible at that moment.
act() { [[ "$("$T/button" --do act "$R")" == $1 ]]; }
heard() { print -r -- '🎤 Listening  ·  ⌘, turns it off' > "$R/sign"; }
state 30-stop; phase thinking; check "while it works: Stop" 'act Stop'
print 'you clicked Stop' > "$R/STOP"; check "but not a second time" 'act none'
state 31-paused; print "paused after 40 steps" > "$R/STOP"; draw 31-paused; check "paused, but there is nothing to go on with: no button" 'act none'
print 17667900001 > "$R/resume"; draw 32-resume; check "paused, and it can go on: Resume" 'act Resume'
print -rn -- '⏸ Paused to save your AI usage. This task has taken 40 steps. Say “continue” to go on.' > "$R/said"; draw 33-why-paused; check "also while it still says why" 'act Resume'
rm "$R/STOP" "$R/said"; draw 34-again; check "after a restart, too" 'act Resume && cmp -s "$images/34-again-light.png" "$images/32-resume-light.png"'
print 1 > "$R/busy"; check "never while something else runs" 'act Stop'
state 35-stopped; print -rn -- '■ Stopped: you clicked Stop' > "$R/said"; draw 35-stopped; check "stopped, and the microphone is off: no button" 'act none'
heard; check "the sign alone isn't enough, it may be Dictation" 'act none'
for word in starting stopping; do print $word > "$R/hands-free"; check "nor while it is $word" 'act none'; done
print on > "$R/hands-free"; draw 36-turn-off; check "stopped, and hands-free mode is on for certain: Turn Off" 'act "Turn Off"'
print -rn -- '■ Stopped.' > "$R/said"; check "also when only an answer was stopped" 'act "Turn Off"'
print -r -- '■ Stopped. The microphone is off too.' > "$R/sign"; rm "$R/hands-free"; draw 37-mic-off; check "stopped, and the microphone with it: it says so" 'act none'
print on > "$R/hands-free"; rm "$R/said"; heard; draw 38-listening; check "listening looks as before, without a button" 'act none && cmp -s "$images/38-listening-light.png" "$images/02-listening-light.png"'
state 39-retry; printf '17667900002\tNo connection to Claude\tCheck the internet.\n' > "$R/retry"; print -rn -- '✖ No connection to Claude. Check the internet, then give the task again.' > "$R/said"; draw 39-retry; check "no internet, and nothing was done: Retry" 'act Retry'
print -r -- '🎤 “never mind”' > "$R/sign"; check "your own words come first" 'act none'
print -r -- '⚠️ Hands-free mode stopped working. The microphone is off.' > "$R/sign"; check "a warning about the microphone comes before that, and has no Retry" 'act none'
rm "$R/retry" "$R/sign"; draw 40-problem; check "any other problem: no button, and never one because of its words" 'act none'
state 41-still-trying; phase thinking; print -rn -- '⚠️ No connection to Claude. Is the internet on? Offhand keeps trying.' > "$R/said"; draw 41-still-trying; check "a problem during a task: Stop" 'act Stop'
state 53-waiting; print "Waiting for the download" > "$R/watching"; draw 53-waiting; check "it watches for something after a task: it says so, with Stop" 'act Stop'
heard; print on > "$R/hands-free"; draw 54-waiting-listening; check "with hands-free mode on, you see both" 'act Stop && ! cmp -s "$images/54-waiting-listening-light.png" "$images/02-listening-light.png"'
print -r -- '🎤 “open the calculator and add twelve”' > "$R/sign"; draw 55-waiting-words; check "your own words come first" 'act none && cmp -s "$images/55-waiting-words-light.png" "$images/03-words-light.png"'
rm "$R/sign" "$R/hands-free"; print -rn -- '✅ I opened YouTube, and the first jazz video is playing.' > "$R/said"; draw 56-waiting-answer; check "and an answer, until you have read it" 'act none && cmp -s "$images/56-waiting-answer-light.png" "$images/17-answer-light.png"'
rm "$R/said"; phase thinking; draw 57-waiting-busy; check "and a task that runs" 'act Stop && cmp -s "$images/57-waiting-busy-light.png" "$images/04-thinking-light.png"'
state 58-bell; print -rn -- '🔔 The download is done: lecture.pdf.' > "$R/said"; draw 58-bell; check "when it has happened, a bell and no button" 'act none'
state 42-done; phase showing; mark='{"id":"17-1","shape":"circle","x":140,"y":121,"w":110,"h":26,"text":"Select the ticket","wait":true}'; print -r -- "$mark" > "$R/mark"; draw 42-done; check "it shows you something and waits: Done" 'act Done'
print -r -- "${mark/true/false}" > "$R/mark"; check "it only shows where something is: no Done" 'act Stop'
print -r -- "$mark" > "$R/mark"; print thinking > "$R/phase"; check "nor when the drawing is an old one" 'act Stop'
state 43-stop-warning; phase working; print 'you clicked Stop' > "$R/STOP"; print -r -- '⚠️ The microphone may still be on. Look for the orange dot.' > "$R/sign"; draw 43-stop-warning; rm "$R/busy" "$R/STOP"; draw 44-warning
check "a stop doesn't hide a warning about the microphone" 'cmp -s "$images/43-stop-warning-light.png" "$images/44-warning-light.png"'
state 45-hold-stop; phase working; print keyboard > "$R/hold"; print 'you clicked Stop' > "$R/STOP"; draw 45-hold-stop; check "nor does a pause for you hide a stop" 'cmp -s "$images/45-hold-stop-light.png" "$images/13-stopping-light.png"'
state 46-wake; print -r -- '🎤 Listening  ·  sound is playing, so begin with “Offhand”' > "$R/sign"; draw 46-wake
state 47-field-listening; heard; draw 47-field-listening open "Find my ticket"
state 48-cjk; phase working; print -rn -- 'この文章は長いテキストを表示するためのテストです。画面の端にあるボタンの位置が変わらないことを確認します。検索結果は次のメッセージでお知らせします。' > "$R/said"; draw 48-cjk
state 49-corner; print -r -- '⚠️ Hands-free mode stopped working, and the microphone may still be on. Look for the orange dot.' > "$R/sign"; draw 49-corner right top; draw 50-low-left right
state 52-contrast; print -r -- '⚠️ Hands-free mode stopped working. The microphone is off.' > "$R/sign"; draw 52-contrast contrast; check "with more contrast, it looks different" '! cmp -s "$images/52-contrast-light.png" "$images/14-problem-light.png"'
state 51-ask-corner; phase working; printf 'check\tevery command with deskdive\nCan I run “deskdive doctor” in Terminal?\n' > "$R/question"; draw 51-ask-corner right top
sketch() {   # sketch NAME JSON: a circle or an arrow over a made-up window
  state $1; print -r -- "$2" > "$R/mark"; "$T/button" --sketch "$images/$1.png" "$R"; "$T/button" --sketch "$images/$1-night.png" "$R" dark
  check "$1: drawn in light and dark" '[[ -s $images/'$1'.png && -s $images/'$1'-night.png ]] && ! cmp -s "$images/'$1'.png" "$images/'$1'-night.png"'
}
sketch m1-circle '{"id":"1","shape":"circle","x":140,"y":121,"w":110,"h":26,"text":"Click Appearance","wait":true}'
sketch m2-arrow '{"id":"2","shape":"arrow","x":478,"y":88,"w":18,"h":18,"text":"This small button switches dark mode on","wait":true}'
sketch m3-low '{"id":"3","shape":"circle","x":300,"y":385,"w":120,"h":30,"text":"Near the bottom, the words go above it","wait":true}'
sketch m4-corner '{"id":"4","shape":"arrow","x":580,"y":20,"w":16,"h":16,"text":"In a corner, the words stay on the screen","wait":true}'
state none; print "no mark" > "$R/mark"; "$T/button" --sketch "$images/m5.png" "$R"; check "a file that isn't a mark draws nothing, and doesn't crash" '[[ -s $images/m5.png ]]'
R=$T/clicks; mkdir "$R"
"$T/button" --do listen "$R"; check "Listen Hands-Free asks the listener to switch it on" '[[ "$(<"$R/listen.request")" == "talk on" ]]'
"$T/button" --do deaf "$R"; check "Stop Listening asks for off, and never for the other one" '[[ "$(<"$R/listen.request")" == "talk off" ]]'
said=$("$T/button" --do send "open Notes" "$R"); check "a typed task goes to Offhand" '[[ $said == sent && "$(<"$R/voice-task")" == "open Notes" ]]'
check "the file says when it was sent" '(( $(/usr/bin/stat -f %m "$R/voice-task") >= $(date +%s) - 3 )) && [[ ! -e $R/voice-task.new ]]'
print "$(( $(date +%s) * 1000 - 50000 )) Esc held down" > "$R/halted"; said=$("$T/button" --do wanted "900 90 20 0" "$R"); check "what still waits in the button from before a stop is dropped, the rest isn't" '[[ $said == "20 0" ]]'; rm -f "$R/halted"
print 7 > "$R/resume"; check "a click on an offer counts while that one is there" '[[ "$("$T/button" --do offer "resume 7" "$R")" == wanted ]]'
print 8 > "$R/resume"; check "but not once there is another one" '[[ "$("$T/button" --do offer "resume 7" "$R")" == over ]]'; rm "$R/resume"; check "or none" '[[ "$("$T/button" --do offer "resume 8" "$R")" == over ]]'
print -r -- "$mark" > "$R/mark"; said=$("$T/button" --do "done" 17-1 "$R"); check "Done tells the AI's tools that this step is done, and nothing about a click" '[[ $said == done && "$(<"$R/marked")" == *"17-1 done "<-> ]] && ! grep -qE " (in|out) " "$R/marked"'
said=$("$T/button" --do "done" 16-9 "$R"); check "but only for the drawing that is there" '[[ $said == "nothing to do" ]] && (( $(grep -c done "$R/marked") == 1 ))'; rm "$R/mark"
said=$("$T/button" --do send "second" "$R"); check "and never replaces words that are still waiting there" '[[ $said == waits && "$(<"$R/voice-task")" == "open Notes" ]]'
"$T/button" --do stop "$R"; check "Stop also drops a task that hasn't begun" '[[ ! -e $R/voice-task && "$(<"$R/halted")" == <->" you clicked Stop" ]]'
check "and leaves nothing behind that would stop the next one" '[[ ! -e $R/STOP ]]'
print 1 > "$R/busy"; "$T/button" --do stop "$R"; check "Stop stops a running task" '[[ "$(<"$R/STOP")" == "you clicked Stop" ]]'
"$T/button" "$R" $$ > "$T/said"; code=$?; check "this build refuses to show the button" '(( code == 3 ))'

if (( failed == 0 && passed == 123 )); then print "PASS: $passed checks"; else print "FAIL: $passed ok, $failed failed, 123 expected"; exit 1; fi
