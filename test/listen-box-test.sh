#!/bin/zsh
# Checks the listening box (lib/listen.js): all its keys, sending and cancelling, and talking during a task.
#   listen-box-test.sh [LISTEN_JS] [PART...]     all parts, or only these: the names are at the end of this file
# Works at any time: in test mode the box shows nothing, takes no keys and leaves the microphone off. The real calls are
# cut out of the copies that are tested (no-real-mic.zsh), and a version without a test mode is refused.
emulate -R zsh
js=${0:A:h:h}/lib/listen.js
[[ $1 == *.js ]] && { js=${1:A}; shift; }
[[ -r $js ]] || { print -u2 "listen-box-test: there is no file $js"; exit 2; }
wanted=("$@")
T=$(mktemp -d "${TMPDIR:-/tmp}/offhand-box.XXXXXX") || exit 1; T=${T:A}
trap 'rm -rf "$T"' EXIT
source "${0:A:h}/no-real-mic.zsh" || exit 2
export OFFHAND_LISTEN_TEST=1
source_js=$js; js=$T/plain/listen.js   # only disarmed copies are ever started
mkdir "$T/plain" && cp "$source_js" "$js" || exit 2
# Whether some app uses the microphone is made up, too: otherwise the result would depend on what you are doing meanwhile.
grep -q '^function micInUse() {' "$js" || refuse "the stand-in for micInUse no longer fits"
print 'function micInUse() { return exists(ENV.TEST_BOX + "/mic-used"); }' >> "$js"
disarm "$js" || exit 2

# A copy of the box with stand-ins for macOS Dictation, the keyboard focus and mouse clicks, to check that the
# microphone goes on and off when it should. Each file in $D does something once: "stops" ends Dictation,
# "lost" gives the keyboard to another app. As on a real Mac, a start takes a moment (TEST_MIC_LANDS), a stop
# that comes before it is lost, and Dictation starts in whatever has the keyboard when the start arrives, also
# after the listener that asked for it has gone: so $D/dictation holds its state. $D/stuck: it never goes off.
mkdir "$T/mic"; { sed -e 's/return testing || panel.isKeyWindow;/return testKeyboard();/' \
  -e 's/^\( *\)micAt = Date.now() + 80;$/\1micAt = Date.now() + 80; remove(ENV.TEST_BOX + "\/lost"); write(ENV.TEST_BOX + "\/keyboard", String(me));/' \
  -e 's/^\( *\)panel\.orderOut(\$());$/\1panel.orderOut($()); testStep(); remove(ENV.TEST_BOX + "\/keyboard");/' \
  -e 's/\$\.CGEventSourceSecondsSinceLastEventType(0, 1)/(exists(ENV.TEST_BOX + "\/click") ? 0.1 : 999)/' "$source_js"; cat <<'EOJ'
var testDictation = {};
function testKeyboard() { var box = ENV.TEST_BOX; return !exists(box + '/lost') && alive(Number(read(box + '/keyboard'))); }
function testStep(change) { // brings the state up to date, changes it, and returns it
  var file = ENV.TEST_BOX + '/dictation', d = JSON.parse(read(file) || '{"starts":[],"on":0,"end":0,"other":false}'), now = Date.now(), before = JSON.stringify(d);
  var keys = testKeyboard(), lands = Number(ENV.TEST_MIC_LANDS), me = Number($.NSProcessInfo.processInfo.processIdentifier);
  if (d.on && !d.other && !keys && !exists(ENV.TEST_BOX + '/stuck')) { d.on = 0; if (!d.end) log('mic: off, lost the keyboard'); }
  if (d.on && d.other && keys) { d.on = 0; log('mic: off, the box took the keyboard'); }
  if (d.on && !d.other && exists(ENV.TEST_BOX + '/stops')) { remove(ENV.TEST_BOX + '/stops'); d.on = 0; log('mic: off by itself'); }
  if (d.on && d.end && now > d.end) d.on = 0;
  while (d.starts.length && now - d.starts[0] >= lands) {
    d.starts.shift();
    if (d.on) { log('mic: off, a second start changes nothing'); continue; }
    d.on = now; d.end = 0; d.other = !keys; d.pid = me;
    log(keys ? 'mic: on' : 'mic: ON IN ANOTHER APP');
  }
  if (change) change(d, now);
  if (JSON.stringify(d) !== before) write(file, JSON.stringify(d));
  return d;
}
function beginDictation() { log('mic: start'); testStep(function (d, now) { d.starts.push(now); }); }
function endDictation(keepWords) {
  testStep(function (d, now) {
    if (!d.on || d.other || d.end || exists(ENV.TEST_BOX + '/stuck')) return;
    d.end = now + 150; log('mic: off, ' + (keepWords ? 'keeps' : 'drops') + ' the words');
  });
}
function dictationState() { var d = testStep(); return !d.on || d.other ? IDLE : d.end || Date.now() - d.on < 70 ? CHANGING : LISTENING; }
function micInUse() { return testStep().on > 0; }
EOJ
} > "$T/mic/listen.js"
# If one of the stand-ins doesn't fit, nothing is started at all.
fits() { (( $(grep -cF -- "$2" "$T/mic/listen.js") == $1 )) || refuse "a stand-in no longer fits $source_js: $2"; }
fits 1 'function hasKeyboard() { return testKeyboard(); }'
fits 1 'write(ENV.TEST_BOX + "/keyboard", String(me));'
fits 1 '(exists(ENV.TEST_BOX + "/click") ? 0.1 : 999)'
for name in beginDictation endDictation dictationState micInUse; do fits 2 "function $name("; done   # the real one, and after it the stand-in, which counts
grep -qF 'panel.orderOut($()); testStep(); remove(ENV.TEST_BOX + "/keyboard");' "$T/mic/listen.js" || refuse "a stand-in no longer fits $source_js: closing the box"
disarm "$T/mic/listen.js" || exit 2

# A stand-in for lib/ears, which listens in hands-free mode. It "hears" the lines that a test puts into $D/hears,
# and writes down what it is told. $D/deaf: it doesn't react any more.
cat > "$T/ears" <<'EOE'
#!/bin/zsh
zmodload zsh/system; print -r -- "start $*" >> "$TEST_BOX/told"; print ready
while true; do
  sysread -t 0.05 part
  case $? in 0) print -rn -- "$part" >> "$TEST_BOX/told"; [[ $part == *quit* && ! -e $TEST_BOX/deaf ]] && break ;; 5) print "end of input" >> "$TEST_BOX/told"; [[ -e $TEST_BOX/deaf ]] && sleep 20; break ;; esac
  [[ -e $TEST_BOX/hears ]] && mv "$TEST_BOX/hears" "$TEST_BOX/heard" && cat "$TEST_BOX/heard"
done
print closed
EOE
chmod +x "$T/ears"

# And one that is gone the moment it has said that no sound comes, like the real one when the MacBook is closed.
print -r -- $'#!/bin/zsh\nprint ready; sleep 0.4; print "problem\tNo sound comes from the microphone. Check it."; print closed; exit 1' > "$T/ears-gone"; chmod +x "$T/ears-gone"

