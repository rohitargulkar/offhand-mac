#!/bin/zsh
# Which sentences count as one of Offhand's own commands. Starts nothing.
F=${0:A:h:h}; source "$F/lib/choice.zsh"; source "$F/lib/commands.zsh"; bad=0
hears() { local got=no; command_words "$1" && got=$COMMAND; [[ $got == $2 ]] && print "ok    \"$1\" -> $2" || { print "FAIL  \"$1\" -> $got, not $2"; bad=1; }; }
hears "Set noise 4." "noise 4"; hears "set noise four" "noise 4"; hears "Offhand, set the noise to 12, please." "noise 12"; hears "Set noise for" "noise 4"
hears "noise level seven" "noise 7"; hears "noise off" "noise off"; hears "Turn off the noise filter" "noise off"; hears "set noise 40" "noise 40"; hears "set the noise filter to 3" "noise 3"
hears "what's my noise level" noise; hears "Set pause to 3" "pause 3"; hears "set the pause to two seconds" "pause 2"; hears "set pause to one and a half seconds" "pause 1.5"; hears "set pause 2.5" "pause 2.5"
hears "pause" no; hears "pause 3" no; hears "Show usage" usage; hears "turn background mode on" "background on"; hears "turn off hands-free" "hands-free off"
hears "Listen to everything." "listen always"; hears "Only listen to your name." "listen name"; hears "listen as usual" "listen smart"; hears "listen to the new album" no
hears "Talk to me." "speak on"; hears "stop talking to me" "speak off"; hears "Be quiet." "speak off"; hears "voice off" "speak off"; hears "talk to me about otters" no; hears "talk to Claude" no
hears "Stop waiting." "watch stop"; hears "stop watching for the download" "watch stop"; hears "Cancel the reminder." "watch stop"; hears "What are you waiting for?" watch; hears "Are you still watching?" watch; hears "stop watching TV and open Notes" no; hears "wait for the download" no; hears "watch the video" no
hears "start a fresh conversation" /new; hears "switch your brain to ChatGPT" /gpt; hears "use Claude as your brain" /claude
hears "switch to ChatGPT" no; hears "new chat" no; hears "search for noise 4" no; hears "set noise 4 in Logic" no; hears "set a timer for four minutes" no; hears "set limit 500" no; hears "unlock Robinhood" no; hears "always yes" no
# The picture of the screen that goes along with a task: not when the task begins by opening something, and never an old one. A file stands for the screen.
source "$F/lib/words.zsh"; RUN=$(mktemp -d "${TMPDIR:-/tmp}/offhand-look.XXXXXX") || exit 1; trap 'rm -rf -- "${RUN:?}"' EXIT; dry_run=1; print picture > "$RUN/screen"; OFFHAND_LOOK_FROM=$RUN/screen
looks() { local got=no; first_look "$1"; [[ $LOOK == "$RUN/first-look.jpg" && -s $LOOK ]] && got=yes; [[ $got == $2 && ! -e $RUN/first-look.jpg.new ]] && print "ok    a picture with \"$1\": $2" || { print "FAIL  a picture with \"$1\": $got, not $2"; bad=1; }; }
STATE=$RUN; looks "what does this say" no                                    # off at first
: > "$STATE/looks-first"; looks "what does this say" yes; rm -f "$STATE/looks-first"   # after /look on
OFFHAND_FIRST_LOOK=1
looks "what does this say" yes; looks "click the blue button" yes; looks "go to canvas" no; looks "Okay, go to the library." no; looks "go to canvas.example.edu" no; looks "go to the second page and read it" yes; looks "open notes and write hi" no; looks "find me a hotel" no
print old > "$RUN/first-look.jpg.new"; print old > "$RUN/first-look.jpg"; OFFHAND_LOOK_FROM=$RUN/none; looks "what does this say" no; [[ ! -e $RUN/first-look.jpg ]] && print "ok    if there is no picture this time, the last one isn't taken" || { print "FAIL  the last picture is still there"; bad=1; }
# While you speak, the picture is taken already, and what is there when you pause is used: that saves 0.3 seconds
zmodload zsh/datetime zsh/zselect; OFFHAND_LOOK_FROM=$RUN/screen; now() { print -r -- "$1" > "$RUN/screen"; }; ok() { if eval "$2"; then print "ok    $1"; else print "FAIL  $1"; bad=1; fi; }
now early; print "free what does" > "$RUN/speaking"; look_ahead; wait; now later; first_look "what does this say"; ok "the picture from while you were speaking is used" '[[ $(<"$LOOK") == early && ! -e $RUN/look-ahead.jpg ]]'
first_look "what does this say"; ok "but only once" '[[ $(<"$LOOK") == later ]]'; LOOKS_AT=0; now old; print "free what does this" > "$RUN/speaking"; look_ahead; wait; LOOKS_AT=$(( LOOKS_AT - 2 )); now new; first_look "what does this say"; ok "and not if it is older than 1.5 seconds" '[[ $(<"$LOOK") == new ]]'
rm -f "$RUN/look-ahead.jpg"; LOOKS_AT=0; print "box what does" > "$RUN/speaking"; look_ahead; wait; ok "none while the box is open: it would be in the picture" '[[ ! -e $RUN/look-ahead.jpg ]]'; rm "$RUN/speaking"; look_ahead; wait; ok "and none while nobody speaks" '[[ ! -e $RUN/look-ahead.jpg ]]'
again() { rm -f "$RUN/look-ahead.jpg"; LOOKS_AT=0; print "free $1" > "$RUN/speaking"; look_ahead; wait; [[ -e $RUN/look-ahead.jpg ]]; }
ok "it is taken for new words" 'again "click the"'; ok "but not again while there are no new ones, such as in a pause" '! again "click the"'; ok "nor if you begin with opening something: that needs none" '! again "open notes and"'; ok "with the next words, it is" 'again "click the blue"'
(( bad )) && { print FAIL; exit 1; }; print PASS
