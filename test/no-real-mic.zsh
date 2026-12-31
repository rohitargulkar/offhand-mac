# Keeps the tests away from the real microphone, keyboard and shortcuts. Tests read this file with `source`.
# Why: on 2026-12-24 a test was run against an older lib/listen.js that had no test mode. It ignored the stand-ins
# and switched on macOS Dictation in the app in front.
#
# disarm FILE...: each FILE is a test's own copy of lib/listen.js. Cuts the real calls out of it, so that they can't
# happen whatever the rest of the code does. Ends the whole test, before any listener has started, if
#   - the file isn't a copy in a temporary folder,
#   - it is a version without a test mode, or
#   - a real call is still in it afterwards.
# disarmed FILE: true only if that is certain; any trouble with the check counts as no. Asked again right before each start.
# Use both like this, so that the test also ends if this file is empty or cut short: disarm FILE || exit 2
source "${${(%):-%x}:A:h}/refuse.zsh" || return 2   # refuse(): stops the whole test, wherever it is called
real_calls='startDictation|stopDictation|Ironwood|makeKeyAndOrderFront|orderFrontRegardless|\$\.RegisterEventHotKey'
disarm() {
  (( $# )) || refuse "disarm needs a file"
  local file
  for file in "$@"; do
    [[ -f $file && ! -L $file && ${file:A} == (/private/tmp|/private/var/folders)/* ]] || refuse "$file isn't a copy in a temporary folder"
    grep -q '^var REFUSES_REAL_MIC_IN_TESTS = 1;' "$file" || refuse "$file has no safe test mode (an older version?)"
    sed -i '' -E -e "/^ObjC\.bindFunction\('TSM[A-Za-z]*Ironwood/d" \
      -e 's/\$\.NSApplication\.sharedApplication\.startDictation\(/realThing("Dictation", /g' \
      -e 's/\$\.TSM[A-Za-z]*Ironwood[A-Za-z]*\(/realThing("Dictation", /g' \
      -e 's/[A-Za-z]+\.makeKeyAndOrderFront\(/realThing("the keyboard", /g' \
      -e 's/[A-Za-z]+\.orderFrontRegardless/realThing("a window")/g' \
      -e 's/\$\.RegisterEventHotKey\(/realThing("the shortcuts", /g' "$file" || refuse "$file couldn't be changed"
    cat >> "$file" <<'EOJ' || refuse "$file couldn't be changed"
// DISARMED for a test. Whoever gets here in spite of all that is ended at once.
function realThing(name) { log('REFUSED: a test wanted to use ' + name); $.kill(Number($.NSProcessInfo.processInfo.processIdentifier), 9); }
EOJ
    disarmed "$file" || refuse "$file still has a real call: $(grep -oE "$real_calls" "$file" | sort -u | tr '\n' ' ')"
  done
  return 0
}
disarmed() {
  local n
  [[ -n $real_calls && -r $1 ]] && grep -q '^// DISARMED for a test\.' "$1" || return 1
  n=$(grep -v '^ *//' "$1" | grep -cE "$real_calls")
  [[ $n == 0 ]]
}
