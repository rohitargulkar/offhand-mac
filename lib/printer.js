// Offhand printer: turns the AI's JSON event stream (Claude `--output-format stream-json`
// or Codex `exec --json`) into a short, readable live log.
//   <brain> | osascript -l JavaScript printer.js SESSION_FILE
// The session or thread id is written to SESSION_FILE so the next task can continue the
// same conversation. With OFFHAND_USAGE_FILE, it counts there what the task uses: steps, pictures of the screen and
// the size of the conversation. After OFFHAND_STEPS steps it pauses the task, by writing the reason to STOP_FILE.
// With OFFHAND_FRESH_DURING, it stops the task in the same way once the conversation is longer than that, in tokens; the
// launcher then goes on in a fresh one (see work there). OFFHAND_SIZE is how long it was before this task.
// The AI, the tools or this program may ask for another model or effort, by a line in OFFHAND_REQUEST_FILE. That stops the
// task in the same way. With OFFHAND_HANDOVER, this program does so itself. 1: after two failed steps, or twelve in all.
// stuck: only when three of the last eight steps have failed. In 306 test runs, that never happened to Sonnet.
// OFFHAND_BACK_AFTER: after so many steps, the effort that the AI had asked for ends.
// When OFFHAND_BUBBLE_FILE is set, the AI's words also go there for the
// on-screen bubble (lib/bubble.js).
ObjC.import('Foundation');

var UTF8 = $.NSUTF8StringEncoding;
var OUT = $.NSFileHandle.fileHandleWithStandardOutput;
var C = { off: '\x1b[0m', dim: '\x1b[2m', bold: '\x1b[1m', red: '\x1b[31m', green: '\x1b[32m', yellow: '\x1b[33m', cyan: '\x1b[36m' };

