#!/bin/zsh
# The feed of the screen (lib/screen.swift): reading it, and going on without it. Works at any time: it only looks, and clicks nothing.
# The first part makes up the feed and the screenshots. The second starts the real one for a moment, if this Terminal may see the screen.
emulate -R zsh; HERE=${0:A:h}; LIB=$HERE/../lib
T=$(mktemp -d "${TMPDIR:-/tmp}/offhand-feed.XXXXXX") || exit 1; T=${T:A}; n=0 fail=0
trap 'pkill -f "$T/" 2>/dev/null; rm -rf "$T"' EXIT
{ sed 's/^function run(argv) {/function realRun(argv) {/' "$LIB/mac-mcp.js"; cat <<'EOJ'
function run() {
  var out = [], shots = 0, realExec = exec, F = CFG.screen;
  function check(what, ok) { out.push((ok ? 'ok    ' : 'FAIL  ') + what); }
  function fresh() { feed = null; shots = 0; remove(F); }
  exec = function (path, args) { if (!/screencapture$/.test(path)) return realExec(path, args); shots++; realExec('/bin/cp', [ENV.objectForKey('PICTURE').js, args[args.length - 1]]); return { code: 0, out: '', err: '' }; };
  soon = function () {}; mousePos = function () { return { x: 500, y: 500 }; }; userIsAtIt = keyHeld = function () { return false; };
  // put(GREY, AGE, HALF): a look as lib/screen writes it, AGE seconds old. HALF: it is just being written
  function put(grey, age, half) {
    var b = new Uint8Array(LOOK_FILE), v = new DataView(b.buffer); v.setUint32(0, 7, true); v.setFloat64(8, $.NSProcessInfo.processInfo.systemUptime - (age || 0), true);
    b.fill(9, 16, 16 + 128); b.fill(grey, 16 + 128, 16 + 2560); v.setUint32(16 + 2560, half ? 6 : 7, true);
    var ABC = 'ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789+/', s = '';
    for (var i = 0; i < b.length; i += 3) { var n = b[i] << 16 | (b[i + 1] || 0) << 8 | (b[i + 2] || 0); s += ABC[n >> 18] + ABC[n >> 12 & 63] + (i + 1 < b.length ? ABC[n >> 6 & 63] : '=') + (i + 2 < b.length ? ABC[n & 63] : '='); }
    $.NSData.alloc.initWithBase64EncodedStringOptions($(s), 0).writeToFileAtomically($(F), true);
  }
  put(200); var l = glance(true); check('a look comes from the feed, without a screenshot', l && l.length === 64 * 38 && l.every(function (v) { return v === 200; }) && !shots);
  put(200, 0, true); $.usleep(1); l = glance(true); check('a half-written one is never used', !!l && shots === 1 && feed === false);
  put(90); l = glance(true); check('and after that, it stays with screenshots for this task', shots === 2);
  fresh(); put(90, 5); var t0 = Date.now(); l = glance(true); check('an old one is never used: the feed has stopped', !!l && l[0] !== 90 && shots === 1 && Date.now() - t0 < 1500);
  fresh(); t0 = Date.now(); l = glance(true); check('without a feed, it looks as before', !!l && shots === 1 && Date.now() - t0 < 1000);
  fresh(); put(90); glance(true); t0 = Date.now(); var p = capture(null, 64, 40); check('if no picture comes from it, the AI gets a screenshot', p.length > 100 && shots === 1 && feed === false && Date.now() - t0 < 2000);
  fresh(); put(90); bg = { app: 'x', pid: 1, id: 1, x: 0, y: 0, w: 100, h: 100 }; check('a window in the background never uses it', !feeding()); bg = null;
  CFG.dryRun = true; check('nor does a dry run', !feeding()); CFG.dryRun = false;
  // waiting: the made-up screen changes with the time since the action
  function wait(kind, screen) { var t = Date.now(); feed = F; feedLook = function () { var v = screen(Date.now() - t), a = []; for (var i = 0; i < 64 * 38; i++) a.push(i < 40 ? v : 50); a.feed = true; a.at = { x: 700, y: 700 }; return a; }; lastLook = feedLook(); t = Date.now(); settle(SETTLE[kind]); return Date.now() - t; }
  var ms = wait('click', function (t) { return t < 100 ? 50 : 200; }); check('after a click, it goes on once the screen has changed and is still (' + ms + ' ms)', ms >= 280 && ms < 480);
  ms = wait('click', function (t) { return t < 400 ? 50 + Math.floor(t / 100) * 30 : 200; }); check('not while something still moves (' + ms + ' ms)', ms >= 580 && ms < 800);
  ms = wait('click', function () { return 50; }); check('if nothing happens, it waits as long as before (' + ms + ' ms)', ms >= 880 && ms < 1100);
  ms = wait('click', function (t) { return Math.floor(t / 60) % 2 ? 200 : 50; }); check('and a video doesn\'t hold it up for ever (' + ms + ' ms)', ms >= 1450 && ms < 1750);
  ms = wait('page', function (t) { return t < 300 ? 50 : 200; }); check('a page gets 1.3 seconds at least (' + ms + ' ms)', ms >= 1450 && ms < 1800);
  function plain() { var a = []; for (var i = 0; i < 64 * 38; i++) a.push(50); return a; }
  var a = plain(), b = plain(); a.feed = b.feed = true; a.at = { x: 200, y: 300 }; b.at = { x: 900, y: 500 }; under(a.at).forEach(function (i) { a[i] = 200; }); under(b.at).forEach(function (i) { b[i] = 200; });
  check('a pointer that has moved is no change', under(a.at).length >= 2 && under(b.at).length <= 9 && !changes(a, b).length); b[2000] = 99; check('but anything else is', changes(a, b).length === 1);
  ms = (function () { var t = Date.now(); lastLook = plain(); settle(SETTLE.click); return Date.now() - t; })(); check('a screenshot from before the feed isn\'t compared with it (' + ms + ' ms)', ms >= 880 && ms < 1100);
  feed = false; glance = function () { return plain(); }; lastLook = a; t0 = Date.now(); settle(SETTLE.click); ms = Date.now() - t0; check('nor the other way round, when it has ended (' + ms + ' ms)', ms >= 850 && ms < 1300);
  writeText(CFG.stopFile, 'test'); ms = wait('click', function () { return 50; }); check('a stop ends the waiting (' + ms + ' ms)', ms < 200);
  return out.join('\n');
}
EOJ
} > "$T/t.js"
osascript -l JavaScript "$HERE/make-fake-screen.js" "$T/p.png" > /dev/null; mkdir "$T/run"
PICTURE=$T/p.png OFFHAND_STOP_FILE=$T/run/STOP OFFHAND_SCREEN=$T/run/feed osascript -l JavaScript "$T/t.js" > "$T/out" 2>&1; cat "$T/out"
check() { (( n++ )); if eval "$2"; then print -r -- "ok    $1"; else print -r -- "FAIL  $1"; fail=1; fi; }
within() { local i; for i in {1..$(( $1 * 50 ))}; do eval "$2" && return 0; sleep 0.02; done; return 1; }
grep -q '^FAIL' "$T/out" && fail=1; n=$(grep -c '^ok' "$T/out"); (( n == 18 )) || { print "FAIL  $n of 18 checks ran"; fail=1; }