# A stand-in for lib/voice: it writes down what it should say, and "speaks" for a second, or until it is told to be quiet.
cat > "$T/speaker" <<'EOE'
#!/bin/zsh
zmodload zsh/zselect; until=0; zmodload zsh/datetime; print $'ready\tTest'
while true; do
  if zselect -t 5 -r 0; then read -r l || break; print -r -- "$l" >> "$TEST_BOX/voiced"
    case $l in say*) (( until )) && print ends; print begins; until=$(( EPOCHREALTIME + ${$(<$TEST_BOX/long 2>/dev/null):-1} )) ;; quiet) (( until )) && print ends; until=0 ;; quit) break ;; esac
  fi
  (( until && EPOCHREALTIME > until )) && { print ends; until=0; }
done
EOE
chmod +x "$T/speaker"

seen() { local n=$(grep -cE -- "$1" "$D/log" 2>/dev/null); print ${n:-0}; }   # how often the log says this
told() { grep -qE -- "$1" "$D/told" 2>/dev/null; }
hears() { print -r -- "$1"$'\t'"$2" > "$D/hears.tmp" && mv -f "$D/hears.tmp" "$D/hears"; within 2 '[[ ! -e $D/hears ]]'; sleep ${3:-0.1}; }
within() { local tries_left=$(( $1 * 20 )); while (( tries_left-- > 0 )); do eval "$2" 2>/dev/null && return 0; sleep 0.05; done; return 1; }
check() { if within 3 "$2"; then print -r -- "ok    $1"; else print -r -- "FAIL  $1"; fi; }
do_() { print -r -- "$1" > "$R/word.tmp" && mv -f "$R/word.tmp" "$R/listen.request"; within 2 '[[ ! -e $R/listen.request ]]'; sleep ${2:-0.1}; }
listen() {   # listen RUN_DIR LAUNCHER_PID OWNER_FILE: the only place that starts a listener
  disarmed "$js" || { refuse "$js isn't disarmed"; exit 2; }
  [[ -n $OFFHAND_LISTEN_TEST ]] || { refuse "the test mode is off"; exit 2; }
  exec /usr/bin/osascript -l JavaScript "$js" "$@"
}
box() {   # box NAME [MS]: a listener with its own state folder $D and run folder $R; Dictation takes MS to start
  D=$T/$1 R=$T/$1/run.a; mkdir -p "$R"; sleep 90 & launcher=$!
  TEST_BOX=$D TEST_MIC_LANDS=${2:-100} OFFHAND_EARS=$ears listen "$R" $launcher "$D/listener" > /dev/null 2> "$D/log" &
  within 5 '(( $(seen ready) ))' || print "FAIL  $1: the listener didn't start"
}
leave() { kill $launcher 2>/dev/null; check "$1: the listener leaves when Offhand does, and cleans up" '! pgrep -f "listen.js.* $R " > /dev/null && [[ ! -e $D/listener && ! -e $D/listening ]]'; }