var STOP_FILE = ''; // once the user stops a task, stay quiet: the launcher reports it
var BUBBLE_FILE = '';
function stoppedByUser() { return !!STOP_FILE && $.NSFileManager.defaultManager.fileExistsAtPath($(STOP_FILE)); }
function say(s) {
  if (stoppedByUser()) return;
  OUT.writeData($(s + "\n").dataUsingEncoding(UTF8));
}
// Put TEXT in the bubble beside the round button, behind MARK (a ✅ or the like): mode "live" stays up, "end" goes
// away after a few seconds. The whole text goes there; bubble.js shows a long one bit by bit.
// What the AI says when the microphone has picked up somebody else (rule 7 in prompt.md). Nobody needs to see that.
function notForMe(text) { return /^\s*That wasn.?t for me, I think\.?\s*$/i.test(String(text)); }
function bubble(mode, mark, text) {
  if (!BUBBLE_FILE || stoppedByUser()) return;
  if (/^\s*That wasn.?t for me\b/i.test(String(text)) && String(text).length < 40) { $('hide\n').writeToFileAtomicallyEncodingError($(BUBBLE_FILE), true, UTF8, null); return; }
  text = plain(text);
  if (mark && text.indexOf(mark.trim()) === 0) mark = ''; // the AI put one there itself
  if (text) $(mode + '\n' + mark + text).writeToFileAtomicallyEncodingError($(BUBBLE_FILE), true, UTF8, null);
}
// The AI's Markdown as plain sentences: each paragraph, heading and list item becomes a line. A no-break
// space ties a heading, or an opening word or two ("Step 1."), to the text after it: no piece ends there.
function plain(s) {
  var blocks = [], code = false, inParagraph = false;
  String(s || '').replace(/[^\S\n]+/g, ' ').split('\n').forEach(function (line) {
    var m, last = blocks[blocks.length - 1], head = false, starts = code || !inParagraph;
    line = line.trim().replace(/^(?:> ?)+/, '').trim();
    if (/^(?:```|~~~)/.test(line)) { code = !code; inParagraph = false; return; }
    if (/^[-=*_|:\s]*$/.test(line)) { inParagraph = false; return; } // blank, or just a line across
    if (code) line = '\u201C`' + line + '`\u201D';
    else if ((m = /^#{1,6} (.+?)(?: #+)?$/.exec(line) || /^(?:\*\*|__)([^*_]+)(?:\*\*|__)(:?)$/.exec(line))) { line = m[1] + (m[2] || ''); head = starts = true; }
    else if ((m = /^(?:[-*+\u2022\u25E6\u2013]|\d{1,3}[.)]) (?:\[[ xX]\] )?(.+)$/.exec(line))) { line = m[1]; starts = true; }
    else if ((m = /^\|(.+)\|$/.exec(line))) { line = m[1].split('|').map(function (c) { return c.trim(); }).filter(Boolean).join(', '); starts = true; }
    // A line break inside a paragraph: the sentence goes on if the line before is long or this one starts small.
    if (!starts && !/[.!?:]$/.test(last.line) && (last.line.length >= 60 || /^\p{Ll}/u.test(line))) { last.text += ' ' + line; last.line = line; }
    else blocks.push({ text: line.replace(/^(\*\*|__)([^*_]{1,60}?)\1(:?) +(?=\S)/, '$2$3\u00A0'), line: line, head: head });
    inParagraph = !head;
  });
  blocks.forEach(function (b) { b.text = inline(b.text).replace(/^((?:\S+ )?\S*[.!?:]) (?=\S)/, '$1\u00A0'); });
  blocks = blocks.filter(function (b) { return b.text; });
  return blocks.map(function (b, i) {
    var t = b.text;
    if (i === blocks.length - 1) return t;
    if (/[\p{L}\p{N}%)\]"'\u201D\u2019]$/u.test(t) && !/[.!?\u2026:;,]["'\u201D\u2019)\]]+$/.test(t)) t += b.head ? ':' : '.';
    return t + ((b.head || /:$/.test(t)) && t.length <= 60 ? '\u00A0' : '\n');
  }).join('');
}
function inline(s) { // one line without its Markdown marks
  if (s.length > 2000) { // in parts: some of the patterns below take four times as long for twice the text
    var at = s.lastIndexOf(' ', 2000);
    return at > 0 ? (inline(s.slice(0, at)) + ' ' + inline(s.slice(at + 1))).trim() : inline(s.slice(0, 2000)) + inline(s.slice(2000));
  }
  var kept = [];           // code and escaped marks keep their stars and underscores
  function keep(m, c) { return '\uE000' + (kept.push(c.trim()) - 1) + '\uE000'; }
  return s.replace(/`+([^`]+)`+/g, keep).replace(/\\([\\`*_{}\[\]()#+.!|>~-])/g, keep)
    .replace(/!?\[([^\]]*)\]\([^()\s]*(?:\([^()]*\)[^()\s]*)*(?:\s+"[^"]*")?\)/g, '$1') // [words](address)
    .replace(/https?:\/\/[^\s<>()"\u201C\u201D]*[^\s<>()"\u201C\u201D.,;:!?'\u2019*_]/gi, site)
    .replace(/<([^\s<>]+[.@][^\s<>]+)>/g, '$1')
    .replace(/\*\*(?=\S)(.+?)\*\*/g, '$1')
    .replace(/(^|[^\w*])\*(?=[^\s*])([^*]+)\*(?![\w*])/g, '$1$2')
    .replace(/(^|\W)__(?=[^\s_])([^_]+)__(?!\w)/g, '$1$2')
    .replace(/(^|\W)_(?=[^\s_])([^_]+)_(?!\w)/g, '$1$2')
    .replace(/~~(.+?)~~/g, '$1')
    .replace(/ {2,}/g, ' ')
    .replace(/\uE000(\d+)\uE000/g, function (m, i) { return kept[i]; }).trim();
}
function site(url) { // a long web address is just its site here: youtube.com (the Terminal window has all of it)
  url = url.replace(/^https?:\/\/(?:www\.)?/i, '').replace(/\/$/, '');
  return url.length <= 40 ? url : url.split(/[\/?#]/)[0];
}
function short(s, n) {
  s = String(s === undefined || s === null ? '' : s).replace(/\s+/g, ' ').trim();
  return s.length > n ? s.slice(0, n - 1).replace(/[\uD800-\uDBFF]$/, '') + '\u2026' : s;
}
function at(x, y) { return '(' + Math.round(Number(x)) + ', ' + Math.round(Number(y)) + ')'; }
function seconds(t0) { return ((Date.now() - t0) / 1000).toFixed(0) + 's'; }

// How long the AI itself needs, for /speed. One line for each answer: when, from what it was given to its first word, from there to its last one (both in ms), and
// how many tokens it wrote.
var givenAt = Date.now(), beganAt = 0, tokens = 0;
function timeAnswer(e) {
  var file = ObjC.unwrap($.NSProcessInfo.processInfo.environment.objectForKey('OFFHAND_AI_TIMES')), now = Date.now();
  if (e.type === 'message_start') { beganAt = now; tokens = 0; }
  if (e.usage && e.usage.output_tokens) tokens = e.usage.output_tokens;
  if (e.type !== 'message_stop' || !beganAt) return;
  if (file && beganAt - givenAt > 50 && !stoppedByUser()) try {
    if (!$.NSFileManager.defaultManager.fileExistsAtPath($(file))) $.NSFileManager.defaultManager.createFileAtPathContentsAttributes($(file), $.NSData.data, $());
    var h = $.NSFileHandle.fileHandleForWritingAtPath($(file)); h.seekToEndOfFile; h.writeData($([Math.round(now / 1000), beganAt - givenAt, now - beganAt, tokens].join(' ') + '\n').dataUsingEncoding(UTF8)); h.closeFile;
  } catch (x) {}
  beganAt = 0; givenAt = now;
}
// The AI writes a plan bit by bit, and nothing of it is done before its last word has come: about a second. But if it begins with opening an app, that can already
// start, behind the other windows, where it is in nobody's way. The plan itself then only brings it to the front. Only the first step: an app that comes up later could
// take the keyboard from the step before it. All checks are those of lib/mac-mcp.js --ahead: locked apps, a stop, a dry run.
var plan = null;
function planWrites(bit) {
  if (plan === null) return;
  plan += bit;
  var m = /^\s*\{\s*"steps"\s*:\s*\[\s*\{\s*"open_app"\s*:\s*("(?:[^"\\]|\\.)*")\s*[,}]/.exec(plan);
  if (m) { plan = null; try { openEarly(JSON.parse(m[1])); } catch (e) {} } else if (plan.length > 400) plan = null;
}
function openEarly(name) {
  function there(file) { return $.NSFileManager.defaultManager.fileExistsAtPath($(dir + file)); }
  var dir = STOP_FILE.replace(/\/[^\/]*$/, ''), text = $.NSString.stringWithContentsOfFileEncodingError($(dir + '/tools.env'), UTF8, null);
  if (!dir || text.isNil() || stoppedByUser() || there('/in-background') || there('/question')) return;
  var about = text.js.split('\n').filter(function (l) { return /^OFFHAND_\w+=/.test(l); });
  var lib = String($.NSProcessInfo.processInfo.arguments.objectAtIndex(3).js).replace(/[^\/]*$/, ''), tag = about.filter(function (l) { return /^OFFHAND_TAG=/.test(l); })[0] || '';
  var task = $.NSTask.alloc.init; task.executableURL = $.NSURL.fileURLWithPath('/usr/bin/env');
  task.arguments = $(about.concat(['/usr/bin/osascript', '-l', 'JavaScript', lib + 'mac-mcp.js', '--ahead', 'open_app', JSON.stringify({ name: String(name) }), 'plan', tag.replace(/^OFFHAND_TAG=/, '')]));
  task.standardInput = task.standardOutput = task.standardError = $.NSFileHandle.fileHandleWithNullDevice;
  task.launchAndReturnError(null);
}

function describe(name, a) {
  name = String(name || '').replace(/^mcp__mac__/, '');
  if (typeof a === 'string') { try { a = JSON.parse(a); } catch (e) { a = {}; } }
  a = a || {};
  switch (name) {
    case 'screenshot': return '\u{1F440} look at the screen';
    case 'zoom': return '\u{1F50D} zoom into ' + at(a.x, a.y);
    case 'click': {
      var n = Number(a.clicks) || 1, kind = (n === 2 ? 'double-' : n === 3 ? 'triple-' : '') + (a.button && a.button !== 'left' ? a.button + '-' : '') + 'click';
      return '\u{1F5B1}  ' + kind + ' ' + at(a.x, a.y) + (a.modifiers && a.modifiers.length ? ' with ' + [].concat(a.modifiers).join('+') : '');
    }
    case 'menu': return a.path ? '\u{1F5B1}  menu "' + short(a.path, 60) + '"' : '\u{1F440}  the menus';
    case 'click_when': return '\u26A1 click ' + at(a.x, a.y) + ' the moment it ' + (a.colour === 'change' ? 'changes' : 'is ' + short(a.colour, 12)) + (Number(a.times) > 1 ? ', ' + Number(a.times) + ' times' : '');
    case 'click_element': return '\u{1F5B1}  click "' + short(a.name, 60) + '"';
    case 'list_elements': return '\u{1F440} read the names of the buttons' + (a.find ? ' with "' + short(a.find, 40) + '"' : '');
    case 'read_text': return '\u{1F440} read the words' + (a.app ? ' in ' + short(a.app, 40) : '') + (a.side ? ' on the ' + a.side : '');
    case 'keep_watch': return '\u{1F441}  keep watching' + (a.words ? ' for "' + short(a.words, 40) + '"' : a.until === 'finished' ? ' until it is finished' : a.until === 'download' ? ' for the download' : a.until === 'time' ? ' the time' : '') + (a.then === 'click' ? ', and click it' : '');
    case 'read_aloud': return '\u{1F50A} read it out';
    case 'do_plan': return '\u{1F4CB} ' + (Array.isArray(a.steps) ? a.steps : []).map(function (s) {
      s = s || {};
      return s.open_app ? 'open ' + short(s.open_app, 40) : s.quit_app ? 'quit ' + short(s.quit_app, 40) : s.open_url ? 'open ' + short(s.open_url, 60) : s.click ? 'click "' + short(s.click, 40) + '"' : s.type ? 'type "' + short(s.type, 40) + '"' + (s.enter ? ' \u21b5' : '') : s.keys ? 'press ' + short(s.keys, 20) : 'wait for "' + short(s.wait_for, 40) + '"';
    }).join(', ');
    case 'move_mouse': return '\u{1F5B1}  move to ' + at(a.x, a.y);
    case 'drag': return '\u{1F5B1}  drag ' + at(a.from_x, a.from_y) + ' \u2192 ' + at(a.to_x, a.to_y);
    case 'scroll': return '\u{1F5B1}  scroll ' + (a.direction || '') + (a.until_text ? ' until "' + short(a.until_text, 40) + '"' : '') + (a.amount ? ' \u00d7' + a.amount : '');
    case 'type_text': return '\u2328\uFE0F  type "' + short(a.text, 60) + '"' + (a.side ? ' on the ' + a.side : '') + (a.press_return ? ' \u21b5' : '');
    case 'press_key': return '\u2328\uFE0F  press ' + a.keys + (a.repeat > 1 ? ' \u00d7' + a.repeat : '');
    case 'open_app': return '\u{1F680} open ' + a.name;
    case 'close_tabs': return '\u{1F5C2} ' + (a.titles ? 'close ' + (a.every ? 'every tab with ' : 'the tab ') + short([].concat(a.titles).join(', '), 80) : 'look at the tabs');
    case 'quit_app': return '\u{1F6AA} quit ' + (a.except ? 'everything except ' + short([].concat(a.except).join(', '), 80) : short([].concat(a.names || []).join(', '), 80));
    case 'find_files': return '\u{1F50E} look for files' + (a.words ? ' named "' + short(a.words, 40) + '"' : '') + (a.folder ? ' in ' + short(a.folder, 40) : '');
    case 'open_file': return '\u{1F4C4} open ' + short(a.path, 60);
    case 'move_files': return '\u{1F4C1} ' + [].concat(a.new_folder ? 'make the folder ' + short(a.new_folder, 40) : [], (Array.isArray(a.moves) ? a.moves : []).slice(0, 3).map(function (m) { return 'move ' + short(m && m.from, 40) + ' to ' + short(m && m.to, 40); }), a.moves && a.moves.length > 3 ? 'and ' + (a.moves.length - 3) + ' more' : []).join(', ');
    case 'open_url': return '\u{1F310} open ' + short(a.url, 80);
    case 'wait': if (a.wait_for) return '\u23F3 wait until "' + short(a.wait_for, 40) + '" is there'; return a.until_change ? '\u23F3 wait until something changes (at most ' + a.seconds + 's)' : '\u23F3 wait ' + a.seconds + 's';
    case 'ask_user': return C.yellow + '\u2753 asking you: ' + short(a.question, 120) + C.off + C.dim + '  (answer in the dialog)' + C.off;
    case 'point': case 'guide': return '\u{1F449} show you' + (a.text ? ': ' + short(a.text, 80) : '') + (name === 'guide' ? ' (and wait for you)' : '');
    default: return '\u2699\uFE0F  ' + name + ' ' + short(JSON.stringify(a), 80);
  }
}

function resultText(content) {
  if (typeof content === 'string') return content;
  if (Array.isArray(content)) return content.filter(function (c) { return c && c.type === 'text'; }).map(function (c) { return c.text; }).join(' ');
  if (content && Array.isArray(content.content)) return resultText(content.content);
  return '';
}

function eachLine(fn) {
  var input = $.NSFileHandle.fileHandleWithStandardInput;
  var NL = $('\n').dataUsingEncoding(UTF8), buf = $.NSMutableData.data;
  for (;;) {
    var chunk = input.availableData;
    if (Number(chunk.length) === 0) break;
    buf.appendData(chunk);
    for (;;) {
      var len = Number(buf.length);
      var loc = Number(buf.rangeOfDataOptionsRange(NL, 0, { location: 0, length: len }).location);
      if (!(loc < len)) break;
      var s = $.NSString.alloc.initWithDataEncoding(buf.subdataWithRange({ location: 0, length: loc }), UTF8);
      buf.replaceBytesInRangeWithBytesLength({ location: 0, length: loc + 1 }, null, 0);
      if (!s.isNil() && s.js.trim()) { try { fn(s.js); } catch (e) { say('  (one event could not be shown: ' + e + ')'); } }
    }
  }
}

function run(argv) {
  var sessionFile = argv[0] || '', t0 = Date.now(), actions = 0, done = false, lastNote = '';
  STOP_FILE = argv[1] && argv[1] !== '--plain' ? argv[1] : '';
  function env(name) { return String(ObjC.unwrap($.NSProcessInfo.processInfo.environment.objectForKey(name)) || ''); }
  BUBBLE_FILE = env('OFFHAND_BUBBLE_FILE');
  if (argv.indexOf('--plain') >= 0) Object.keys(C).forEach(function (k) { C[k] = ''; });
  function saveSession(id) {
    if (sessionFile && id) $(String(id)).writeToFileAtomicallyEncodingError($(sessionFile), true, UTF8, null);
  }
  var usageFile = env('OFFHAND_USAGE_FILE'), stepsLeft = env('OFFHAND_STEPS').trim() === '' ? Infinity : Math.max(0, Number(env('OFFHAND_STEPS')) || 0), pictures = 0, size = Number(env('OFFHAND_SIZE')) || 0;
  var freshAbove = Number(env('OFFHAND_FRESH_DURING')) || Infinity, freshSteps = Number(env('OFFHAND_FRESH_STEPS')) || 15, open = {};
  function count() {
    if (usageFile) $(actions + ' ' + pictures + ' ' + size + '\n').writeToFileAtomicallyEncodingError($(usageFile), true, UTF8, null);
  }
  function phase(s) { if (usageFile && !stoppedByUser()) $(s + '\n').writeToFileAtomicallyEncodingError($(usageFile.replace(/usage$/, 'phase')), true, UTF8, null); } // for the button in the corner
  function action(name, input) {
    // The tools do nothing any more once the stop file is there, so this step doesn't happen. A question always does.
    if (stoppedByUser()) return;
    // Several steps in one go count as so many. They aren't begun if that would be more than are left, also if they come first. (None at all, 0, isn't "no limit".)
    var n = /do_plan$/.test(name) && input && Array.isArray(input.steps) ? Math.max(1, input.steps.length) : 1;
    if (actions + n > stepsLeft && STOP_FILE && !/ask_user$/.test(name)) {
      $('paused after ' + actions + ' steps').writeToFileAtomicallyEncodingError($(STOP_FILE), true, UTF8, null);
      return;
    }
    actions += n; count(); phase(/ask_user$/.test(name) ? 'asking' : /(guide|point)$/.test(name) ? 'showing' : 'working');
    say('  ' + describe(name, input));
  }
  function seen(content) { // pictures in a tool's result
    if (Array.isArray(content)) pictures += content.filter(function (c) { return c && c.type === 'image'; }).length;
    count();
  }
  // How many answers the AI has begun. By this, lib/mac-mcp.js knows which steps came in one answer, so without a look in between.
  var turns = 0, turnFile = STOP_FILE && STOP_FILE.replace(/[^\/]*$/, 'turn');
  if (turnFile) $.NSFileManager.defaultManager.removeItemAtPathError($(turnFile), null); // from the last task
  function newAnswer() { if (turnFile) $(String(++turns)).writeToFileAtomicallyEncodingError($(turnFile), true, UTF8, null); }
  // Is it time for a fresh start? Only between two steps, when no tool is at work: whatever is done must also be known.
  function begins(id, name) { open[id] = name; }
  // Which steps the AI has begun to write and that aren't done yet, for lib/mac-mcp.js (comingNext): is there another one after this?
  var written = {}, comingFile = STOP_FILE && STOP_FILE.replace(/[^\/]*$/, 'coming');
  function coming(name) { if (comingFile) $(Object.keys(written).length + ' ' + (String(name || '').replace(/^mcp__mac__/, '') || '-')).writeToFileAtomicallyEncodingError($(comingFile), true, UTF8, null); }
  if (comingFile) $.NSFileManager.defaultManager.removeItemAtPathError($(comingFile), null);
  var requestFile = env('OFFHAND_REQUEST_FILE'), handover = env('OFFHAND_HANDOVER'), backAfter = Number(env('OFFHAND_BACK_AFTER')) || Infinity, calls = 0, failures = [];   // the numbers of the failed ones
  // A step that you didn't want, or that had to wait for you, isn't one that the AI couldn't do.
  function byYou(text) { return /^(nothing was done(:|, because) )?the user\b/i.test(String(text || '').trim()); }
  function stuck() { return failures.length >= 3 && calls - failures[failures.length - 3] < 8; }
  function request(line) { $(line + '\n').writeToFileAtomicallyEncodingError($(requestFile), true, UTF8, null); }
  function requested() { return $.NSFileManager.defaultManager.fileExistsAtPath($(requestFile)); }
  function ends(id, failed, text) {
    var question = /ask_user$/.test(open[id]), plan = /do_plan$/.test(open[id]) && /Why it ended there, an error: ([\s\S]*)/.exec(String(text || ''));
    if (plan) { failed = true; text = plan[1].split(' Go on from this picture.')[0]; warn(text); } // a step in a plan that didn't work counts like any other
    delete open[id];
    phase('thinking'); calls++;
    if (failed && !byYou(text)) failures.push(calls);
    if (requestFile && STOP_FILE && !Object.keys(open).length && !stoppedByUser()) {
      if (!requested() && !question && stepsLeft - actions > 5) {
        if (handover === '1' && failures.length >= 2) request('up\ttwo steps didn\u2019t work');
        else if (handover === '1' && actions >= 12) request('up\tit takes longer than expected');
        else if (handover === 'stuck' && stuck()) request('up\tthree steps didn\u2019t work');
        else if (actions >= backAfter) request('back\t');
      }
      if (requested()) {
        $('getting a fresh start: another model or effort').writeToFileAtomicallyEncodingError($(STOP_FILE), true, UTF8, null);
        return;
      }
    }
    if (question) return;                              // your answer counts for the next step, and must not get lost before it
    if (size > freshAbove && actions >= freshSteps && stepsLeft - actions > 5 && STOP_FILE && !Object.keys(open).length && !stoppedByUser())
      $('getting a fresh start').writeToFileAtomicallyEncodingError($(STOP_FILE), true, UTF8, null);
  }
  // ChatGPT's program tells the size only at the end, and for the whole task together. So this is an estimate: about
  // 1,500 tokens for a picture, and one for every four letters.
  function grows(content, text) {
    size = (size || 3000) + Math.round(String(text || '').length / 4);
    if (Array.isArray(content)) content.forEach(function (c) { if (c) size += c.type === 'image' ? 1500 : Math.round(String(c.text || '').length / 4); });
    count();
  }
  function used() {
    return seconds(t0) + (actions ? ' \u00b7 ' + actions + (actions === 1 ? ' step' : ' steps') : '');
  }
  // The AI's program tries again by itself. Say so once, in plain words, when it isn't over in a moment.
  var troubled = false;
  function trouble(who, busy) {
    if (troubled) return;
    troubled = true;
    var text = busy ? who + ' is busy right now. Offhand keeps trying.' : 'No connection to ' + who + '. Is the internet on? Offhand keeps trying.';
    say('  ' + C.yellow + '\u26A0\uFE0F  ' + text + C.off + C.dim + ' Say \u201Cstop\u201D or press Ctrl+C to give up.' + C.off);
    bubble('live', '\u26A0\uFE0F ', text);
  }
  function plainError(text, who) {
    var offline = /connection|network|connect|ENOTFOUND|ECONN|timed? ?out|stream disconnected|fetch failed/i.test(text) && !/limit/i.test(text);
    if (offline && usageFile) $('').writeToFileAtomicallyEncodingError($(usageFile.replace(/usage$/, 'explained')), true, UTF8, null); // the launcher needn't add its details
    return offline ? 'No connection to ' + who + '. Check the internet, then give the task again.' : text;
  }
  function note(text) {
    text = String(text || '').trim();
    if (!text) return;
    say(notForMe(text) ? C.dim + '(not for Offhand)' + C.off : C.cyan + '\u{1F4AC} ' + C.off + text);
    lastNote = text; phase('typing');
    if (got > answered) { answered = got; speak(text); }   // what you have asked in between is answered in between
    bubble('live', '', text);
  }
  // While the AI is still writing: its first sentences, as soon as they are complete, as many as fit into the first piece.
  var draft = '', began = '';
  function writes(more) {
    if (more === null) { draft = began = ''; return; }
    if (began.length > 120 || draft.length > 1200) return;   // it's full, and stays as it is until the whole answer is there
    draft += more;
    var cut = (/^[\s\S]{10,164}[.!?\u2026\u3002\uFF01\uFF1F]["'\u201D\u2019)\]]*(?=\s)/.exec(plain(draft)) || [''])[0];
    if (cut.length > began.length) { began = cut; bubble('first', '', cut); }
  }
  function finished() {
    if (plain(lastNote)) answers += (answers ? '\n' : '') + plain(lastNote);   // with something that you said at the very end, there are two
    if (usageFile) $(answers).writeToFileAtomicallyEncodingError($(usageFile.replace(/usage$/, 'answer')), true, UTF8, null);
    if (notForMe(lastNote) && !actions && here) put(here + 'not-for-me', '');   // lib/listen.js then waits for something that is
    if (lastNote !== spoken) speak(lastNote);
    bubble('end', '\u2705 ', plain(lastNote) ? lastNote : 'Done');
  }
  function failed(text) { bubble('end', '\u2716 ', short(text, 160)); }
  function warn(text) {
    if (/EMERGENCY STOP/.test(text)) return; // the launcher announces stops itself
    say('  ' + C.yellow + '\u26A0\uFE0F  ' + short(text, 200) + C.off);
  }

  // Claude's program repeats each of your messages when Claude gets it: the task, and what you say while it runs (see lib/words.zsh).
  var aloud = env('OFFHAND_ALOUD') === '1', answered = 1;   // the task was spoken, so lib/listen.js may say the answer
  var spoken = '';
  function speak(text) { if (aloud && here && plain(text) && !notForMe(text) && !stoppedByUser()) { spoken = text; put(here + 'aloud', 'answer\n' + plain(text)); } }
  var got = 0, answers = '', here = argv[0] ? argv[0].replace(/[^\/]*$/, '') : ''; // also while it takes notes: there, argv[0] is the only file
  function has(path) { return $.NSFileManager.defaultManager.fileExistsAtPath($(path)); }
  function put(path, text) { $(text).writeToFileAtomicallyEncodingError($(path), true, UTF8, null); }
  function heard() { got++; if (here) put(here + 'got', String(got)); if (got > 1) phase('thinking'); }
  function mayEnd() { // the answer is there. Only end if you haven't said anything since
    var talk = here && $.NSString.stringWithContentsOfFileEncodingError($(here + 'talk'), UTF8, null);
    talk = talk && !talk.isNil() ? talk.js.trim() : '';
    if (talk && !has(talk + '/' + (Math.max(got, 1) + 1))) put(talk + '/over', '');
  }

  eachLine(function (line) {
    var ev;
    try { ev = JSON.parse(line); } catch (e) { say(C.dim + short(line, 200) + C.off); return; }

    // ---- Claude (claude -p --output-format stream-json --verbose)
    if (ev.type === 'system' && ev.subtype === 'init') {
      saveSession(ev.session_id);
      var mac = (ev.mcp_servers || []).filter(function (s) { return s.name === 'mac'; })[0];
      if (!mac || mac.status !== 'connected') {
        say(C.red + '\u2716 The Mac tools did not start (' + (mac ? mac.status : 'missing') + ').' + C.off);
      }
      say(C.dim + '\u{1F9E0} Claude' + (ev.model ? ' \u00b7 ' + ev.model : '') + C.off);
      return;
    }
    if (ev.type === 'system' && ev.subtype === 'api_retry') {
      if (ev.attempt >= 3) trouble('Claude', ev.error_status >= 400);
      return;
    }
    if (ev.type === 'stream_event') {
      var e = ev.event || {}, block = e.type === 'content_block_start' && e.content_block;
      if (e.type === 'message_start') { newAnswer(); written = {}; coming(''); }
      timeAnswer(e);
      if (block && block.type === 'tool_use') { written[block.id] = true; coming(block.name); }
      if (block) { phase({ text: 'typing', thinking: 'thinking' }[block.type] || 'working'); writes(null); plan = /do_plan$/.test(block.type === 'tool_use' && block.name || '') && Object.keys(written).length === 1 ? '' : null; }   // not while another step is still being done
      else if (e.type === 'content_block_delta' && e.delta && e.delta.type === 'input_json_delta') planWrites(String(e.delta.partial_json || ''));
      else if (e.type === 'content_block_delta' && e.delta && e.delta.type === 'text_delta') writes(String(e.delta.text || ''));
      return;
    }
    if (ev.type === 'assistant' && ev.message && Array.isArray(ev.message.content)) {
      var u = ev.message.usage;
      if (u) { size = (u.input_tokens || 0) + (u.cache_read_input_tokens || 0) + (u.cache_creation_input_tokens || 0) || size; count(); }
      troubled = false;
      ev.message.content.forEach(function (b) {
        if (b.type === 'text') note(b.text);
        else if (b.type === 'tool_use') { begins(b.id, b.name); action(b.name, b.input); }
      });
      return;
    }
    if (ev.type === 'user' && ev.isReplay) { givenAt = Date.now(); heard(); return; }
    if (ev.type === 'user' && ev.message && Array.isArray(ev.message.content)) {
      givenAt = Date.now();
      ev.message.content.forEach(function (b) {
        if (b.type !== 'tool_result') return;
        seen(b.content);
        if (b.is_error) warn(resultText(b.content));
        if (written[b.tool_use_id]) { delete written[b.tool_use_id]; var last = Object.keys(written).length; if (!last) coming(''); else if (comingFile) $(String($.NSString.stringWithContentsOfFileEncodingError($(comingFile), UTF8, null).js || '').replace(/^\d+/, last)).writeToFileAtomicallyEncodingError($(comingFile), true, UTF8, null); }
        ends(b.tool_use_id, b.is_error, resultText(b.content));
      });
      return;
    }
    if (ev.type === 'result') {
      done = true;
      if (ev.is_error) {
        var why = plainError(ev.result || ev.subtype || 'Something went wrong', 'Claude');
        say(C.red + '\u2716 ' + short(why, 300) + C.off);
        failed(why);
      } else {
        say(C.green + '\u2705 Done' + C.off + C.dim + ' in ' + used() + C.off);
        finished();
      }
      mayEnd();
      return;
    }

    // ---- ChatGPT (codex exec --json)
    if (ev.type === 'thread.started') {
      saveSession(ev.thread_id);
      say(C.dim + '\u{1F9E0} ChatGPT' + C.off);
      return;
    }
    if ((ev.type === 'item.started' || ev.type === 'item.completed' || ev.type === 'item.updated') && ev.item) {
      var it = ev.item;
      if (it.type === 'mcp_tool_call') {
        if (ev.type === 'item.started') { begins(it.id, it.tool); grows(null, JSON.stringify(it.arguments || {})); action(it.tool, it.arguments); }
        else if (ev.type === 'item.completed') {
          troubled = false;
          grows(it.result && it.result.content);
          seen(it.result && it.result.content);
          if (it.error) warn(it.error.message || JSON.stringify(it.error));
          else if (it.status === 'failed' || (it.result && it.result.isError)) warn(resultText(it.result) || 'tool failed');
          ends(it.id, !!it.error || it.status === 'failed' || !!(it.result && it.result.isError), resultText(it.result));
        }
      } else if (it.type === 'agent_message' && ev.type === 'item.completed') {
        grows(null, it.text);
        note(it.text);
      } else if (it.type === 'reasoning' && ev.type === 'item.completed' && it.text) {
        say(C.dim + '  \u2026 ' + short(it.text.replace(/\*\*/g, ''), 110) + C.off);
      } else if (it.type === 'command_execution' && ev.type === 'item.started') {
        say(C.dim + '  $ ' + short(it.command, 110) + C.off);
      } else if (it.type === 'error' && it.message) {
        if (/recorded with model .* resuming with/i.test(it.message)) return; // Offhand changes the model on purpose, and says so
        if (/^falling back/i.test(it.message)) trouble('ChatGPT'); else warn(it.message);
      }
      return;
    }
    if (ev.type === 'turn.completed') {
      done = true;
      say(C.green + '\u2705 Done' + C.off + C.dim + ' in ' + used() + C.off);
      finished();
      return;
    }
    if (ev.type === 'turn.failed') {
      done = true;
      var reason = plainError((ev.error && ev.error.message) || 'Something went wrong', 'ChatGPT');
      say(C.red + '\u2716 ' + short(reason, 300) + C.off);
      failed(reason);
      return;
    }
    if (ev.type === 'error') { // may pass, e.g. "Reconnecting... 1/5"; if not, turn.failed follows
      if (/reconnecting|falling back/i.test(ev.message || '')) { if (!/\b[12]\/\d/.test(ev.message)) trouble('ChatGPT'); return; }
      warn(ev.message || JSON.stringify(ev));
      bubble('live', '\u26A0\uFE0F ', short(ev.message || 'Something went wrong', 160));
      return;
    }
  });
}