export OFFHAND_STATE=$T/state
"$LIB/screen" "$T/a" "$T/a.in" < /dev/null; check "it never compiles during a task" '[[ ! -e $T/state && ! -e $T/a ]]'
"$LIB/screen" --prepare; mkfifo "$T/a.in"
( "$LIB/screen" "$T/a" "$T/a.in" < /dev/null & print $! > "$T/pid"; sleep 2.5 ) & within 2 '[[ -s $T/a && $(od -An -tu4 -N4 "$T/a") -gt 0 ]]' && {
  check "the real feed begins" true
  print -r -- $'take\t'"$T/pic"$'\t64\t40' >> "$T/a.in"; check "and gives a picture" 'within 1 "[[ -s \$T/pic && -s \$T/pic.look ]]" && file "$T/pic" | grep -q "JPEG.*64x40"'
  check "only you can read its files" '[[ $(stat -f %Lp "$T/a") == 600 && $(stat -f %Lp "$T/pic") == 600 ]]'
  wait; check "it ends with the program that started it, and leaves nothing" 'within 2 "! kill -0 $(<$T/pid) 2>/dev/null && [[ ! -e \$T/a ]]"'
  "$LIB/screen" "$T/a" "$T/a.in" < /dev/null & p=$!; within 2 '[[ -s $T/a ]]'; kill $p; check "or when it is told to" 'within 2 "! kill -0 $p 2>/dev/null && [[ ! -e \$T/a ]]"'
} || print "      (the real feed was left out: this app may not see the screen)"

