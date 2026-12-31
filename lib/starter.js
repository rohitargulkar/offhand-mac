// Offhand starter: while no Offhand window is open, the shortcut opens one.
//   osascript -l JavaScript starter.js STATE_DIR OFFHAND      lib/offhand-shortcut runs this at login
//
// It waits in the background for Cmd+Comma. Then it runs OFFHAND --hands-free in a new Terminal window, behind
// the app you're using. It has to be Terminal, because the permissions for the screen and the mouse belong to it.
//
// An open Offhand window handles the shortcut itself (lib/listen.js). The file STATE_DIR/listener holds the
// process ID of the listener that has it. While that one lives, this process gives the shortcut up and only
// looks at the file. When a window opens, both have it for a moment, and macOS tells both about a press. So
// this one reads the file again at every press, and the listener writes it before it takes the shortcut.
//
// The 🎤 key can't start Offhand. It acts as a modifier key, so somebody would have to look at it many times a
// second, and each time this program wakes up costs so much that it would use 0.6 % of the processor or more.
//
// For tests, OFFHAND_STARTER_TEST=FILE takes no shortcut and shows nothing. That file then stands for them:
// "press" (Cmd+Comma), "lock" and "unlock" (the screen). What the note would say goes to the log.
ObjC.import('Cocoa');
ObjC.import('Carbon');
ObjC.import('CoreGraphics');

ObjC.bindFunction('RegisterEventHotKey', ['int', ['unsigned int', 'unsigned int', 'unsigned long', 'void *', 'unsigned int', 'void **']]);
ObjC.bindFunction('UnregisterEventHotKey', ['int', ['void *']]);
ObjC.bindFunction('GetApplicationEventTarget', ['void *', []]);
ObjC.bindFunction('access', ['int', ['char *', 'int']]);
ObjC.bindFunction('proc_name', ['int', ['int', 'void *', 'unsigned int']]);

var CHECK_MS = 800;          // between two looks at the listener file: each one wakes this program up
var SOON_MS = 250;           // the same while the note is up
var HANDOVER_MS = 1500;      // when one of several windows closes, another takes the shortcut within 1.2 seconds; let it
var FAILED_MS = 8000;        // how long the note says that Offhand didn't start
var MARK = '# Made by Offhand for its shortcut';   // lib/offhand-shortcut looks for this too

var FM = $.NSFileManager.defaultManager, UTF8 = $.NSUTF8StringEncoding;
var ENV = ObjC.deepUnwrap($.NSProcessInfo.processInfo.environment);
var START_MS = Number(ENV.OFFHAND_STARTER_WAIT) || 15000;   // how long a new window may take
var OPEN = ENV.OFFHAND_OPEN || '/usr/bin/open';             // test/shortcut-test.sh puts a stand-in here

function rect(x, y, w, h) { return { origin: { x: x, y: y }, size: { width: w, height: h } }; }
function read(p) {
  var s = $.NSString.stringWithContentsOfFileEncodingError($(p), UTF8, null);
  return s.isNil() ? '' : s.js;
}
function log(s) {
  $.NSFileHandle.fileHandleWithStandardError.writeData($(new Date().toISOString() + ' ' + s + '\n').dataUsingEncoding(UTF8));
}
function programName(pid) { // '' if there is no such process
  var name = $.NSMutableData.dataWithLength(64), n = $.proc_name(pid, name.mutableBytes, 64);
  return n > 0 ? $.NSString.alloc.initWithDataEncoding(name.subdataWithRange({ location: 0, length: n }), UTF8).js : '';
}

