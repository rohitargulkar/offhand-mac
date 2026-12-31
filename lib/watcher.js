// Offhand emergency-stop watcher. Polls ten times a second and writes the stop file when the user slams
// the mouse into the top-left corner of a display or holds Esc for about half a second, and also when
// Offhand itself is gone. Then it exits. The launcher and the AI's tools see the file and stop.
//   osascript -l JavaScript watcher.js STOP_FILE LAUNCHER_PID [HALT_FILE [goes-on]]
// A task may also be ending because you said something new. An emergency stop then goes into HALT_FILE too, with the
// time, so that the launcher doesn't begin with the new task. That task's watcher gets "goes-on".
// After a stop, the pointer is often still in the corner when the next task starts. The corner then counts
// only once the pointer has left it.
ObjC.import('Foundation');
ObjC.import('CoreGraphics');
ObjC.bindFunction('kill', ['int', ['int', 'int']]);

function run(argv) {
  var stopFile = argv[0], launcher = Number(argv[1]) || 0, fm = $.NSFileManager.defaultManager;
  var haltFile = argv[2] || '', held = 0, hasLeft = argv[3] === 'goes-on', hinted = false;
  for (var tick = 1; ; tick++) {
    if (fm.fileExistsAtPath($(stopFile)) && !(haltFile && newWords(stopFile))) return;
    var reason = '';
    if (!inCorner($.CGEventGetLocation($.CGEventCreate($())))) hasLeft = true;
    else if (hasLeft) reason = 'mouse moved to the top-left corner';
    else if (!hinted) {
      hinted = true;
      say('  \u26A0\uFE0F  The pointer is still in the top-left corner: move it away. Until then, hold Esc to stop this task.');
    }
    held = $.CGEventSourceKeyState(0, 53 /* Esc */) ? held + 1 : 0; // a quick tap from the AI never reaches 5
    if (held >= 5) reason = 'Esc held down';
    if (launcher && tick % 10 === 0 && $.kill(launcher, 0) !== 0) reason = 'Offhand itself has ended'; // don't let the AI go on alone
    if (reason) {
      if (haltFile) $(Date.now() + ' ' + reason + '\n').writeToFileAtomicallyEncodingError($(haltFile), true, $.NSUTF8StringEncoding, null);
      $(reason).writeToFileAtomicallyEncodingError($(stopFile), true, $.NSUTF8StringEncoding, null);
      return;
    }
    delay(0.1);
  }
}

// Is the task being stopped only because you said something new, or for a fresh start in the middle of a long job?
function newWords(file) {
  var s = $.NSString.stringWithContentsOfFileEncodingError($(file), $.NSUTF8StringEncoding, null);
  return !s.isNil() && /^(the user said|getting a fresh start)/.test(s.js);
}

// Is the pointer in the top-left corner of the display that it is on? Displays to the left of or above the
// main one have negative positions.
function inCorner(pointer) {
  var id = Ref(), found = Ref();
  $.CGGetDisplaysWithPoint(pointer, 1, id, found);
  var corner = found[0] ? $.CGDisplayBounds(id[0]).origin : { x: 0, y: 0 };
  return pointer.x - corner.x <= 2 && pointer.y - corner.y <= 2;
}

function say(line) {
  $.NSFileHandle.fileHandleWithStandardOutput.writeData($(line + '\n').dataUsingEncoding($.NSUTF8StringEncoding));
}
