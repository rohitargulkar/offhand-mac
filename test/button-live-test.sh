#!/bin/zsh
# The real button for about eleven seconds: does its field take the keyboard, send, and give the keyboard back?
# This one does show the button, and takes the keyboard for less than a second. It doesn't start Offhand or the microphone.
emulate -R zsh
F=${0:A:h:h} tools=/Library/Developer/CommandLineTools
T=$(mktemp -d "${TMPDIR:-/tmp}/offhand-button.XXXXXX") || exit 1; T=${T:A}
trap '[[ $T == */offhand-button.* ]] && rm -rf -- "$T"' EXIT
mkdir "$T/run"; "$tools/usr/bin/swiftc" -sdk "$tools/SDKs/MacOSX.sdk" -parse-as-library -D PROBE "$F/lib/button.swift" -o "$T/button" || exit 1
sleep 10 & said=$("$T/button" "$T/run" $!); kill $!; print -r -- "$said"
# And does it hold still while texts of all lengths come and go? It is measured 100 times a second, for 9 seconds.
mkdir "$T/run2"; "$tools/usr/bin/swiftc" -sdk "$tools/SDKs/MacOSX.sdk" -parse-as-library -D JITTER "$F/lib/button.swift" -o "$T/jitter" || exit 1
sleep 20 & still=$("$T/jitter" "$T/run2" $!); kill $!; print -r -- "$still"
[[ $still == "places of the button: "<->,<->" ("<->")" ]] || { print "FAIL  the button moves"; exit 1; }
[[ $said == *"keyboard: true, field: true, text: open Notes, tools hold still: true, front stays: true"*"sent: open Notes, closed: true, keyboard back: true, tools go on: true, front stays: true"* ]] && print PASS || { print FAIL; exit 1; }
