#!/bin/zsh
# Shows every state of the hand and the bubble on your screen, one after another, above Offhand's own button. For looking only: nothing here reaches Offhand,
# the AI or the microphone. If you click something, this says what it would have done.
#   button-demo.sh [light|dark] [SECONDS]     as the Mac is set, and 2.5 seconds for each state. Ctrl+C ends it.
emulate -R zsh
F=${0:A:h:h} tools=/Library/Developer/CommandLineTools
[[ $1 == (light|dark) ]] && { export OFFHAND_LOOK=$1; shift; }
each=${1:-2.5}
T=$(mktemp -d "${TMPDIR:-/tmp}/offhand-button.XXXXXX") || exit 1; T=${T:A}
trap '[[ $T == */offhand-button.* ]] && rm -rf -- "${T:?}"' EXIT
trap 'exit 130' INT TERM HUP
R=$T/run; mkdir "$R"; print "20 150" > "$T/button-place"
print "One moment …"
"$tools/usr/bin/swiftc" -sdk "$tools/SDKs/MacOSX.sdk" -parse-as-library -O -D DEMO "$F/lib/button.swift" -o "$T/button" || exit 1
OFFHAND_BUTTON_RECORDABLE=1 "$T/button" "$R" $$ &!
sleep 1; id=0
state() {   # state "what it is" FILE TEXT ...
  print -r -- "$1"; shift
  local name text said="" all=" $* "
  for name in busy phase sign said question hold mark marked STOP halted hands-free resume retry voice-task listen.request; do rm -f -- "${R:?}/$name"; done
  for name text in "$@"; do print -r -- "${text//ID/$(( ++id ))}" > "$R/$name.new" && mv -f "$R/$name.new" "$R/$name"; done
  integer left=$(( each * 10 ))
  while (( left-- > 0 )); do
    sleep 0.1; said=""
    for name in STOP voice-task listen.request marked; do [[ -s $R/$name && $all != *" $name "* ]] && said+=" ${$(<"$R/$name")//$'\n'/ }"; done
    [[ -n $said ]] && { print -r -- "   you clicked:$said"; sleep 0.8; break; }
  done
  return 0
}
hears='🎤 Listening  ·  ⌘, turns it off' may='Can I run “ls” in Terminal?'
state "Ready"
state "Listening" sign "$hears" hands-free on
state "Your words while you speak" sign '🎤 “open the calculator and add twelve”' hands-free on
state "Thinking" busy 1 phase thinking
state "Working" busy 1 phase working
state "Working, with a note" busy 1 phase working said "Opening Safari"
state "It needs your permission" busy 1 phase working question $'check\tnormal commands in Terminal\n'$may
state "It asks this every time" busy 1 phase working question $'careful\t\n'$may
state "You use the mouse" busy 1 phase working hold mouse
state "It shows you a step, and waits" busy 1 phase showing mark '{"id":"ID","shape":"circle","x":400,"y":300,"w":140,"h":40,"text":"Select the ticket","wait":true}'
state "What you say next" busy 1 phase thinking sign '💭 Thinking  ·  next: “Then read the news.”'
state "Stopping" busy 1 phase working STOP 'you said "stop"'
state "Stopped by voice, and still listening" said '■ Stopped: you said "stop"' sign "$hears" hands-free on
state "Stopped, and the microphone is off" sign '■ Stopped. The microphone is off too.' said '■ Stopped: you clicked Stop'
state "Why it has paused" STOP "paused after 40 steps" resume ID said '⏸ Paused to save your AI usage. This task has taken 40 steps. Say “continue” to go on.'
state "Paused" STOP "paused after 40 steps" resume ID
state "No internet, before anything was done" retry $'ID\tNo connection to Claude\tCheck the internet.'
state "No internet in the middle, it keeps trying" busy 1 phase thinking said '⚠️ No connection to Claude. Is the internet on? Offhand keeps trying.'
state "Something about the microphone" sign '⚠️ Hands-free mode stopped working. The microphone is off.'
state "An answer" said 'I opened YouTube, and the first jazz video is playing.'
state "A long answer" said '(2/4) In 1783, Louis-Sébastien Lenormand demonstrated a parachute by jumping from a tower in France. He wanted to help people escape from burning buildings.'
state "Ready again"