hold_part() (
  box hold
  do_ hold; check "holding the keys opens the box, and the AI's tools are told to wait" '(( $(seen "opened \(hold\)") == 1 )) && [[ -s $D/listening ]]'
  do_ "say open the  calculator" 0.3; check "the launcher can read your words while the box is open" '[[ "$(<"$R/speaking")" == "box open the calculator" ]]'; do_ "let go"
  check "letting go sends the words" '[[ "$(<"$R/voice-task")" == "open the calculator" ]]'
  sleep 0.4; check "the AI's tools wait until Offhand has picked the words up" '[[ -e $D/listening ]]'
  rm -f "$R/voice-task"; check "and then go on" '[[ ! -e $D/listening ]]'
  do_ hold 0.5; do_ "say never mind this" 0.2; do_ esc; do_ "let go" 0.3
  check "Esc cancels, and letting go afterwards sends nothing" '(( $(seen "^[^ ]+ cancelled") == 1 )) && [[ ! -e $R/voice-task && ! -e $D/listening ]]'
  do_ hold 0.5; do_ "let go"; check "letting go without a word says so" '(( $(seen "note: .*catch anything") == 1 )) && [[ ! -e $R/voice-task ]]'
  leave hold
)
mic_part() (
  box mic
  do_ "tap mic" 0.4; check "a short tap on 🎤 only says to hold it" '(( $(seen "note: .*Keep holding the key") == 1 && $(seen opened) == 0 ))'
  do_ "hold mic"; check "holding 🎤 opens the box" '(( $(seen "opened \(hold\)") == 1 ))'
  do_ flicker 0.3; check "it stays open if the key looks up for a moment" '(( $(seen "sent|cancelled|nothing") == 0 ))'
  do_ "say turn it up" 0.3; do_ "let go"; check "letting go of 🎤 sends the words" '[[ "$(<"$R/voice-task")" == "turn it up" ]]'
  rm -f "$R/voice-task"; do_ shortcut 0.6; do_ "let go" 0.2
  check "a normal shortcut with Cmd and right Shift doesn't open it" '(( $(seen opened) == 1 ))'
  print $launcher > "$R/busy"; do_ shortcut; check "during a task, keys that the AI presses don't keep you from talking" '(( $(seen "opened \(hold\) during a task") == 1 ))'
  do_ esc; do_ "let go"; rm -f "$R/busy"
  leave mic
)
listening() { within 4 '(( $(seen "listening after") == '$1' ))' || print "FAIL  it never listened ($1)"; }
mic_off() { check "$1" '(( $(seen "mic: start") > 0 && $(seen "mic: start") == $(seen "mic: off") && $(seen "ANOTHER APP") == 0 ))'; }
dictation_hold_part() (
  js=$T/mic/listen.js; box dictation_hold
  do_ hold 0; within 2 '(( $(seen opened) == 1 ))'; sleep 0.15; do_ "let go"
  check "letting go before it listens cancels, and says to keep holding" '(( $(seen "cancelled: let go before") == 1 && $(seen "note: .*both keys") == 1 ))'
  do_ hold; listening 1; do_ "say open the calendar" 0.2; do_ "let go"
  check "it listens while you hold, and sends when you let go" '[[ "$(<"$R/voice-task")" == "open the calendar" ]] && (( $(seen "mic: off, keeps") == 1 ))'
  rm -f "$R/voice-task"; do_ hold; listening 2; do_ "say one two" 0.2; on=$(seen "mic: start"); : > "$D/stops"
  check "if Dictation stops while you hold, it starts again" '(( $(seen "mic: start") == on + 1 ))'
  do_ "let go"; check "and what you said before that is still sent" '[[ "$(<"$R/voice-task")" == "one two" ]]'
  rm -f "$R/voice-task"; do_ hold; listening 3; kill $launcher
  check "if Offhand closes while you talk, the box closes" '(( $(seen "cancelled: Offhand closed") == 1 )) && [[ ! -e $D/listening && ! -e $D/listener ]]'
  mic_off "the microphone is off after each of these"
)
dictation_press_part() (
  js=$T/mic/listen.js; box dictation_press
  do_ press; do_ release; listening 1; do_ "say wait for me" 0.2; : > "$D/stops"; within 3 '(( $(seen "stopped by itself") == 1 ))'; sleep 0.4
  check "after Cmd+Comma, a microphone that stopped stays off" '(( $(seen "mic: start") == 1 ))'
  do_ press; check "and your words are still sent" '[[ "$(<"$R/voice-task")" == "wait for me" ]]'
  do_ release; rm -f "$R/voice-task"; do_ press; do_ release; listening 2; do_ "say something else" 0.2; do_ esc
  check "Esc while it listens drops the words" '(( $(seen "mic: off, drops") == 1 && $(seen "^[^ ]+ cancelled") == 1 )) && [[ ! -e $R/voice-task ]]'
  mic_off "the microphone is off after each of these"
  leave dictation_press
)
dictation_slow_part() (   # the first start after a few minutes without Dictation takes much longer
  js=$T/mic/listen.js; box dictation_slow 800
  do_ hold 0; within 2 '(( $(seen "mic: start") == 1 ))'; do_ "let go"
  check "letting go before a slow microphone is on still switches it off" '(( $(seen "cancelled: let go before") == 1 && $(seen "mic: off, drops") == 1 ))'
  do_ press 0; do_ release 0; within 2 '(( $(seen "mic: start") == 2 ))'; do_ esc
  check "so does Esc" '(( $(seen "^[^ ]+ cancelled") == 2 && $(seen "mic: off, drops") == 2 ))'
  do_ press 0; do_ release 0; within 2 '(( $(seen "mic: start") == 3 ))'; : > "$D/click"; : > "$D/lost"
  check "and clicking into another app" '(( $(seen "cancelled: the keyboard") == 1 && $(seen "mic: off, drops") == 3 ))'
  mic_off "it never comes on in another app"
  leave dictation_slow
)
dictation_focus_part() (   # another window takes the keyboard
  js=$T/mic/listen.js; box dictation_focus
  : > "$D/lost"; do_ hold; listening 1; check "it waits for the keyboard before it starts the microphone" '(( $(seen "ANOTHER APP") == 0 ))'
  do_ "say remind me" 0.2; : > "$D/lost"; within 2 '(( $(seen "took the keyboard back") == 1 ))'; listening 1; sleep 0.8; do_ "say at noon" 0.2; do_ "let go"
  check "while you hold, it takes the keyboard back and keeps your words" '[[ "$(<"$R/voice-task")" == "remind meat noon" ]]'
  rm -f "$R/voice-task"; do_ press; do_ release; listening 2; do_ "say find the file" 0.8; : > "$D/lost"
  check "after Cmd+Comma it closes, says so, and sends nothing" '(( $(seen "note: Not sent: another window") == 1 )) && [[ ! -e $R/voice-task && ! -e $D/listening ]]'
  rm -f "$D/lost"; do_ press; do_ release; listening 3; do_ "say write to Anna" 0.2; : > "$D/stops"; within 3 '(( $(seen "stopped by itself") == 1 ))'
  do_ "hold mic" 1; do_ "say about lunch" 0.2; do_ "let go"
  check "holding the keys when it has paused switches it on again" '[[ "$(<"$R/voice-task")" == "write to Annaabout lunch" ]]'
  mic_off "the microphone is off after each of these"
  leave dictation_focus
)
on() { rm -f "$D/told"; do_ "$1" 0.2; do_ release; within 3 'told "^start"'; sleep 0.8; }   # switches hands-free mode on
off() { check "$1" '(( $(seen "the microphone is off") == '$2' ))'; }   # has it gone off, this many times by now?
hands_free_part() (
  ears=$T/ears; box hands_free
  do_ press; check "Cmd+Comma switches hands-free conversation on, without the box" '(( $(seen "hands-free: listening") == 1 && $(seen opened) == 0 )) && told "^start --pause 1.5 --level 5$" && (( $(seen "sign: .*Listening") == 1 ))'
  do_ release; hears words "open the calc"; check "the sign shows the words as you speak" '(( $(seen "sign: .*“open the calc”") == 1 )) && [[ ! -e $R/voice-task ]]'
  check "the launcher can read them already" '[[ "$(<"$R/speaking")" == "free open the calc" ]]'
  hears early "Open the calculator."; check "half a pause lets the AI think about them, but sends nothing" '[[ "$(<"$R/early")" == "Open the calculator." && ! -e $R/voice-task ]]'
  hears words "open the calculator and"; check "going on takes that back" '[[ ! -e $R/early ]]'; hears early "Open the calculator."
  hears prompt "Open the calculator."; check "a pause sends them, and the AI's tools aren't held up" '[[ "$(<"$R/voice-task")" == "Open the calculator." && ! -e $D/listening ]]'
  rm -f "$R/voice-task"; print $launcher > "$R/busy"; check "during a task the sign says that the AI is thinking" 'told "^working on$" && (( $(seen "sign: .*Thinking") >= 1 ))'
  check "and no longer once they are sent" '[[ ! -e $R/speaking && ! -e $R/early ]]'; hears words "something else"; check "nor during a task" '(( $(seen "sign: .*something else") == 1 )) && [[ ! -e $R/speaking ]]'
  print "2026-01-01T00:00:00Z DO  click at (1, 2)" >> "$R/actions.log"; check "and when it acts" '(( $(seen "sign: .*Acting") >= 1 ))'
  hears prompt "Add two and three."; hears prompt "Then read it to me." 0.4
  check "what you say during a task waits for the end of it" '[[ ! -e $R/voice-task ]] && (( $(seen "sign: .*next: “Add two and three. Then read it to me.”") >= 1 ))'
  rm -f "$R/busy"; check "and is the next prompt then" '[[ "$(<"$R/voice-task")" == "Add two and three. Then read it to me." ]] && told "^working off$"'
  rm -f "$R/voice-task"; print $launcher > "$R/busy"; within 2 '(( $(grep -c "working on" "$D/told") == 2 ))'
  hears prompt "And open Mail."; hears stop "stop"; check "\"stop\" stops the task at once" '[[ "$(<"$R/voice-task")" == stop ]]'
  rm -f "$R/voice-task" "$R/busy"; sleep 0.4; check "and drops what was waiting" '[[ ! -e $R/voice-task ]]'
  print $launcher > "$R/busy"; print '2026-01-01T00:00:00Z ASK Delete "report.pdf"?\nIt cannot be undone.' >> "$R/actions.log"
  check "when the AI asks something, the sign says so" '(( $(seen "sign: .*asking you") >= 1 ))'
  hears prompt "Yes."; rm -f "$R/busy"; sleep 0.4; check "a voice never answers a question in hands-free mode" '[[ ! -e $R/voice-task ]] && (( $(seen "not sent, a question is open") == 1 ))'
  hears sound on; check "while sound is playing, the sign says how to begin" '(( $(seen "sign: .*begin with “Offhand”") >= 1 ))'
  check "the noise filter is at 5 bars" 'told "^start --pause .* --level 5$"'
  print 7 > "$D/noise"; check "another noise level counts at once" 'told "^level 7$"'
  hears dropped "too quiet: 3 of 15 bars, and 7 are needed"; check "what is too quiet isn't sent, and the log says why" '(( $(seen "hands-free: not sent, too quiet: 3 of 15 bars") == 1 )) && [[ ! -e $R/voice-task ]]'
  print 3.5 > "$D/pause"; check "a new pause length counts at once" 'told "^pause 3.5$"'
  rm -f "$R/voice-task" "$R/STOP"; print $launcher > "$R/busy"; print "2026-01-01T00:00:09Z DO  click" >> "$R/actions.log"; : > "$R/takes-words"; sleep 0.3; hears prompt "Add two and three."; hears prompt "Then read it to me."; sleep 0.4
  check "if the task can take words, they go there at once" '[[ "$(<"$R/words")" == "Add two and three."* && ! -e $R/voice-task ]]'; rm -f "$R/words"
  print -r -- $'check\t\nCan I run it?' > "$R/question"; hears prompt "Not into the task."; sleep 0.4; check "but while it asks you something, your words are the answer" '[[ ! -e $R/words && "$(<"$R/voice-task")" == "Not into the task." ]]'; rm -f "$R/question" "$R/voice-task" "$R/takes-words"
  leave hands_free; check "the microphone goes off when Offhand does" 'told "^(quit|end of input)$" && ! pgrep -P 1 -f "${T#/private}/ears" > /dev/null'
)
voice_part() (   # it says its answers, and never takes its own voice for yours
  ears=$T/ears; export OFFHAND_SPEAKER=$T/speaker; box voice; voiced() { grep -qxF -- "$1" "$D/voiced" 2>/dev/null; }; times_() { local n=$(grep -cxF -- "$1" "$D/voiced" 2>/dev/null); print ${n:-0}; }
  aloud() { print -r -- "$1"$'\n'"$2" > "$R/a.tmp"; mv -f "$R/a.tmp" "$R/aloud"; }; quiet() { within 3 '[[ $(tail -n 1 "$R/voice-events") == ends ]]'; sleep 0.15; }; asks_() { print -r -- "$1" > "$R/q.tmp"; mv -f "$R/q.tmp" "$R/question"; }
  aloud answer "Not heard."; sleep 0.4; check "without hands-free mode it says nothing" '[[ ! -e $R/aloud && ! -e $D/voiced ]]'
  on press; aloud answer "I opened “Otter” in Chrome 🦦. See https://www.wikipedia.org/wiki/Otter for more."; check "it says the answer, in plain words" 'voiced "say I opened Otter in Chrome . See wikipedia.org for more."'
  check "the ears know that it speaks, and which program that is" 'told "^speaking on" && told "^ignore [0-9]+"'; quiet; check "and when it has finished" 'told "^speaking off"'
  print 4 > "$D/long"; aloud answer "The capital of France is Paris, and it is lovely there."; within 2 'voiced "say The capital of France is Paris, and it is lovely there."'; sleep 0.2
  hears how 9 0.05; hears words "france is paris and it" 0.2; check "its own words don't show up as yours" '(( $(seen "sign: .*france is paris") == 0 )) && ! voiced quiet'
  hears prompt "France is Paris and it is lovely." 0.3; check "and aren't sent" '[[ ! -e $R/voice-task ]] && (( $(seen "not sent, its own voice") == 1 ))'
  hears how 9 0.05; hears words "open the news" 0.2; check "when you talk, it stops talking" 'voiced quiet'; hears prompt "Open the news." 0.3; check "and does what you say" '[[ "$(<"$R/voice-task")" == "Open the news." ]] && voiced sound'; rm -f "$R/voice-task"
  aloud answer "One two three four five."; sleep 0.3; n=$(times_ quiet); hears stop "Stop." 0.3; check "\"stop\" silences it, and nothing else" '(( $(times_ quiet) > n )) && [[ ! -e $R/voice-task && -s $R/halted ]]'
  aloud answer "Six seven eight nine ten."; sleep 0.3; n=$(times_ quiet); do_ "hold esc" 0.3; do_ "let go of esc"; check "so does Esc" '(( $(times_ quiet) > n ))'
  quiet; print $launcher > "$R/busy"; sleep 0.2; asks_ $'check\tthis\nCan I send it to Kim?'; check "it asks its questions aloud" 'voiced "say Can I send it to Kim?"'
  n=$(times_ quiet); hears prompt "Yes." 0.3; check "a yes is the answer, also while it still asks" '[[ "$(<"$R/voice-task")" == Yes. ]] && (( $(times_ quiet) > n ))'; rm -f "$R/voice-task" "$R/question" "$R/busy"; quiet
  print off > "$D/speaks"; aloud answer "Nobody hears this."; asks_ $'check\tthis\nCan I?'; sleep 0.4; check "/speak off: it only shows what it says" '! voiced "say Nobody hears this." && ! voiced "say Can I?"'
  aloud read "The whole story."; check "but what you want read out is read out" 'voiced "say The whole story."'; rm -f "$D/speaks" "$R/question"
  aloud answer "Done."; sleep 0.3; check "and the answer doesn't talk over it" '! voiced "say Done."'; n=$(times_ quiet); do_ press; sleep 0.4; check "switching the microphone off doesn't end that, either" '(( $(times_ quiet) == n ))'
  quiet; on press; hears sound on 0.3; aloud answer "Not over a film."; sleep 0.4; check "while a film plays, it only shows the answer" '! voiced "say Not over a film."'; hears sound off 0.2
  hears sound on 0.3; aloud tell "The download is done."; check "what you have waited for rings and is said, also over a film" 'voiced bell && voiced "say The download is done."'; hears sound off 0.2; quiet
  print off > "$D/speaks"; aloud tell "Claude is finished."; sleep 0.4; check "/speak off: then it only rings" '(( $(times_ bell) == 2 )) && ! voiced "say Claude is finished."'; rm -f "$D/speaks"
  aloud answer "$(printf 'This is sentence number %d of a long answer. ' {1..30})"; sleep 0.4; check "a long answer is cut at the end of a sentence" 'l=$(tail -n 1 "$D/voiced"); (( ${#l} < 420 )) && [[ $l == *"of a long answer." ]]'
  within 2 'pgrep -f "${T#/private}/speaker" > /dev/null' || print "FAIL  there is no voice to end"; pkill -f "${T#/private}/speaker"; sleep 0.4; check "if the voice ends by itself, everything else goes on" '(( $(seen "voice: ended by itself") == 1 ))'; hears how 9 0.05; hears prompt "Open the mail." 0.3; check "and it still listens" '[[ "$(<"$R/voice-task")" == "Open the mail." ]]'; rm -f "$R/voice-task"
  aloud read "Once more."; sleep 1.5; aloud read "Once more."; within 3 '(( $(times_ "say Once more.") == 1 ))' || print "FAIL  it didn't come back"; leave voice; check "its voice leaves with it" '! pgrep -f "${T#/private}/speaker" > /dev/null'
)
new_window_part() (   # Offhand restarts by itself. On 27 December 2026, the first two sentences after that weren't for it, it thought
  ears=$T/ears; export OFFHAND_CONVERSATION=8; box new_window; print 4 > "$D/noise"; says_() { hears how "$1" 0.05; hears prompt "$2" 0.25; }; sent() { [[ -s $R/voice-task && "$(<"$R/voice-task")" == "$1" ]]; }
  on press; says_ 8 "The first one."; rm -f "$R/voice-task"; leave new_window
  box new_window; on "talk on"; says_ 8 "And the second one."; check "a new window goes on with the conversation" 'sent "And the second one."'; rm -f "$R/voice-task"; leave new_window
  sleep 8; box new_window; on "talk on"; says_ 8 "And the third one."; check "but not when it is long over" '[[ ! -e $R/voice-task ]]'; leave new_window
)
meant_part() (   # 26 December 2026: 96 of 237 sentences were the TV or somebody else in the room, and all of them went to the AI
  ears=$T/ears; export OFFHAND_CONVERSATION=3; box meant; print 4 > "$D/noise"
  says_() { hears how "$1" 0.05; hears prompt "$2" 0.25; }; sent() { [[ -s $R/voice-task && "$(<"$R/voice-task")" == "$1" ]]; }; took() { rm -f "$R/voice-task"; }
  on press; says_ 3 "And then he said it was cold."; check "in a conversation, quiet talk in the room is left out" '[[ ! -e $R/voice-task ]] && (( $(seen "sign: .*Was that for me") == 0 ))'
  says_ 8 "The other one, not that."; check "but what you say yourself counts, whatever it is" 'sent "The other one, not that."'; took
  sleep 3.2; hears how 8; hears words "and then we went home" 0.2; check "after the conversation, talk doesn't even show up" '(( $(seen "sign: .*went home") == 0 )) && [[ ! -e $R/speaking ]]'
  says_ 8 "And then we went home."; check "it is left out, and if it was as loud as you, the sign says how to be heard" '[[ ! -e $R/voice-task ]] && (( $(seen "sign: .*Was that for me. Say it again") == 1 ))'
  says_ 8 "And then we went home."; check "said again, it counts" 'sent "And then we went home."'; took
  sleep 3.2; hears how 8; hears words "open the news" 0.2; check "a request shows at once" '(( $(seen "sign: .*open the news") == 1 ))'
  says_ 8 "Open the news."; check "and counts" 'sent "Open the news."'; took
  sleep 3.2; says_ 3 "Open the door."; check "not from far away, though" '[[ ! -e $R/voice-task ]]'
  says_ "3 named" "The blue one."; check "with the name, everything counts" 'sent "The blue one."'; took
  sleep 3.2; says_ 8 "Ask him why he didn't come."; check "\"ask him\" is for somebody else" '[[ ! -e $R/voice-task ]]'
  says_ 4 "Hello?"; check "\"Hello?\" is answered at once, without the AI" '[[ ! -e $R/voice-task ]] && (( $(seen "sign: .*I’m listening") == 1 ))'
  says_ 8 "So, the second one."; check "and begins a conversation" 'sent "So, the second one."'; took
  refuses() { print $launcher > "$R/busy"; sleep 0.3; : > "$R/not-for-me"; rm -f "$R/busy"; sleep 0.3; }
  refuses; says_ 8 "And so on."; check "if the AI says that it wasn't for it, it may be wrong: you can go on" 'sent "And so on." && [[ ! -e $R/not-for-me ]]'; took
  refuses; says_ 8 "And so forth."; check "the second time in a row, the conversation is over" '[[ ! -e $R/voice-task && ! -e $R/not-for-me ]]'
  print $launcher > "$R/busy"; print -r -- $'check\tthis'$'\n'"Can I?" > "$R/question"; sleep 0.3; says_ 3 "Bagel."; check "a word from the room is no answer to a question" '[[ ! -e $R/voice-task ]]'
  says_ 3 "Yes, do it."; check "nor is a quiet yes: it could be the TV. The sign asks whether that was you" '[[ ! -e $R/voice-task ]] && (( $(seen "sign: .*Was that you. Say it again, or click") == 1 ))'
  says_ 3 "Yes."; check "said again, it counts" 'sent "Yes."'; took; says_ 8 "Yes, do it."; check "and at once if it is about as loud as you" 'sent "Yes, do it."'; took
  sleep 0.2; says_ 3 "Always."; says_ 3 "Always."; check "but a quiet \"always\" never allows anything for good" '[[ ! -e $R/voice-task ]]'; says_ "3 named" "Always."; check "with the name it does" 'sent "Always."'; took
  print name > "$D/listens"; says_ 12 "Yes."; says_ 12 "Yes."; check "with /listen name, no yes counts without it, however loud" '[[ ! -e $R/voice-task ]] && (( $(seen "sign: .*Begin your answer with") >= 1 ))'; says_ "4 named" "Yes."; check "and with it, it does" 'sent "Yes."'; took
  hears stop "Stop." 0.3; check "\"stop\" always counts" '[[ -s $R/halted && "$(<"$R/voice-task")" == stop ]]'; took; rm -f "$R/question" "$R/busy" "$R/STOP" "$D/listens"; sleep 0.3
  says_ 8 "Open the mail."; took; print name > "$D/listens"; hears how 9 0.05; hears words "open youtube and" 0.3; within 2 '(( $(seen "sign: .*open youtube and") ))'; check "what isn't meant for it is on the sign, but opens nothing early" '[[ ! -e $R/speaking ]] && (( $(seen "sign: .*open youtube and") >= 1 ))'
  hears how "9 named" 0.05; hears words "open youtube and look" 0.3; check "with the name, it may" '[[ "$(<"$R/speaking")" == "free open youtube and look" ]]'; hears how 9 0.05; hears words "" 0.1; rm -f "$D/listens"
  print always > "$D/listens"; sleep 3.2; says_ 1 "Blah blah."; check "/listen always: everything counts" 'sent "Blah blah."'; took
  print name > "$D/listens"; says_ 12 "Open the news."; check "/listen name: only with the name" '[[ ! -e $R/voice-task ]]'; says_ "5 named" "Open the news."; check "and then it does" 'sent "Open the news."'; took; rm -f "$D/listens"
  print "12 12 11 12 13 12 12 11 12" > "$D/loudness"; sleep 3.2; says_ 7 "Open the mail."; check "it knows how loud you usually are" '[[ ! -e $R/voice-task ]]'; says_ 10 "Open the calendar."; check "so you still get through" 'sent "Open the calendar."'; took
  print $launcher > "$R/busy"; sleep 0.3; rm -f "$R/busy"; check "and learns it from what was for it" '[[ $(<"$D/loudness") == *" 12 10" ]]'
  print "9 9 9 9 9 9 9 9 9" > "$D/loudness"; sleep 6.2; says_ 7 "And the third one."; check "a short sentence that is about as loud as you counts, also after the conversation" 'sent "And the third one."'; took
  refuses; refuses; says_ 9 "He was there all day."; check "but not while people are talking: then the AI has just said no twice" '[[ ! -e $R/voice-task ]]'
  sleep 2.2; says_ 6 "He came home."; check "nor if it is less loud than you" '[[ ! -e $R/voice-task ]]'; says_ 9 "$(printf 'and then he said %.0s' {1..8})"; check "nor a long talk" '[[ ! -e $R/voice-task ]]'
  says_ 9 "Is it cold there?"; check "a question that is about as loud as you counts" 'sent "Is it cold there?"'; took; rm -f "$D/loudness"
  leave meant
)
ears_gone_part() (   # 27 December 2026: whenever the MacBook was closed, the listener died without a word, because it wrote to ears that had just ended
  export OFFHAND_LID=$T/lid2; print closed > "$OFFHAND_LID"; ears=$T/ears-gone; local n m i   # it happens by chance, about once in ten times, so: often
  box pipe; do_ "pipe?"; check "the listener ignores the signal that ended it" '(( $(seen "PIPE is ignored: true") == 1 ))'; leave pipe
  for n in 1 2 3; do for m in 1 2 3 4; do ( box gone$n$m; me=$(pgrep -f "listen.js.* $R " | head -1)
    for i in 1 2 3 4; do do_ "talk on"; within 4 '(( $(seen "hands-free: off, the MacBook is closed") == '$i' )) || ! kill -0 '$me; within 3 '(( $(seen "hands-free: the microphone is off") == '$i' )) || ! kill -0 '$me; done
    kill -0 $me 2>/dev/null && (( $(seen "hands-free: off, the MacBook is closed") == 4 )) && print alive >> "$T/alive"; kill $launcher 2>/dev/null ) & done; wait; done
  check "ears that are gone the moment they say that there is no sound never take the listener along" '(( $(grep -c alive "$T/alive") == 12 ))'
)
lid_part() (   # a closed MacBook has no microphone (26 December 2026: "this is what happened")
  ears=$T/ears; export OFFHAND_LID=$T/lid.lid; box lid; print closed > "$T/lid.lid"
  on press; hears problem "No sound comes from the microphone. Check it."; within 3 '(( $(seen "hands-free: the microphone is off") == 1 ))'; check "without sound, and with the MacBook closed, it goes off" '(( $(seen "hands-free: the microphone is off") == 1 ))'
  sleep 4; check "it stays off as long as the MacBook is closed" '(( $(seen "hands-free: on") == 1 ))'; print open > "$T/lid.lid"; check "and comes back when you open it" 'sleep 1; (( $(seen "hands-free: on") == 2 ))'
  print closed > "$T/lid.lid"; hears problem "No sound comes from the microphone. Check it."; within 3 '(( $(seen "hands-free: the microphone is off") == 2 ))'; check "closed again" '(( $(seen "hands-free: the microphone is off") == 2 ))'; do_ "talk off" 0.3; print open > "$T/lid.lid"; sleep 4; check "but not if you have switched it off meanwhile" '(( $(seen "hands-free: on") == 2 ))'
  leave lid
)
hands_free_off_part() (
  ears=$T/ears; box hands_free_off
  on "tap mic"; do_ "hold mic" 0.3; check "you can still hold a key to talk, and it isn't heard twice" '(( $(seen "opened \(hold\)") == 1 )) && told "^mute on$"'
  do_ "say turn it up" 0.2; do_ "let go"; check "afterwards it listens again" '[[ "$(<"$R/voice-task")" == "turn it up" ]] && told "^mute off$"'
  rm -f "$R/voice-task"; do_ press; do_ release; off "Cmd+Comma switches the microphone off" 1; check "and says so" 'told "^quit$" && (( $(seen "sign: .*microphone is off") == 1 )) && [[ ! -e $R/STOP && ! -e $R/ears ]]'
  on press; print $launcher > "$R/busy"; hears prompt "And then this."; do_ press; do_ release; off "during a task too" 2
  check "and that stops the task, with nothing left to do" '[[ "$(<"$R/STOP")" == *"hands-free mode off" ]] && rm -f "$R/busy" "$R/STOP" && sleep 0.4 && [[ ! -e $R/voice-task ]]'
  on press; print $launcher > "$R/busy"; print 'you said "stop"' > "$R/STOP"; sleep 0.5; check "after a spoken stop it goes on listening" '(( $(seen "the microphone is off") == 2 ))'
  rm -f "$R/STOP"; sleep 0.3; print "mouse moved to the top-left corner" > "$R/STOP"; off "the emergency stop switches the microphone off as well" 3
  rm -f "$R/busy"; on press; check "an old stop doesn't matter when you switch it on again" '(( $(seen "hands-free: on") == 4 && $(seen "the microphone is off") == 3 ))'
  : > "$D/deaf"; do_ press; do_ release; off "it is ended by force if it doesn't react" 4; rm -f "$D/deaf"
  on press; hears problem "The microphone isn't allowed."; check "a problem is shown, and switches it off" '(( $(seen "sign: .*isn.t allowed") == 1 && $(seen "the microphone is off") == 5 ))'
  do_ press; do_ release; check "from then on, Cmd+Comma opens the box" '(( $(seen "opened \(press\)") == 1 ))'
  do_ esc; leave hands_free_off
)
question_part() (   # hands-free, while Offhand waits with a question: your next words are the answer
  ears=$T/ears; box question; on press; print $launcher > "$R/busy"; print -r -- "2026-01-01T00:00:00Z ASK x" > "$R/actions.log"
  printf 'check\tsending in Mail\nCan I click “Send”?\n' > "$R/question"; sleep 0.3; check "the sign says that you can just say it" '(( $(seen "sign: .*asking you something. Just say it") >= 1 ))'
  hears prompt "Yes." 0.3; check "a spoken answer arrives at once, although a task is running" '[[ "$(<"$R/voice-task")" == "Yes." ]] && (( $(seen "hands-free: an answer of 4") == 1 ))'; rm -f "$R/voice-task"
  printf 'careful\t\nCan I click “Pay”?\n' > "$R/question"; sleep 0.3; hears prompt "Yes." 0.4; check "but not about money: that could be anybody in the room" '[[ ! -e $R/voice-task ]] && (( $(seen "not sent, a question is open") == 1 && $(seen "sign: .*hold your talk key") >= 1 ))'
  do_ hold 0.3; do_ "say yes" 0.2; do_ "let go" 0.3; check "with the talk key it is certain that it was you" '[[ "$(<"$R/voice-task")" == yes ]]'; rm -f "$R/voice-task" "$R/question" "$R/busy"
  leave question
)
stop_listening_part() (   # finding 13 of the review of 26 December 2026: "Stop Listening" in the button's menu
  ears=$T/ears; box stop_listening
  do_ hold 0.3; do_ "say do not send this" 0.2; do_ "talk off" 0.3; check "while you hold a key to talk: it ends that, and sends nothing" '(( $(seen "^[^ ]+ cancelled: Stop Listening") == 1 )) && [[ ! -e $R/voice-task && ! -e $D/listening ]]'
  do_ "let go" 0.3; check "and doesn't switch hands-free mode on" '(( $(seen "hands-free: on") == 0 )) && [[ ! -e $R/voice-task ]]'
  do_ "talk off" 0; do_ "talk off" 0.3; check "nor if nothing listens, however often" '(( $(seen "hands-free: on") == 0 && $(seen "opened") == 1 ))'
  do_ "talk on" 0.3; check "\"Listen Hands-Free\" switches it on" '(( $(seen "hands-free: on") == 1 ))'; do_ "talk on" 0.3; check "only once" '(( $(seen "hands-free: on") == 1 && $(seen "hands-free: off") == 0 ))'
  do_ "talk off" 0; do_ "talk off" 0; do_ "talk off" 0.5; check "three times off, also while it is still going off, leaves it off" '(( $(seen "hands-free: on") == 1 && $(seen "the microphone is off") == 1 )) && ! pgrep -P 1 -f "${T#/private}/ears" > /dev/null'
  do_ "talk on" 0; do_ "talk off" 0.8; check "off right after on: it goes off as well" '(( $(seen "hands-free: on") == 2 && $(seen "the microphone is off") == 2 ))'
  leave stop_listening
)
hands_free_stop_part() (   # the emergency stop while no task runs, or when one is just about to start
  ears=$T/ears; box hands_free_stop
  corner="pointer 1 $(( $(/usr/bin/osascript -l JavaScript -e 'ObjC.import("Cocoa"); Number($.NSScreen.screens.objectAtIndex(0).frame.size.height)') - 1 ))"
  do_ "$corner"; on press; check "a pointer that is still in the corner doesn't count" '(( $(seen "sign: .*Listening") == 1 && $(seen "hands-free: off") == 0 ))'
  do_ "pointer 300 300" 0.2; hears prompt "Open Mail." 0; do_ "$corner" 0; print $launcher > "$R/busy"
  check "moving it there drops what you have just said" '[[ ! -e $R/voice-task ]] && (( $(seen "hands-free: heard 10") == 1 ))'
  check "stops the task if that was just about to start" '[[ "$(<"$R/STOP")" == "mouse moved to the top-left corner" ]]'
  off "and switches the microphone off" 1; rm -f "$R/busy" "$R/STOP"; do_ "pointer 300 300"
  sleep 1.1; do_ "$corner"; check "the emergency stop also counts when hands-free mode is off" '[[ "$(<"$R/halted")" == <->" mouse moved to the top-left corner" ]]'
  sleep 0.3; print $launcher > "$R/busy"; sleep 0.3; check "but a task that you type after a stop isn't stopped" '[[ ! -e $R/STOP ]]'
  do_ "pointer 300 300"; do_ "$corner"; check "while one that runs is" '[[ "$(<"$R/STOP")" == "mouse moved to the top-left corner" ]]'
  rm -f "$R/busy" "$R/STOP"; do_ "pointer 300 300"
  on press; do_ "hold esc" 0; do_ "let go of esc" 0.5; check "a short press of Esc doesn't" '(( $(seen "hands-free: off") == 1 ))'
  do_ "hold esc"; off "holding Esc does" 2; do_ "let go of esc"
  on press; mkdir "$D/run.b"; sleep 50 & other=$!; print $other > "$D/run.b/busy"; hears prompt "Open Notes." 0.3
  check "while another Offhand window works on a task, what you say waits" '[[ ! -e $R/voice-task ]] && (( $(seen "sign: .*Another Offhand window is working") == 1 ))'
  kill $other; wait $other 2>/dev/null; check "and is sent when that has ended" '[[ "$(<"$R/voice-task")" == "Open Notes." ]]'
  leave hands_free_stop
)
press_part() (
  box press
  do_ press; do_ release; check "pressing the other shortcut opens the box, and it stays open" '(( $(seen "opened \(press\)") == 1 && $(seen "sent|cancelled|nothing") == 0 ))'
  do_ press 0.05; do_ release; check "a double tap doesn't send" '(( $(seen "sent|cancelled|nothing") == 0 ))'
  do_ "say He said \"hi\" & left" 0.8; do_ press; check "pressing it again sends the words" '[[ "$(<"$R/voice-task")" == "He said \"hi\" & left" ]]'
  do_ release; do_ press; do_ release; do_ "say and wave" 0.8; do_ press
  check "a second message sent before the first is picked up is added to it" '[[ "$(<"$R/voice-task")" == "He said \"hi\" & left and wave" ]]'
  rm -f "$R/voice-task"; do_ release
  do_ typed; do_ "say x" 0.8; do_ typed; check "/voice opens it too, and again sends" '[[ "$(<"$R/voice-task")" == x ]] && (( $(seen "opened \(typed\)") == 1 ))'
  leave press
)
task_part() (
  box task
  print $launcher > "$R/busy"; do_ hold; check "the box opens while its own Offhand works on a task" '(( $(seen "opened \(hold\) during a task") == 1 ))'
  do_ esc; do_ "let go"; check "cancelling lets the task go on" '[[ ! -e $D/listening && ! -e $R/voice-task ]]'
  rm -f "$R/busy"; mkdir "$D/run.b"; sleep 50 & other=$!
  print $other > "$D/run.b/busy"; do_ press; do_ release; check "it stays closed while another Offhand window works" '(( $(seen opened) == 1 && $(seen "note: .*Another") == 1 ))'
  kill $other; wait $other 2>/dev/null; do_ press; do_ release; check "a task file left by an Offhand that is gone doesn't block it, and is removed" '(( $(seen opened) == 2 )) && [[ ! -e $D/run.b/busy ]]'
  do_ esc; print $other > "$D/listening"; check "neither does the note to the AI's tools from a box that is gone" '[[ ! -e $D/listening ]]'
  leave task
)
two_windows_part() (
  ears=$T/ears; box two; first=$launcher A=$R; on press
  R=$D/run.z; mkdir "$R"; sleep 50 & second=$!
  listen "$R" $second "$D/listener" > /dev/null 2> "$D/log2" &
  check "a second window takes the keys" 'grep -q "ready.*right Shift.*right Control.*Cmd+Comma" "$D/log2" && (( $(seen "another Offhand window has the keys") == 1 ))'
  off "hands-free mode in the first one goes off then" 1
  R=$A; do_ typed; check "/voice in the first window gets them back" 'grep -q "another Offhand window has the keys" "$D/log2" && (( $(seen ready) == 2 ))'
  kill $first $second 2>/dev/null; check "both leave" '! pgrep -f "$D/run" > /dev/null'
)

