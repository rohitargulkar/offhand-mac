#!/bin/zsh
# How lib/mac-mcp.js asks the program that knows the names of buttons (lib/elements), which stays and answers one question after the other. A stand-in takes its
# place: it counts, and it can die in the middle. Nothing on this Mac is looked at or touched. A few seconds.
emulate -R zsh
F=${0:A:h:h}; T=$(mktemp -d "${TMPDIR:-/tmp}/offhand-helper.XXXXXX") || exit 1; T=${T:A}; trap 'rm -rf -- "${T:?}"' EXIT
cat > "$T/elements" <<'EOF'
#!/usr/bin/env python3 -I
import json,os,sys,time
here=os.path.dirname(os.path.abspath(__file__))
def note(s): open(here+'/log','a').write(s+'\n')
if sys.argv[1]!='serve': note('one '+' '.join(sys.argv[1:])); print(json.dumps({'one':sys.argv[1:]})); sys.exit()
note('starts'); n=0
if os.path.exists(here+'/broken'): sys.exit(1)
for l in sys.stdin:
    a=json.loads(l); n+=1; note('asked '+' '.join(a))
    if a[-1]=='die': sys.exit(1)
    if a[-1]=='slow': time.sleep(0.3)
    if a[-1]=='halves': print('{"n":%d,'%n,end='',flush=True); time.sleep(0.1); print('"args":["halves"]}',flush=True); continue
    print(json.dumps({'n':n,'args':a}),flush=True)
note('ends')
EOF
chmod +x "$T/elements"
cat > "$T/run.js" <<'EOF'
ObjC.import('Foundation');
function run(argv) {
  var src = ObjC.unwrap($.NSString.stringWithContentsOfFileEncodingError($(argv[0]), 4, null)).replace(/^#!.*/, ''), T = argv[1], out = [];
  function make() { return new Function('$', 'Application', 'delay', 'Ref', src + '\n;return { elements: elements, soon: soon, dropEarly: dropEarly, open: function () { return asks.length; } };')($, Application, delay, Ref); }
  function log() { var s = $.NSString.stringWithContentsOfFileEncodingError($(T + '/log'), 4, null); return s.isNil() ? '' : s.js; }
  function clear() { $('').writeToFileAtomicallyEncodingError($(T + '/log'), true, 4, null); }
  function check(name, ok, what) { out.push((ok ? 'ok    ' : 'FAIL  ') + name + (ok ? '' : '\n        ' + what)); }
  function has(n) { return log().split('\n').filter(function (l) { return l === n; }).length; }
  var E = T + '/elements', m = make(), a, b, c;
  $.signal(13, 1);
  a = m.elements('cursor', 7); b = m.elements('cursor', 7); check('it is started once and asked twice', a.n === 1 && b.n === 2 && has('starts') === 1 && !has('one cursor 7'), JSON.stringify([a, b]) + log());
  m.soon(E, ['at', 0, 1, 1]); m.soon(E, ['focus', 7]); a = m.elements('focus', 7); b = m.elements('at', 0, 1, 1); check('two questions ahead, taken in the other order', a.args[0] === 'focus' && b.args[0] === 'at' && a.n === 4 && b.n === 3 && !m.open(), JSON.stringify([a, b, m.open()]));
  m.soon(E, ['at', 0, 2, 2]); m.dropEarly(); a = m.elements('at', 0, 2, 2); check('what nobody has taken is out of date: it is asked again', a.n === 6 && !m.open(), JSON.stringify([a, m.open()]));
  m.soon(E, ['list', 'slow']); a = m.elements('cursor', 8); b = m.elements('list', 'slow'); check('a slow answer doesn\'t mix them up', a.args[0] === 'cursor' && b.args[0] === 'list', JSON.stringify([a, b]));
  a = m.elements('list', 'halves'); check('nor one that comes in two pieces', a.args[0] === 'halves', JSON.stringify(a));
  a = m.elements('at', 0, 'die'); check('if it dies over a question, that is asked in the old way', a.one && a.one.join() === 'at,0,die', JSON.stringify(a)); a = m.elements('cursor', 9); check('and then it is started again', a.n === 1 && has('starts') === 2, JSON.stringify(a) + log());
  clear(); a = m.elements('press', 7, 'AXButton', 'Send', 'die'); check('if it dies over a press, nobody presses again', a.error === 'no answer' && !/one press/.test(log()) && has('asked press 7 AXButton Send die') === 1, JSON.stringify(a) + log());
  m.elements('cursor', 1); m.elements('at', 0, 'die'); clear(); a = m.elements('cursor', 2); check('after three deaths, only the old way', a.one && !has('starts'), JSON.stringify(a) + log());
  $('').writeToFileAtomicallyEncodingError($(T + '/broken'), true, 4, null); m = make(); a = m.elements('cursor', 3); check('one that can\'t even start', a.one && a.one.join() === 'cursor,3', JSON.stringify(a)); $.NSFileManager.defaultManager.removeItemAtPathError($(T + '/broken'), null);
  clear(); m = make(); m.elements('cursor', 4); return out.join('\n');
}
EOF
OFFHAND_ELEMENTS=$T/elements /usr/bin/osascript -l JavaScript "$T/run.js" "$F/lib/mac-mcp.js" "$T" > "$T/out" 2> "$T/errors"; cat "$T/out" "$T/errors"
sleep 0.5; [[ $(tail -n 1 "$T/log") == ends ]] && print "ok    it ends with whoever has asked" || { print "FAIL  it is still there"; print FAIL >> "$T/out"; }
grep -q '^FAIL\|rror' "$T/out" "$T/errors" && { print FAIL; exit 1; }; (( $(grep -c '^ok' "$T/out") == 10 )) && print PASS || { print "FAIL: some checks didn't run"; exit 1; }