// A small note near the top centre of the screen, made like the bubble (lib/bubble.js): clicks go
// through it, it never takes the keyboard, and it is left out of screenshots.
function makeNote() {
  var panel = $.NSPanel.alloc.initWithContentRectStyleMaskBackingDefer(
    rect(0, 0, 300, 40), 128 /* borderless + non-activating */, 2 /* buffered */, false);
  panel.opaque = false;
  panel.backgroundColor = $.NSColor.clearColor;
  panel.level = 25;                              // above normal and floating windows
  panel.ignoresMouseEvents = true;
  panel.hasShadow = true;
  panel.hidesOnDeactivate = false;
  panel.collectionBehavior = 1 | 16 | 64 | 256;  // every Space, stays put, not in Cmd-`, over full-screen apps
  panel.sharingType = 0;                         // not in screenshots

  var box = $.NSBox.alloc.initWithFrame(rect(0, 0, 300, 40));
  box.boxType = 4; box.borderWidth = 0; box.cornerRadius = 14; box.titlePosition = 0;
  box.contentViewMargins = { width: 0, height: 0 };
  box.fillColor = $.NSColor.colorWithCalibratedWhiteAlpha(0, 0.82);
  var label = $.NSTextField.labelWithString($(''));
  label.font = $.NSFont.systemFontOfSizeWeight(15, 0.3);
  label.textColor = $.NSColor.whiteColor;
  box.contentView.addSubview(label);
  panel.contentView = box;

  return {
    show: function (text) {
      label.stringValue = $(text);
      label.sizeToFit;
      var tw = Math.ceil(Number(label.frame.size.width)), th = Math.ceil(Number(label.frame.size.height));
      var w = tw + 36, h = th + 20, screen = $.NSScreen.screens.objectAtIndex(0), f = screen.frame, v = screen.visibleFrame;
      panel.setFrameDisplay(rect(Math.round(Number(f.origin.x) + (Number(f.size.width) - w) / 2),
        Math.round(Number(v.origin.y) + Number(v.size.height) - h - 12), w, h), false);
      box.frame = rect(0, 0, w, h);
      label.frame = rect(18, 10, tw, th);
      panel.orderFrontRegardless;
      panel.display;
      $.NSRunLoop.currentRunLoop.runUntilDate($.NSDate.dateWithTimeIntervalSinceNow(0.05)); // on the screen before anything else happens
    },
    hide: function () { panel.orderOut($()); }
  };
}

