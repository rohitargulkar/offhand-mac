#!/bin/zsh
# Does working in the background work on this Mac? Run it yourself, in Terminal: it needs the permission that Terminal has.
# It opens one small window BEHIND your other windows, clicks, scrolls and types in that, and closes it. It never moves your mouse,
# presses nothing anywhere else, and your own window stays in front. About 15 seconds. Please don't click on the test window.
emulate -R zsh; zmodload zsh/datetime
F=${0:A:h:h} tools=/Library/Developer/CommandLineTools
T=$(mktemp -d "${TMPDIR:-/tmp}/offhand background test.XXXXXX") || exit 1; trap 'kill $app 2>/dev/null; rm -rf "$T"' EXIT; app=""
export OFFHAND_STATE=$T/state; bg() { "$F/lib/background" "$@"; }
print "Preparing, a few seconds ..."
"$F/lib/background" --prepare && "$F/lib/elements" --prepare && $tools/usr/bin/swiftc -sdk $tools/SDKs/MacOSX.sdk -parse-as-library "$F/test/background-fixture.swift" -o "$T/fixture" 2> "$T/errors" || { grep error "$T/errors"; print "FAIL  it can't be compiled"; exit 1; }
[[ $(bg click 1 1 1 1 left 1 0) == *permission* ]] && { print "This window has no permission to control the Mac, so nothing was tried. Run it in the Terminal that you use for Offhand."; exit 2; }
: > "$T/log"; "$T/fixture" "$T/log" & app=$!
for i in {1..50}; do grep -q '^area' "$T/log" && [[ -s $T/log.now ]] && break; sleep 0.1; done
value() { sed -n "s/^$1 //p" "$T/log" | head -1; }
W=$(value window); button=(${=$(value button)}); field=(${=$(value field)}); area=(${=$(value area)})
front() { bg front | tr -dc 0-9; }; mouse() { osascript -l JavaScript -e 'ObjC.import("CoreGraphics"); var p = $.CGEventGetLocation($.CGEventCreate($())); Math.round(p.x) + " " + Math.round(p.y)'; }
within() { for i in {1..20}; do eval "$1" && return 0; sleep 0.1; done; return 1; }
bad=0; check() { if within "$2"; then print -r -- "ok    $1"; else print -r -- "FAIL  $1   [$said]"; bad=1; fi; }
you=$(front) at=$(mouse)
screencapture -x -o -l$W "$T/window.png" 2>/dev/null; check "it can see the window although others are in front" '[[ -s $T/window.png ]]'
said=$(bg click $app $W $button left 1 0); check "a click arrives, exactly once" '(( $(grep -c "^pressed Press me" "$T/log") == 1 ))'
said=$(bg scroll $app $W $area 0 -10); check "scrolling arrives" '(( $(cut -d" " -f1 "$T/log.now") > 0 ))'
said=$("$F/lib/elements" list $app); check "it can read the names there" '[[ $said == *"Press me"* && $said == *Note* ]]'
said=$("$F/lib/elements" press $app AXButton "Press me" $button); check "and press by name" '(( $(grep -c "^pressed Press me" "$T/log") == 2 ))'
"$F/lib/elements" press $app AXTextField Note $field > /dev/null
said=$(print -rn -- "milk & café 👨‍👩‍👧" | bg text $app); check "text arrives, also with an emoji" '[[ "$(<"$T/log.text")" == "milk & café 👨‍👩‍👧" ]]'
check "the window never came to the front" '[[ $(cut -d" " -f2 "$T/log.now") == false && $(front) == $you ]]'
[[ $(mouse) == $at ]] && print "ok    the mouse is where it was" || print "note  the mouse is somewhere else now: that was you, or it doesn't work as it should"
(( bad )) && { print "NOT EVERYTHING WORKS. Please show this to Claude."; exit 1; }; print PASS
