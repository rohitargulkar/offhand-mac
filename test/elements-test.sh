#!/bin/zsh
# Tests lib/elements.swift, which reads the names of buttons and presses them, on a window of its own. That window is fully
# see-through, lets the mouse through, and can't take the keyboard. It touches no other app and needs no permission.
# For quitting, it starts two small programs of its own without a window: one quits when it is asked to, and one refuses, like an app with unsaved work.
# Not covered: other apps, and what is at a point of the screen ("at"). That needs the permission. About 10 seconds.
emulate -R zsh
F=${0:A:h:h} tools=/Library/Developer/CommandLineTools
T=$(mktemp -d "${TMPDIR:-/tmp}/offhand elements test.XXXXXX") || exit 1; trap 'rm -rf "$T"' EXIT
OFFHAND_STATE=$T/state "$F/lib/elements" --prepare & p=$!
$tools/usr/bin/swiftc -sdk $tools/SDKs/MacOSX.sdk -parse-as-library -D FIXTURE "$F/lib/elements.swift" "$F/test/elements-fixture.swift" -o "$T/fixture" 2> "$T/errors" || { grep error "$T/errors"; print FAIL; exit 1; }
wait $p
cat > "$T/quits.swift" <<'SWIFT'
import AppKit
final class D: NSObject, NSApplicationDelegate { func applicationShouldTerminate(_ s: NSApplication) -> NSApplication.TerminateReply { CommandLine.arguments.count > 1 ? .terminateCancel : .terminateNow } }
@main struct Main { static func main() { let app = NSApplication.shared, d = D(); app.delegate = d; app.setActivationPolicy(.accessory); DispatchQueue.main.asyncAfter(deadline: .now() + 25) { exit(3) }; print("ready"); fflush(stdout); app.run() } }
SWIFT
$tools/usr/bin/swiftc -sdk $tools/SDKs/MacOSX.sdk -parse-as-library "$T/quits.swift" -o "$T/quits" 2>> "$T/errors" || { cat "$T/errors"; exit 1; }
"$T/quits" > "$T/q1" & q1=$!; "$T/quits" no > "$T/q2" & q2=$!
for i in {1..60}; do [[ -s $T/q1 && -s $T/q2 ]] && break; sleep 0.1; done; sleep 0.3
apps=$("$T"/state/elements-<->-<-> apps); : > "$T/STOP"; stopped=$(OFFHAND_STOP_FILE=$T/STOP "$T"/state/elements-<->-<-> quit $q1); kill -0 $q1 2>/dev/null && alive=yes
quit=$("$T"/state/elements-<->-<-> quit $q1 $q2); kill -0 $q1 2>/dev/null || q1gone=yes; kill -0 $q2 2>/dev/null && q2there=yes; kill -KILL $q2 2>/dev/null; wait $q1 $q2 2>/dev/null
front=$(lsappinfo front); "$T/fixture" text > "$T/words" & r=$!; "$T/fixture" > "$T/out"; wait $r; after=$(lsappinfo front)
line() { sed -n "s/^$1	//p" "$T/out"; }
words() { sed -n "s/^$1	//p" "$T/words"; }
n=0 bad=0
check() { (( ++n )); if eval "$2"; then print -r -- "ok    $1"; else print -r -- "FAIL  $1"; bad=1; fi; }
check "it finds the buttons and fields with their names" '[[ $(line list) == *\"name\":\"Pay\ now\"* && $(line list) == *\"name\":\"Email\"* && $(line list) == *\"window\":\"Checkout\"* ]]'
check "it sees which one is disabled" '[[ $(line list) == *\"enabled\":false,\"h\":<->,\"name\":\"Disabled\"* && $(line disabled) == *disabled* ]]'
check "a password is never read" '[[ $(line list) == *\"secure\":true* && $(<"$T/out") != *hunter2* ]]'
check "it knows what has the keyboard, and the words in the window" '[[ $(line focus) == *\"name\":\"Email\"* && $(line focus) == *Total\ due* ]]'
check "a press arrives exactly once, and is never reported as not done" '[[ $(line hits) == "[\"Search\"]" && $(line press) == *\"done\"* ]]'
check "nothing is pressed after an emergency stop" '[[ $(line stopped) == *stopped* ]]'
check "nothing is pressed if the name or the place is another one" '[[ $(line renamed) == *changed* && $(line moved) == *changed* ]]'
check "it lists the browser tabs, and which one is selected" '[[ $(line tabs) == "{\"selected\":\"Jazz\",\"tabs\":[\"Otters\",\"Jazz\",\"Jazz\",\"Asks\",\"Narrow\",\"Mail\"]}" ]]'
check "it closes exactly the ones that were named, and says which has no button" '[[ $(line close) == "{\"closed\":[\"Otters\",\"Jazz\"],\"left\":[\"Gone\"],\"noButton\":[\"Narrow\"],\"tabs\":[\"Jazz\",\"Asks\",\"Narrow\",\"Mail\"]}" ]]'
check "if one stays open, nothing more is closed" '[[ $(line asks) == "{\"closed\":[],\"left\":[\"Asks\"],\"noButton\":[],\"tabs\":[\"Jazz\",\"Asks\",\"Narrow\",\"Mail\"]}" ]]'
check "and after a stop, none" '[[ $(line tabstop) == *stopped* ]]'
check "it reads the menus without opening them, but never the Apple menu" '[[ $(line menus) == *File* && $(line inmenu) == *New\ Note* && $(line inmenu) != *Save* && $(line apple) == *none* && $(line find) == *\"name\":\"PDF…\"* ]]'
check "it chooses a menu command exactly once, and none that is grey, double, missing or stopped" '[[ $(line chosen) == "[\"New Note\"]" && $(line grey) == *disabled* && $(line twin) == *several* && $(line nothere) == *none* && $(line menustop) == *stopped* ]]'
check "it can tell whether something is playing, and does not press a key for that" '[[ $(OFFHAND_MEDIA_ASK=1 "$T"/state/elements-<->-<-> media pause) == *\"plays\":(true|false)* ]]'
left='# Left chat\nThe answer is 42, as always.\nok\n• milk\n• bread\nMilk\t$3\nBread\t$4\n[Allow once]\n[x] Call Kim\n[field \"Password\"]\n[field \"Reply to Claude\": a draft]\nFar below, out of sight.'
check "it reads one of two chats side by side: whole sentences, lists, tables, buttons with words, and what is out of sight" '[[ $(words left) == "{\"more\":false,\"text\":\"$left\",\"window\":\"Chats\"}" ]]'
check "from the end it is the same text" '[[ -n $(words left) && $(words leftend) == $(words left) ]]'
check "and only as much as was asked for, from either end" '[[ $(words right) == *"\"more\":true,\"text\":\"# Right chat\nLine 1 of the right one."* && $(words right) != *"Line 9 "* && $(words end) == *"Line 400 of the right one.\n[field \\\"Message ChatGPT\\\"]\""* && $(words end) != *"Line 390 "* ]]'
check "the whole window begins with the list on the left" '[[ $(words all) == *"\"text\":\"Old chat\nOlder chat\n# Left chat"* ]]'
check "it reads the window with that frame, and not its title" '[[ $(words plain) == "{\"more\":false,\"text\":\"Only a label\",\"window\":\"Other\"}" ]]'
check "a password is not among the words, either" '[[ $(words all) == *Password* && $(<"$T/words") != *hunter2* ]]'
check "it finds the place to write on each side, and none where there is none" '[[ $(words fieldleft) == *"\"name\":\"Reply to Claude\""*"\"x\":520,"* && $(words fieldright) == *"\"name\":\"Message ChatGPT\""*"\"x\":1100,"* && $(words nofield) == *"\"error\":\"none\""* ]]'
check "it sees that an AI is still at work, by the button to stop it" '[[ $(words end) == *"\"stop\":true"* && $(words left) != *"\"stop\""* ]]'
check "it finds a button by its name on one side, with the words around it" '[[ $(words look) == *"\"around\":\""*"\"name\":\"Allow once\""* && $(words nobutton) == "{\"error\":\"none\"}" ]]'
check "and presses it once, but not if it is somewhere else now" '[[ $(words away) == "{\"error\":\"changed\"}" && $(words push) == *"\"done\""* && $(words pushes) == "0 1" ]]'
check "with \"only\", no other window will do" '[[ $(words nowindow) == "{\"error\":\"no window\"}" && $(words anywindow) == *"\"text\""* ]]'
each=$(print -l "1 1" "2 2" | "$T"/state/elements-<->-<-> each $q2; print "code $pipestatus[2]")
check "for the instant click, it answers line by line, and ends with its input" '[[ $each == ready$'"'"'\n'"'"'"{"*"}"$'"'"'\n'"'"'"{"*"}"$'"'"'\n'"'"'"code 0" ]]'
check "without the permission it reads no other app" '[[ $(line other) == *permission* || $(line other) == *items* ]]'
check "the window stayed invisible, and it never came to the front" '[[ $(line visible) == false && ( $front == $after || "$(lsappinfo info -only name $after)" != *(fixture|quits)* ) ]]'
check "it lists the apps with a place in the Dock, and no others" '[[ $apps == *\"name\":\"Finder\"* && $apps != *$q1* && $apps != *$q2* ]]'
check "an app that is asked to quit does, and one that refuses is said to be still there" '[[ $q1gone == yes && $q2there == yes && $quit == "{\"left\":[$q2]}" ]]'
check "nothing is asked to quit after an emergency stop" '[[ $stopped == *stopped* && $alive == yes ]]'
check "the program is compiled once, and then found again" '[[ -x $(print -r -- "$T"/state/elements-<->-<->) ]] && [[ $(OFFHAND_EARS_TOOLS=$T/none OFFHAND_STATE=$T/state "$F/lib/elements") == *usage* ]]'
check "without a compiler it says so, and asks for nothing" '[[ $(OFFHAND_EARS_TOOLS=$T/none OFFHAND_STATE=$T/new "$F/lib/elements" list 1) == *"no compiler"* ]]'
(( bad )) && { cat "$T/out" "$T/words"; print FAIL; exit 1; }
print "PASS: $n checks"
