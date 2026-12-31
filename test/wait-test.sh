#!/bin/zsh
# Tests how the AI waits until something on the screen changes (lib/mac-mcp.js), with a made-up screen that changes
# meanwhile: a clock, a blinking cursor and a spinner don't count, a short chat message does. About 35 seconds.
emulate -R zsh
zmodload zsh/datetime
F=${0:A:h:h}
T=$(mktemp -d "${TMPDIR:-/tmp}/offhand wait test.XXXXXX"); T=${T:A}
trap 'kill ${(v)jobstates##*:*:} 2>/dev/null; rm -rf "$T"' EXIT

# movie.js FILE SECONDS PART...  draws the screen into FILE again and again, up to SECONDS
cat > "$T/movie.js" <<'E2'
ObjC.import('Cocoa');
function run(argv) {
  var file = argv[0], end = Date.now() + argv[1] * 1000, t0 = Date.now(), parts = argv.slice(2), n = 0;
  function has(p) { return parts.indexOf(p) >= 0; }
  function box(x, y, w, h, white) { $.NSColor.colorWithDeviceWhiteAlpha(white, 1).set; $.NSRectFill({ origin: { x: x, y: 800 - y - h }, size: { width: w, height: h } }); }
  function words(s, x, y, size) {
    $(s).drawAtPointWithAttributes({ x: x, y: 800 - y - size * 1.2 }, $({ NSFont: $.NSFont.systemFontOfSize(size) }));
  }
  do {
    var t = (Date.now() - t0) / 1000, rep = $.NSBitmapImageRep.alloc.initWithBitmapDataPlanesPixelsWidePixelsHighBitsPerSampleSamplesPerPixelHasAlphaIsPlanarColorSpaceNameBytesPerRowBitsPerPixel(null, 1280, 800, 8, 4, true, false, $.NSDeviceRGBColorSpace, 0, 0);
    $.NSGraphicsContext.setCurrentContext($.NSGraphicsContext.graphicsContextWithBitmapImageRep(rep));
    box(0, 0, 1280, 800, 1); box(0, 0, 1280, 24, 0.85); box(0, 24, 300, 776, 0.93);
    words('Thu 24 Dec  7:0' + (has('clock') ? Math.floor(t) % 10 : 0), 1130, 4, 13);          // the menu bar's clock
    words('Now 19:4' + (has('clock') ? Math.floor(t) % 10 : 0), 40, 700, 22);                // and one in a window
    words('See you at the station at eight, then.', 340, 200, 15);
    if (has('cursor') && Math.floor(t * 2) % 2) box(420, 740, 2, 18, 0);
    if (has('spinner')) for (var i = 0; i < 12; i++) {
      var a = (i / 12) * 2 * Math.PI, light = ((i + Math.floor(t * 12)) % 12) / 12;
      box(800 + 16 * Math.cos(a), 400 + 16 * Math.sin(a), 6, 6, light);
    }
    if (has('message') && t > 3) { box(340, 260, 70, 34, 0.88); words('ok', 360, 266, 15); }
    var out = rep.representationUsingTypeProperties(4, $.NSDictionary.dictionary);
    out.writeToFileAtomically($(file), true);
    delay(0.08);
  } while (Date.now() < end);
}
E2
wait_on() {   # wait_on NAME SECONDS PART...: how the wait ended goes to $T/NAME.reply, the time it took to $T/NAME.time
  local name=$1 most=$2 t; shift 2
  osascript -l JavaScript "$T/movie.js" "$T/$name.png" 0.01 "$@"
  osascript -l JavaScript "$T/movie.js" "$T/$name.png" $(( most + 6 )) "$@" & local movie=$!
  mkfifo "$T/$name.in"; mkdir "$T/$name.tmp"
  OFFHAND_STOP_FILE="$T/$name.stop" OFFHAND_LOG="$T/$name.log" OFFHAND_DRY_RUN=1 OFFHAND_FAKE_SCREEN="$T/$name.png" OFFHAND_MAX_W=1280 OFFHAND_MAX_H=800 TMPDIR="$T/$name.tmp/" \
    osascript -l JavaScript "$F/lib/mac-mcp.js" < "$T/$name.in" > "$T/$name.reply" 2>&1 & local server=$!
  exec 4> "$T/$name.in"
  print -r -- '{"jsonrpc":"2.0","id":1,"method":"tools/call","params":{"name":"screenshot","arguments":{}}}' >&4
  until [[ -s $T/$name.reply ]]; do sleep 0.02; done
  t=$EPOCHREALTIME
  print -r -- '{"jsonrpc":"2.0","id":2,"method":"tools/call","params":{"name":"wait","arguments":{"seconds":'$most',"until_change":true}}}' >&4
  if [[ $name == stop* ]]; then sleep ${STOP_AFTER}; print "Esc held down" > "$T/$name.stop"; t=$EPOCHREALTIME; fi
  until (( $(wc -l < "$T/$name.reply") >= 2 )); do sleep 0.02; (( EPOCHREALTIME - t > most + 8 )) && break; done
  printf '%.2f\n' $(( EPOCHREALTIME - t )) > "$T/$name.time"
  exec 4>&-; kill $movie $server 2>/dev/null; wait $movie $server 2>/dev/null
}
check() { if eval "$2"; then print -r -- "ok    $1 ($took s)"; else print -r -- "FAIL  $1 ($took s): $(sed -n 2p "$T/$3.reply" | cut -c1-260)"; fi; }
says() { sed -n 2p "$T/$1.reply" | grep -q -- "$2"; }

wait_on small 9 clock cursor spinner &
wait_on message 25 clock cursor spinner message &
wait_on still 4 &
wait
STOP_AFTER=2.3 wait_on stop1 25 clock spinner &
STOP_AFTER=0.4 wait_on stop2 25 &
wait
{
  took=$(<"$T/small.time"); check "a clock, a cursor and a spinner don't end the wait; it ends after its 9 seconds" 'says small "nothing but small things" && (( took >= 8.9 && took < 11 ))' small
  took=$(<"$T/message.time"); check "a short message does, although all of those go on" 'says message "The screen changed" && (( took > 1.5 && took < 9 ))' message
  took=$(<"$T/still.time"); check "after a wait in which nothing changed there is no new picture" 'says still "no new one" && ! says still "\"image\"" && (( took < 6 ))' still
  took=$(<"$T/stop1.time"); check "a stop ends the wait at once" 'says stop1 "EMERGENCY STOP" && (( took < 1 ))' stop1
  took=$(<"$T/stop2.time"); check "also right after it has begun" 'says stop2 "EMERGENCY STOP" && (( took < 1 ))' stop2
  [[ -z $(print -l "$T"/*.tmp/*(N)) ]] && print "ok    no files are left behind" || print "FAIL  files are left behind"
} | tee "$T/result"
grep -q "^FAIL" "$T/result" && { print FAIL; exit 1; }
(( $(grep -c "^ok" "$T/result") == 6 )) && print PASS || { print "FAIL: not all checks ran"; exit 1; }
