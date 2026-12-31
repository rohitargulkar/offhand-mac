#!/bin/zsh
# Tests how lib/elements.swift lends the clipboard to a text ("elements clipboard"). It uses a clipboard of its own, so yours isn't
# touched, and presses no keys: a small reader stands for the app that takes the text. About 10 seconds.
emulate -R zsh; zmodload zsh/datetime
F=${0:A:h:h}; T=$(mktemp -d "${TMPDIR:-/tmp}/offhand paste test.XXXXXX") || exit 1; trap 'rm -rf "$T"' EXIT
export OFFHAND_STATE=$T/state OFFHAND_PASTEBOARD=offhand-test-$$
"$F/lib/elements" --prepare || { print "FAIL  it doesn't compile"; exit 1; }
cat > "$T/board.js" <<'EOJ'
ObjC.import('AppKit');
function run(a) {
  var b = a[0] === 'mine' ? $.NSPasteboard.generalPasteboard : $.NSPasteboard.pasteboardWithName($(a[1]));
  if (a[0] === 'mine') return Number(b.changeCount);
  if (a[0] === 'types') return ObjC.deepUnwrap(b.types).join(' ');
  if (a[0] === 'end') return b.releaseGlobally;
  if (a[0] === 'copy') { b.clearContents; var i = $.NSPasteboardItem.alloc.init; i.setStringForType($(a[2]), 'public.utf8-plain-text'); i.setStringForType($('{\\rtf1 rich}'), 'public.rtf'); b.writeObjects($([i])); return; }
  if (a[2]) $.NSThread.sleepForTimeInterval(Number(a[2]));
  var s = b.stringForType('public.utf8-plain-text'); return s.isNil() ? '(nothing)' : s.js;
}
EOJ
board() { osascript -l JavaScript "$T/board.js" "$@"; }
n=0 bad=0; check() { (( ++n )); if eval "$2"; then print -r -- "ok    $1"; else print -r -- "FAIL  $1   [${${(e)3:-}[1,200]}]"; bad=1; fi; }
B=$OFFHAND_PASTEBOARD; before=$(board mine)
# lend TEXT WHEN [EARLY]: lends it; the app takes it WHEN seconds after "go" (never: -), somebody else EARLY; sets SAID, GOT, TOOK and AFTER
lend() {
  local text=$1 when=$2 early=${3:-} t0
  board copy $B "what you had copied"; rm -f "$T"/{in,out,got}; mkfifo "$T/in"
  "$F/lib/elements" clipboard < "$T/in" > "$T/out" & local pid=$!; exec 5> "$T/in"
  print -rn -- "$(print -rn -- "$text" | wc -c | tr -d ' ')"$'\n'"$text" >&5
  local i; for i in {1..200}; do [[ -s $T/out ]] && break; sleep 0.02; done
  TYPES=$(board types $B); [[ -n $early ]] && board read $B > /dev/null
  [[ -n ${COPY:-} ]] && board copy $B "copied meanwhile"
  [[ -n ${KILL:-} ]] && kill -$KILL $pid
  [[ $when != - ]] && { board read $B $when > "$T/got" & }
  t0=$EPOCHREALTIME; if [[ -n ${NEVER:-} ]]; then exec 5>&-; else print go >&5; [[ -n ${QUIT:-} ]] && { sleep 0.2; exec 5>&-; }; fi
  wait $pid; exec 5>&-; TOOK=$(( EPOCHREALTIME - t0 )); wait; SAID=${"$(<"$T/out")"##*$'\n'} GOT=$(cat "$T/got" 2>/dev/null); AFTER=$(board read $B)
}
odd=$'He said "hi" & paid $5 for `café`\n👨‍👩‍👧 مرحبا \\n end'
lend "$odd" 0; check "an app takes the text exactly" '[[ $GOT == "$odd" && $SAID == taken ]]' '$SAID: $GOT'
check "then you have your clipboard back at once" '[[ $AFTER == "what you had copied" && $(board types $B) == *rtf* ]] && (( TOOK < 0.6 ))' '$TOOK $AFTER'
check "programs that keep a history are asked to leave it alone" '[[ $TYPES == *TransientType* && $TYPES == *ConcealedType* ]]' '$TYPES'
lend "for a slow app" 0.9; check "a slow app still gets the text, and not what you had copied" '[[ $GOT == "for a slow app" && $SAID == taken && $AFTER == "what you had copied" ]]' '$SAID: $GOT'
lend "nobody wants it" -; check "if no app takes it, it says so after 1.5 seconds" '[[ $SAID == untouched && $AFTER == "what you had copied" ]] && (( TOOK > 1.4 && TOOK < 2 ))' '$SAID $TOOK'
lend "read too early" 0.1 early; check "if somebody has read it too early, it waits a fixed time" '[[ $SAID == unsure && $GOT == "read too early" && $AFTER == "what you had copied" ]]' '$SAID: $GOT $AFTER'
COPY=1 lend "you copy something" -; check "what you copy meanwhile stays, and Offhand hears that its own text isn't there any more" '[[ $AFTER == "copied meanwhile" && $SAID == replaced && "$(<"$T/out")" != *go* ]]' '$SAID $AFTER'
NEVER=1 lend "never pasted" -; check "without a paste, you have it back at once" '[[ $SAID == cancelled && $AFTER == "what you had copied" ]] && (( TOOK < 0.3 ))' '$SAID $TOOK'
QUIT=1 lend "stopped in the middle" -; check "nor does a stop right after the paste" '[[ $AFTER == "what you had copied" ]] && (( TOOK < 0.5 ))' '$SAID $TOOK'
KILL=TERM lend "told to quit" 0; check "being told to quit in the middle doesn't lose your clipboard" '[[ $AFTER == "what you had copied" && $GOT == "told to quit" ]]' '$AFTER: $GOT'
long=${(l:300000::long text :)}; lend "$long" 0; check "300,000 characters arrive, too" '[[ $GOT == "$long" ]]' '${#GOT}'
board end $B > /dev/null; check "your own clipboard was never touched" '[[ $(board mine) == $before ]]'
(( bad )) && { print FAIL; exit 1; }; print "PASS: $n checks"