# However late Dictation starts: once the box has closed, the microphone is off, and it never comes on elsewhere.
# after_off N: the box closed N times, each time only once the start it had asked for was on and off again.
after_off() {
  local want=""; repeat $1 want+="mic: start,mic: on,mic: off,cancelled,"
  [[ "$(grep -oE "mic: (start|on$|off)|cancelled" "$D/log" | tr '\n' ,)" == "$want" ]]
}
late() (   # late SECONDS
  local ms=$(( $1 * 1000 )) wait=$(( $1 + 4 )) n=0; js=$T/mic/listen.js; box late_$1 $(( ms ? ms : 1 ))
  closed() { within $wait "after_off $(( ++n ))"; if [[ $? == 0 ]]; then print "ok    $1 s late: $2"; else print "FAIL  $1 s late: $2"; fi; }
  do_ hold 0; within 2 '(( $(seen "mic: start") == 1 ))'; do_ "let go" 0; closed $1 "letting go early closes the box once the microphone is off"
  do_ press 0; do_ release 0; within 2 '(( $(seen "mic: start") == 2 ))'; do_ esc 0; closed $1 "so does Esc"
  : > "$D/click"; do_ press 0; do_ release 0; within 2 '(( $(seen "mic: start") == 3 ))'; : > "$D/lost"; closed $1 "clicking elsewhere"; rm -f "$D/click"
  corner="pointer 1 $(( $(/usr/bin/osascript -l JavaScript -e 'ObjC.import("Cocoa"); Number($.NSScreen.screens.objectAtIndex(0).frame.size.height)') - 1 ))"
  print $launcher > "$R/busy"; do_ press 0; do_ release 0; within 2 '(( $(seen "mic: start") == 4 ))'; do_ "$corner" 0
  if within 1 '[[ -s $R/STOP ]]'; then print "ok    $1 s late: the emergency stop stops the task at once"; else print "FAIL  $1 s late: the emergency stop stops the task at once"; fi
  closed $1 "and then closes the box in the same way"; rm -f "$R/busy" "$R/STOP"; do_ "pointer 300 300"
  # a crash just after the start was asked for: the next listener takes over
  do_ press 0; do_ release 0; within 2 '(( $(seen "mic: start") == 5 ))'; pkill -9 -f "listen.js.* $R "; sleep 0.3
  TEST_BOX=$D TEST_MIC_LANDS=$(( ms ? ms : 1 )) listen "$R" $launcher "$D/listener" > /dev/null 2>> "$D/log" &
  within $(( wait + 4 )) '(( $(seen "last listener crashed") == 1 )) && [[ ! -e $D/mic ]]'   # in this order: it takes the file away for a moment before it says so
  if [[ "$(<"$D/dictation")" == '{"starts":[],"on":0,'* ]] && (( $(seen "mic: off") == 5 )); then print "ok    $1 s late: after a crash, the next listener switches it off"; else print "FAIL  $1 s late: after a crash, the next listener switches it off"; fi
  sleep 0.5; do_ press 0; do_ release 0; within 2 '(( $(seen "mic: start") == 6 ))'; kill $launcher
  within $wait '! pgrep -f "listen.js.* $R " > /dev/null'
  if (( $(seen "mic: start") == 6 && $(seen "mic: off") == 6 && $(seen "cancelled: Offhand closed") == 1 )) && [[ ! -e $D/mic && ! -e $D/listener ]]; then print "ok    $1 s late: quitting Offhand waits for it too"; else print "FAIL  $1 s late: quitting Offhand waits for it too"; fi
)
late_0_part() ( late 0 )
late_2_part() ( late 2 )
late_5_part() ( late 5 )
late_10_part() ( late 10 )
no_answer_part() (   # Dictation never starts, or starts after Offhand has given up
  js=$T/mic/listen.js; box no_answer 25000
  do_ hold 0; within 2 '(( $(seen "mic: start") == 1 ))'; do_ "let go"; sleep 5; check "after 5 seconds without an answer, the box is still there" '(( $(seen cancelled) == 0 ))'
  within 20 '(( $(seen cancelled) == 1 ))'; check "in the end it says that it can't tell, not that the microphone is off" '(( $(seen "note: .*can.*t tell if the microphone is off") == 1 ))'
  within 10 '(( $(seen "note: .*microphone is off again") == 1 ))'; check "if it comes on after that, it is switched off, and the box says so" '[[ "$(<"$D/dictation")" == *"\"on\":0,"* ]] && (( $(seen "box took the keyboard") == 1 && $(seen "note: .*off again") == 1 ))'
  within 25 '[[ ! -e $D/mic ]]'; leave no_answer
)
stuck_part() (   # Dictation doesn't react to "off"
  js=$T/mic/listen.js; box stuck; : > "$D/stuck"
  do_ hold; listening 1; do_ "say pay the bill" 0.2; do_ "let go"
  within 14 '(( $(seen cancelled) == 1 ))'; check "if the microphone can't be switched off, it says so and sends nothing" '(( $(seen "note: .*may still be on.*weren.*t sent") == 1 )) && [[ ! -e $R/voice-task ]]'
  check "it never says that it is off" '(( $(seen "Dictation ended|microphone is off") == 0 ))'
  rm -f "$D/stuck"; check "it keeps trying, and says when it has worked" '(( $(seen "^[^ ]+ mic: off") == 1 && $(seen "note: .*microphone is off again") == 1 ))'
  leave stuck
)

