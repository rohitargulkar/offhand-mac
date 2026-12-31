#!/bin/zsh
# Presses every button in the bubble of the real window, for about nine seconds. The clicks are made up inside the program: your mouse and your keyboard
# aren't used, and no other app loses the keyboard. It doesn't start Offhand or the microphone.
emulate -R zsh
F=${0:A:h:h} tools=/Library/Developer/CommandLineTools
T=$(mktemp -d "${TMPDIR:-/tmp}/offhand-button.XXXXXX") || exit 1; T=${T:A}
trap '[[ $T == */offhand-button.* ]] && rm -rf -- "${T:?}"' EXIT
mkdir "$T/run"; print "20 150" > "$T/button-place"
"$tools/usr/bin/swiftc" -sdk "$tools/SDKs/MacOSX.sdk" -parse-as-library -D CLICKS "$F/lib/button.swift" -o "$T/button" || exit 1
said=$("$T/button" "$T/run" $$); print -r -- "$said"
[[ $said == "Stop: you clicked Stop
Only the wheel, no bubble: STOP is there: false
Done: 7-1 done, then: Checking…
Resume: /resume 71, waiting: 0
Turn Off: talk off
Retry: /retry 72
Stop waiting: /watch stop, waiting: 0
Just this time: yes
Always: always
beside the button: STOP is there: false
took the keyboard: false, came to the front: false" ]] && print PASS || { print FAIL; exit 1; }