# The instant click: the colours of a page, with the pointer and a word on it, and how long it takes from the picture to the file that says so
X=/Library/Developer/CommandLineTools; { sed '/^@main struct Main {/,$d' "$LIB/screen.swift"; cat <<'EOS'
@main struct Try { static func main() {
  func page(_ r: Int, _ g: Int, _ b: Int) -> CVPixelBuffer {
    var p: CVPixelBuffer?; CVPixelBufferCreate(nil, 2880, 1800, kCVPixelFormatType_32BGRA, nil, &p); CVPixelBufferLockBaseAddress(p!, [])
    let a = CVPixelBufferGetBaseAddress(p!)!.assumingMemoryBound(to: UInt8.self), row = CVPixelBufferGetBytesPerRow(p!)
    for y in 0..<1800 { for x in 0..<2880 { let q = a + y * row + x * 4, word = abs(x - 1440) < 200 && abs(y - 900) < 60 && x / 9 % 3 == 0; q[0] = UInt8(word ? 255 : b); q[1] = UInt8(word ? 255 : g); q[2] = UInt8(word ? 255 : r); q[3] = 255 } }
    CVPixelBufferUnlockBaseAddress(p!, []); return p!
  }
  let dir = CommandLine.arguments[1], red = page(206, 38, 54), green = page(75, 219, 106), blue = page(43, 135, 209), f = Feed(dir + "/try")!
  func there(_ n: String) -> Bool { access(dir + "/" + n, F_OK) == 0 }
  func see(_ b: CVPixelBuffer) { f.newest = b; f.check(b) }
  func say(_ ok: Bool, _ s: String) { print((ok ? "ok    " : "FAIL  ") + s) }
  see(red); f.watch(["watch", dir + "/w1", "1440", "900", "green"]); see(red); see(blue); say(!there("w1"), "red and blue aren't green")
  let t = ProcessInfo.processInfo.systemUptime; see(green); let ms = 1000 * (ProcessInfo.processInfo.systemUptime - t); say(there("w1") && ms < 5, String(format: "green is noticed in the first picture (%.2f ms)", ms))
  see(red); f.watch(["watch", dir + "/w2", "1440", "900", "change"]); see(red); let no = there("w2"); see(green); say(!no && there("w2"), "any change, but not without one")
  see(red); f.watch(["watch", dir + "/w3", "1440", "900", "green"]); f.watch(["watch"]); see(green); say(!there("w3"), "and nothing after it was called off")
  let names = [(206, 38, 54, "red"), (75, 219, 106, "green"), (43, 135, 209, "blue"), (255, 255, 255, "white"), (0, 0, 0, "black"), (128, 128, 128, "grey"), (255, 214, 10, "yellow"), (255, 149, 0, "orange"), (52, 199, 89, "green"), (0, 122, 255, "blue"), (175, 82, 222, "purple")].filter { colourName($0.0, $0.1, $0.2) != $0.3 }
  say(names.isEmpty, "colours have the names that people use \(names)")
} }
EOS
} > "$T/try.swift"; $X/usr/bin/swiftc -sdk $X/SDKs/MacOSX.sdk -parse-as-library -O "$T/try.swift" -o "$T/try" 2> "$T/errors" && "$T/try" "$T" > "$T/out2"; cat "$T/out2"; grep -q '^FAIL' "$T/out2" && fail=1; (( $(grep -c '^ok' "$T/out2") == 5 )) || { tail -5 "$T/errors"; fail=1; }; (( n += 5 ))
(( fail )) && { print FAIL; exit 1; }; print "PASS: $n checks"