unclear_part() (   # words that hands-free mode couldn't make out
  js=$T/mic/listen.js; ears=$T/ears; box unclear; do_ press; do_ release; within 3 '(( $(seen "hands-free: listening") == 1 ))'
  hears words "mumble mumble"; hears dropped "too unclear"; check "if it didn't catch what you said, the sign says so" '(( $(seen "sign: .*I didn.*t catch that. Please say it again") == 1 )) && [[ ! -e $R/voice-task ]]'
  hears words "open the"; check "it goes away as soon as you speak again" '[[ $(grep "sign: " "$D/log" | tail -n 1) == *"“open the”"* ]]'
  hears dropped "only a filler word"; sleep 0.3; check "for the other reasons it says nothing new" '(( $(seen "sign: .*I didn.*t catch") == 1 )) && [[ $(grep "sign: " "$D/log" | tail -n 1) == *Listening* ]]'
  leave unclear
)

fresh_part() (   # a long job gets a fresh start: that is no stop, but a real one may follow
  ears=$T/ears; box fresh; do_ press; do_ release; within 3 '(( $(seen "hands-free: listening") == 1 ))'
  print $launcher > "$R/busy"; hears prompt "And then read the news."; print "getting a fresh start" > "$R/STOP"; sleep 0.5
  check "the microphone stays on while a long job gets its fresh start" '(( $(seen "the microphone is off") == 0 ))'
  print "Ctrl+C" > "$R/STOP"; check "a stop during that switches it off" '(( $(seen "the microphone is off") == 1 ))'
  rm -f "$R/STOP" "$R/busy"; sleep 0.6; check "and what was waiting isn't sent" '[[ ! -e $R/voice-task ]]'
  leave fresh
)