function run(argv) {
  var stateDir = argv[0], offhand = argv[1];
  var ownerFile = stateDir + '/listener', commandFile = stateDir + '/Offhand.command';
  var requestFile = ENV.OFFHAND_STARTER_TEST, testing = !!requestFile;
  var me = Number($.NSProcessInfo.processInfo.processIdentifier);
  var app = $.NSApplication.sharedApplication;
  app.setActivationPolicy(1); // accessory: no Dock icon
  app.finishLaunching;
  // macOS slows down programs that show no window (App Nap), and this one would then notice late that a window has closed.
  // The Mac can still go to sleep.
  var noNap = $.NSProcessInfo.processInfo.beginActivityWithOptionsReason(0xEFFFFF, $('Waiting for the Offhand shortcut'));
  var note = makeNote();

  // ---- the shortcut, and whose it is

  var haveKeys = false, hotKey = null, goneAt = 0;    // goneAt: since when no window has it
  function takeKeys() {
    var ref = Ref(), id = 4294967296 + 0x46524653; // number 1 of 'FRFS'
    var err = testing ? 0 : $.RegisterEventHotKey(43, 256, id, $.GetApplicationEventTarget(), 0, ref); // Cmd+Comma
    haveKeys = true; hotKey = err || testing ? null : ref[0];
    log(err ? 'could not register Cmd+Comma (error ' + err + ')' : 'waiting for the shortcut');
  }
  function dropKeys() {
    if (hotKey) $.UnregisterEventHotKey(hotKey);
    haveKeys = false; hotKey = null;
    log('an Offhand window has the shortcut now');
  }
  // After a restart, the number in an old file can belong to any program. Listeners run in osascript, and so does this.
  function windowOpen() {
    if ($.access(ownerFile, 0)) return false; // no such file, most of the time; far cheaper than trying to read it
    var pid = Number(read(ownerFile)) || 0;
    return pid > 0 && pid !== me && programName(pid) === 'osascript';
  }
  function moreWindows() { // each Offhand has a folder run.* while it's open
    var names = ObjC.deepUnwrap(FM.contentsOfDirectoryAtPathError($(stateDir), null)) || [];
    return names.some(function (n) { return /^run\./.test(n); });
  }
  function checkWindow(now) {
    if (windowOpen()) {
      goneAt = 0;
      if (haveKeys) dropKeys();
      if (startedAt) log('Offhand is there after ' + (now - startedAt) + ' ms');
      startedAt = 0; hideNote();
    } else {
      goneAt = goneAt || now;
      if (!haveKeys && (now - goneAt >= HANDOVER_MS || !moreWindows())) takeKeys();
    }
  }

  var fake = { press: false, locked: false }; // tests
  function readRequest() {
    var word = read(requestFile).trim();
    if (!word) return;
    FM.removeItemAtPathError($(requestFile), null);
    if (word === 'press') fake.press = haveKeys; // macOS only tells those who have the shortcut
    else fake.locked = word === 'lock';
  }

  // Waits for MS milliseconds, or until something happens. Was it Cmd+Comma? This also keeps the note's window up to date.
  function pressed(ms) {
    var hit = fake.press, until = $.NSDate.dateWithTimeIntervalSinceNow(ms / 1000);
    fake.press = false;
    for (;;) {
      // -1 is "any event". Hot keys need all 64 bits of this mask, and JXA garbles $.NSEventMaskAny.
      var ev = app.nextEventMatchingMaskUntilDateInModeDequeue(-1, until, $.NSDefaultRunLoopMode, true);
      if (!ev || ev.isNil()) return hit;
      if (Number(ev.type) === 14 && Number(ev.subtype) === 6) hit = true; else app.sendEvent(ev);
      until = $.NSDate.distantPast; // only what is already there
    }
  }

  // ---- starting Offhand

  var startedAt = 0, opener = null, hideAt = 0;       // hideAt: when the note goes; Infinity: it stays; 0: there is none
  function showNote(text, ms) {
    hideAt = ms ? Date.now() + ms : Infinity;
    if (testing) log('note: ' + text); else note.show(text);
  }
  function hideNote() {
    if (!hideAt) return;
    hideAt = 0;
    if (testing) log('note: gone'); else note.hide();
  }
  // With a locked screen, or while another user has the Mac, a key press may not start an AI that listens.
  function away() {
    if (testing) return fake.locked;
    var session = ObjC.deepUnwrap(ObjC.castRefToObject($.CGSessionCopyCurrentDictionary())) || {};
    return !session.kCGSSessionOnConsoleKey || !!session.CGSSessionScreenIsLocked;
  }
  function start() {
    if (startedAt || windowOpen() || away()) return;
    log('Cmd+Comma: starting Offhand');
    startedAt = Date.now();
    showNote('\u{1F44B} Starting Offhand\u2026');
    if (!writeCommand()) { failed('I couldn\u2019t write ' + commandFile); return; }
    opener = $.NSTask.alloc.init;
    opener.executableURL = $.NSURL.fileURLWithPath(OPEN);
    opener.arguments = $(['-g', '-a', 'Terminal', commandFile]); // -g: the app you're using stays in front
    if (!opener.launchAndReturnError(null)) failed('Terminal didn\u2019t open.');
  }
  function writeCommand() { // what Terminal runs. Made again each time, so it's right even if somebody cleaned up the folder.
    var old = read(commandFile);
    if (old && old.indexOf(MARK) < 0) return false;
    var text = '#!/bin/zsh -f\n' + MARK + '. To remove it: offhand --shortcut off\n'
      + "exec '" + offhand.replace(/'/g, "'\\''") + "' --hands-free\n";
    FM.createDirectoryAtPathWithIntermediateDirectoriesAttributesError($(stateDir), true, $(), null);
    return $(text).writeToFileAtomicallyEncodingError($(commandFile), true, UTF8, null)
      && FM.setAttributesOfItemAtPathError($({ NSFilePosixPermissions: 448 /* rwx------ */ }), $(commandFile), null);
  }
  function failed(why) {
    log('Offhand did not start: ' + why);
    startedAt = 0;
    showNote('\u{1F44B} Offhand didn\u2019t start. ' + why, FAILED_MS);
  }

  // ---- the loop

  checkWindow(Date.now());
  log('ready');   // lib/offhand-shortcut waits for this
  for (var checkedAt = Date.now(); ;) {
    var every = hideAt ? SOON_MS : CHECK_MS;
    if (testing) readRequest();
    // Only the rest of the time, so that other events can't put the next look off.
    if (pressed(Math.min(checkedAt + every - Date.now(), testing ? 40 : every))) start();
    var now = Date.now();
    if (Math.abs(now - checkedAt) < every) continue; // abs: somebody may have set the clock back
    checkedAt = now;
    checkWindow(now);
    if (startedAt && !opener.isRunning && Number(opener.terminationStatus)) failed('Terminal didn\u2019t open.');
    else if (startedAt && now - startedAt > START_MS) failed('Its Terminal window may say why.');
    if (hideAt && now > hideAt) hideNote();
  }
}