beside_part() (   # with the round button there, that shows your words, and the box stays hidden
  box beside; print "$launcher 1 2 3 4" > "$R/button"
  do_ hold 0.3; do_ "say open the calendar" 0.3
  check "while you hold the keys, your words are what the button shows" '(( $(seen "sign: .*“open the calendar”") >= 1 )) && [[ "$(<"$R/sign")" == *"“open the calendar”"* ]]'
  do_ "let go"; check "and they are sent as before" '[[ "$(<"$R/voice-task")" == "open the calendar" && ! -e $R/sign ]]'
  rm -f "$R/voice-task"; do_ hold 0.5; do_ "let go"; check "its notes are in the button, too, and not in the box" '(( $(seen "sign: .*catch anything") == 1 && $(seen "note: ") == 0 ))'
  leave beside
)

in_use_part() (   # another app, such as a call, uses the microphone when hands-free mode ends
  ears=$T/ears; box in_use; do_ press; do_ release; within 3 '(( $(seen "hands-free: listening") == 1 ))'; sleep 0.6
  : > "$D/mic-used"; do_ press; do_ release
  check "if another app still uses the microphone, it doesn't say that the microphone is off" '(( $(seen "sign: .*Hands-free mode is off") == 1 && $(seen "sign: .*microphone is off") == 0 ))'
  leave in_use
)

parts=(hold mic dictation_hold dictation_press dictation_slow dictation_focus hands_free voice meant new_window lid ears_gone hands_free_off question stop_listening hands_free_stop press task two_windows unclear in_use fresh beside) expected=241
slow_parts=(late_0 late_2 late_5 late_10 no_answer stuck)   # one after the other, these would take minutes
for part in $wanted; do (( ${parts[(Ie)$part]} || ${slow_parts[(Ie)$part]} )) || { print -u2 "listen-box-test: there is no part $part. There are: $parts $slow_parts"; exit 2; }; done
(( $#wanted )) && { parts=(${parts:*wanted}) slow_parts=(${slow_parts:*wanted}) expected=0; }
for part in $parts; do ${part}_part > "$T/$part.result" 2>&1 & done; wait
for part in $slow_parts; do ${part}_part > "$T/$part.result" 2>&1 & done; wait
parts+=($slow_parts); setopt null_glob
for part in $parts; do print -r -- "[$part]"; cat "$T/$part.result"; done
if grep -q '^FAIL' "$T"/*.result; then for log in "$T"/*/log "$T"/two/log2(N); do print -r -- "--- ${log#$T/}"; cat "$log"; done; print FAIL; exit 1; fi
passed=$(cat "$T"/*.result | grep -c '^ok')
(( passed && ! expected )) && { print "PASS, only: $parts"; exit; }
(( passed == expected )) && print PASS || { print "FAIL: $passed of $expected checks ran"; exit 1; }
