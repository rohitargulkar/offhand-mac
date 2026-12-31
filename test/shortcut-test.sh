#!/bin/zsh
# Tests lib/starter.js and lib/offhand-shortcut without touching this Mac's keys, screen, login items or Terminal.
# Stand-ins take the place of launchctl, ~/Library/LaunchAgents, `open` with Terminal, and the Offhand window. The
# starter runs in its test mode. To be safe, and to check that mode, the calls that would take the shortcut or
# show the note are cut out of the copy that is tested: they only write "REAL" in its log, and that is a failure.
#   shortcut-test.sh [PART...]     all parts by default; their names are at the end of this file
emulate -R zsh
setopt no_bg_nice
typeset -F SECONDS   # with fractions
HERE=${0:A:h}
WORK=$(mktemp -d "${TMPDIR:-/tmp}/offhand-shortcut.XXXXXX") || exit 1; WORK=${WORK:A}
trap 'pkill -f -- "$WORK/" ; rm -rf "$WORK"' EXIT   # everything that this test starts has $WORK in its command line
unset OFFHAND_STATE OFFHAND_STARTER_WAIT OFFHAND_LOGIN_ITEM_WAIT

F=$WORK/offhand   # each part gets a copy of this folder
mkdir -p "$F/lib" "$WORK/bin"
cp "${HERE:h}/lib/offhand-shortcut" "$F/lib/"
{ sed -E -e 's/\$\.(RegisterEventHotKey|UnregisterEventHotKey|CGSessionCopyCurrentDictionary)\(/real("\1", /g' \
    -e 's/panel\.orderFrontRegardless/real("window")/' "${HERE:h}/lib/starter.js"
  print 'function real(name) { log("REAL " + name); return 0; }'
} > "$F/lib/starter.js"

# ---------------------------------------------------------------- the stand-ins

# An Offhand window. Its listener writes its process ID and then lives on in osascript, like lib/listen.js.
cat > "$F/offhand" <<'EOF'
#!/bin/zsh -f
print -r -- "$*" >> "$FAKE/offhand.log"
[[ $(<"$FAKE/offhand-mode") == fails ]] && exit 1
print -rn -- $$ > "$FAKE/state/listener"
exec /usr/bin/osascript -l JavaScript -e 'function run() { delay(60) }' "$FAKE/"
EOF

cat > "$WORK/bin/open" <<'EOF'
#!/bin/zsh -f
print -r -- "$*" >> "$FAKE/open.log"
[[ $(<"$FAKE/open-mode") == fails ]] && { print -u2 "Unable to find application named 'Terminal'"; exit 1; }
[[ $# == 4 && -x $4 ]] && /usr/bin/env -i HOME="$HOME" PATH=/usr/bin:/bin FAKE="$FAKE" "$4" > /dev/null 2>&1 &!
EOF

# launchd with room for one login item: "loaded" exists while it's loaded, "job" has its process ID, "job-exit" how it ended.
cat > "$WORK/bin/launchctl" <<'EOF'
#!/bin/zsh -f
print -r -- "$*" >> "$FAKE/launchctl.log"
mode=$(<"$FAKE/launchctl-mode") domain=gui/$UID label=com.offhand.shortcut
plist() { /usr/bin/plutil -extract "$1" raw -o - "$file"; }
lives() { kill -0 $(<"$FAKE/job"); } 2>/dev/null
case "$1 $2" in
  "print $domain/$label") [[ -e $FAKE/loaded ]] || { print -u2 "Could not find service"; exit 113; } ;;
  "list ")
    print "PID\tStatus\tLabel"; print -- "-\t0\tcom.apple.something.else"
    [[ -e $FAKE/loaded ]] || exit 0
    if lives; then print -- "$(<"$FAKE/job")\t0\t$label"; else print -- "-\t$(cat "$FAKE/job-exit")\t$label"; fi ;;
  "bootout $domain/$label")
    [[ $mode == bootout-fails ]] && { print -u2 "Boot-out failed: 1: Operation not permitted"; exit 1; }
    kill $(<"$FAKE/job") 2>/dev/null; while lives; do sleep 0.02; done
    rm -f "$FAKE/loaded" ;;
  "bootstrap $domain")
    file=$3
    [[ $mode == bootstrap-fails-once ]] && { print ok > "$FAKE/launchctl-mode"; mode=bootstrap-fails; }
    if [[ $mode == bootstrap-fails || -e $FAKE/loaded || $(plist Label) != $label ]] || ! /usr/bin/plutil -lint -s "$file"; then
      print -u2 "Bootstrap failed: 5: Input/output error"; exit 5
    fi
    touch "$FAKE/loaded"; rm -f "$FAKE/job-exit"
    args=(); for (( i = 0; i < $(plist ProgramArguments); i++ )); do args+=("$(plist ProgramArguments.$i)"); done
    [[ $(plist RunAtLoad) == true ]] || args=(/usr/bin/true)
    [[ $mode == job-blocked ]] && args=(/bin/sh -c 'exit 126')   # e.g. macOS won't let it read the file
    # It gets a bare environment, so without OFFHAND_STATE.
    { /usr/bin/env -i HOME="$HOME" PATH=/usr/bin:/bin:/usr/sbin:/sbin FAKE="$FAKE" OFFHAND_OPEN="${0:h}/open" \
        OFFHAND_STARTER_TEST="$FAKE/request" "${args[@]}" > /dev/null 2>&1 & print $! > "$FAKE/job"; wait $!; print $? > "$FAKE/job-exit"; } > /dev/null 2>&1 &!
    until [[ -s $FAKE/job ]]; do sleep 0.02; done ;;
  *) print -r -- "launchctl got unexpected arguments: $*" >> "$FAKE/problems"; exit 64 ;;
esac
EOF
chmod +x "$F/offhand" "$WORK/bin/"*

# ---------------------------------------------------------------- the checks

pretend_mac() {   # its own folder, $FAKE, for everything that a part changes
  export FAKE=$WORK/$1 HOME="$WORK/$1/my home"; STATE=$FAKE/state LOG=$FAKE/state/starter.log
  F="$FAKE/My Tools & <It's>/free fall"   # everything that may go wrong in a path
  mkdir -p "$STATE" "$HOME" "${F:h}"; cp -R "$WORK/offhand" "$F"; ln -s "$F" "$FAKE/link"
  code="" out="" err=""
  print ok | tee "$FAKE/open-mode" "$FAKE/offhand-mode" > "$FAKE/launchctl-mode"
}
seen() { grep -cE -- "$1" "${2:-$LOG}" 2>/dev/null || true; }   # how many lines of the log say this
opened() { print -r -- $(( $(seen . "$FAKE/open.log") )); }       # how often Terminal was asked to open something
within() { local -F end=$(( SECONDS + $1 )); while true; do eval "$2" 2>/dev/null && return 0; (( SECONDS < end )) || return 1; sleep 0.02; done; }
result() {
  if (( ! $1 )); then print -r -- "ok    $2"; return; fi
  print -r -- "FAIL  $2"; tail -n 8 "$LOG" 2>/dev/null | sed 's/^/        /'; [[ -n $code ]] && print -r -- "        exit $code: $out$err"
}
check() { within ${3:-1} "$2"; result $? "$1"; }                  # check WHAT CONDITION [SECONDS]: it's true by then
stays() { ! within $3 "! { $2; }"; result $? "$1"; }              # stays WHAT CONDITION SECONDS: it's true all that time
do_() { print -r -- "$1" > "$FAKE/word" && mv -f "$FAKE/word" "$FAKE/request"; within 2 '[[ ! -e $FAKE/request ]]'; sleep 0.1; }   # so that two in a row don't look like one

starter() {   # a starter by itself, without the login item; a new window may take 1.5 seconds
  OFFHAND_STARTER_TEST=$FAKE/request OFFHAND_STARTER_WAIT=1500 OFFHAND_OPEN=$WORK/bin/open \
    /usr/bin/osascript -l JavaScript "$F/lib/starter.js" "$STATE" "$F/offhand" 2>> "$LOG" &
  within 5 '(( $(seen ready) ))' || print "FAIL  the starter didn't get going"
}
window() {   # somebody opens an Offhand window: $window is its listener
  /usr/bin/osascript -l JavaScript -e 'function run() { delay(60) }' "$FAKE/" & window=$!
  within 2 '[[ $(ps -o comm= -p $window) == *osascript ]]'
  print -rn -- $window > "$STATE/listener"
}
close_window() { rm -f "$STATE/listener"; kill ${1:-$window} 2>/dev/null; }

# ---------------------------------------------------------------- the parts

# Who has the shortcut, and what counts as a press.
keys_part() {
  local i tries n
  starter
  check "without a window, it takes the shortcut" '(( $(seen "waiting for the shortcut") == 1 ))'
  window
  check "it gives the shortcut up within a second of a window opening" '(( $(seen "an Offhand window has the shortcut") == 1 ))' 1
  do_ press; stays "then the shortcut is none of its business" '(( $(opened) == 0 ))' 0.4
  close_window; check "it takes the shortcut back within a second of the window closing" '(( $(seen "waiting for the shortcut") == 2 ))' 1

  for i in 1 2 3; do   # it still has the shortcut when these come, but so does the window
    tries=$i; window; do_ press
    within 1 '(( $(seen "an Offhand window has the shortcut") == i + 1 ))'; (( i < 3 )) && { close_window; within 3 '(( $(seen "waiting for the shortcut") == i + 2 ))'; }
  done
  result $(( tries != 3 || $(opened) )) "a press just as a window opens is left to the window"

  n=$(seen "waiting for the shortcut")   # two windows: the newest closes, and the other one takes over about a second later
  local other=$window; window; mkdir "$STATE/run.other"
  close_window; sleep 1.2; print -rn -- $other > "$STATE/listener"
  stays "when one of two windows closes, it stays out of the way" '(( $(seen "waiting for the shortcut") == n ))' 0.6
  kill -9 $other; check "a window that crashed no longer counts" '(( $(seen "waiting for the shortcut") == n + 1 ))' 4

  /bin/sleep 30 & print -rn -- $! > "$STATE/listener"
  stays "a number in an old file that now belongs to another program doesn't count" '(( $(seen "an Offhand window has the shortcut") == 4 ))' 1.2
  rm -f "$STATE/listener"; kill $!

  do_ lock; do_ press; stays "at the lock screen, nothing starts" '(( $(opened) == 0 ))' 0.3
  do_ unlock; do_ press; check "after unlocking, it does" '(( $(opened) == 1 && $(seen "Offhand is there") == 1 ))' 2
}

# From the press to the new window, or to the note that there is none.
start_part() {
  starter
  do_ press; check "Cmd+Comma shows the note at once" '(( $(seen "note: 👋 Starting Offhand…") == 1 ))' 0.2
  check "it asks for Terminal, in the background" '[[ "$(<"$FAKE/open.log")" == "-g -a Terminal $STATE/Offhand.command" ]]'
  check "Terminal runs Offhand in hands-free mode" '[[ "$(<"$FAKE/offhand.log")" == --hands-free ]]'
  check "the file for Terminal is only yours, and leaves nothing in between" \
    '[[ $(stat -f %Lp "$STATE/Offhand.command") == 700 && $(tail -1 "$STATE/Offhand.command") == "exec "*" --hands-free" ]]'
  check "the note goes when the window is there" '(( $(seen "note: gone") == 1 && $(seen "an Offhand window has the shortcut") == 1 ))'
  close_window $(<"$STATE/listener"); within 3 '(( $(seen "waiting for the shortcut") == 2 ))'

  print fails > "$FAKE/offhand-mode"
  do_ press; do_ press; do_ press; stays "while it starts, more presses do nothing" '(( $(opened) == 2 ))' 0.8
  check "if no window comes, the note says so" '(( $(seen "note: .*didn’t start. Its Terminal window may say why") == 1 ))' 2
  print fails > "$FAKE/open-mode"
  do_ press; check "after that it can be tried again; if Terminal doesn't open, the note says so" '(( $(opened) == 3 && $(seen "note: .*Terminal didn’t open") == 1 ))'
  print ok | tee "$FAKE/open-mode" > "$FAKE/offhand-mode"

  print "echo mine" > "$STATE/Offhand.command"
  do_ press; check "it doesn't replace a file that isn't Offhand's" '(( $(seen "note: .*couldn’t write") == 1 && $(opened) == 3 )) && [[ $(<"$STATE/Offhand.command") == "echo mine" ]]'
  mv "$STATE" "$FAKE/old"; LOG=$FAKE/old/starter.log   # somebody cleaned up
  do_ press; check "it works even if its folder was deleted" '(( $(opened) == 4 && $(seen "Offhand is there") == 2 ))' 2
}

# The login item. Each scenario begins and ends with nothing in place.
run() { out=$("$F/lib/offhand-shortcut" "$@" 2> "$FAKE/err"); code=$? err=$(<"$FAKE/err"); }
items() {   # what is in place, in one line
  local s=""
  [[ -e $PLIST ]] && s+="file "; [[ -e $FAKE/loaded ]] && s+="loaded "
  pgrep -f -- "starter.js $STATE " > /dev/null && s+="running "
  [[ -n $(ls -A "$STATE" | grep -v '^listener$') ]] && s+="leftovers "
  print -r -- "${s:-nothing}"
}
says() { [[ $code == $1 && "$out$err" == *$2* && ( ($1 == 0 || -n $3) && -z $err || $1 != 0 && -z $3 && -z $out ) ]]; }   # says CODE TEXT [out]: on stdout if it worked
item_part() {
  export OFFHAND_LAUNCHCTL=$WORK/bin/launchctl OFFHAND_LAUNCH_AGENTS=$HOME/Library/LaunchAgents OFFHAND_STATE=$STATE
  PLIST=$OFFHAND_LAUNCH_AGENTS/com.offhand.shortcut.plist; local before all="file loaded running leftovers "
  run status; check "status before anything: off" 'says 1 "Shortcut: off" out'
  run off; check "off when it was never on" 'says 0 "nothing to undo" && [[ $(items) == nothing ]]'
  run sideways; check "an unknown command does nothing" 'says 2 "Use one of" && [[ $(items) == nothing ]]'

  run on; check "on works, says how to undo it, and the starter runs" 'says 0 "offhand --shortcut off" && [[ $(items) == $all ]]'
  check "the login item has the exact path" '[[ $(plutil -extract ProgramArguments json -o - "$PLIST" | plutil -extract 0 raw -o - -) == "$F/lib/offhand-shortcut" ]]'
  check "it comes back after a crash, but not without end" '[[ $(plutil -extract KeepAlive json -o - "$PLIST") == "{\"Crashed\":true}" ]]'
  run status; check "status: on" 'says 0 "Shortcut: on"'
  run on; check "a second on is harmless" 'says 0 "already on" && [[ $(items) == $all && $(seen bootstrap "$FAKE/launchctl.log") == 1 ]]'
  out=$("$FAKE/link/lib/offhand-shortcut" status 2>&1); code=$?; check "it's the same through a symbolic link" 'says 0 "Shortcut: on"'
  do_ press; check "the login item's starter starts this Offhand" '[[ "$(<"$FAKE/offhand.log")" == --hands-free ]] && (( $(seen "Offhand is there") == 1 ))' 3
  kill $(<"$FAKE/job"); within 1 '[[ -s $FAKE/job-exit ]]'
  run status; check "status notices if the starter has stopped" 'says 1 "has stopped" out'
  run on; check "on starts it again" 'says 0 "Cmd+Comma now opens" && [[ $(items) == $all ]]'

  mv "$FAKE/My Tools & <It's>" "$FAKE/new & place"; F="$FAKE/new & place/free fall"
  run status; check "status notices that Offhand was moved" 'says 1 "Offhand was moved" out'
  before=$(<"$PLIST"); print bootstrap-fails-once > "$FAKE/launchctl-mode"
  run on; check "if the repair fails, the old login item is put back" 'says 1 "put everything back" && [[ $(<"$PLIST") == $before && $(items) == "file loaded "* ]]'
  run on; check "on repairs it" 'says 0 "Cmd+Comma now opens" && [[ $(items) == $all && $(<"$PLIST") == *"new &amp; place/free fall/lib/offhand-shortcut<"* ]]'
  close_window $(<"$STATE/listener"); within 3 '(( $(seen "waiting for the shortcut") ))'
  do_ press; check "and it starts the moved Offhand" '(( $(seen . "$FAKE/offhand.log") == 2 ))' 2
  print bootout-fails > "$FAKE/launchctl-mode"; run off; check "if macOS doesn't unload it, off says so" 'says 1 "didn'\''t unload"'
  print ok > "$FAKE/launchctl-mode"; run off; check "off works, and leaves nothing behind" 'says 0 "The shortcut is off" && [[ $(items) == nothing ]]'

  print bootstrap-fails > "$FAKE/launchctl-mode"; run on
  check "if macOS refuses the login item, on says so and undoes everything" 'says 1 "didn'\''t accept" && [[ $(items) == nothing ]]'
  print job-blocked > "$FAKE/launchctl-mode"; run on
  check "if the login item can't run, on says so and undoes everything" 'says 1 "didn'\''t get going" && [[ $(items) == nothing ]]'
  print ok > "$FAKE/launchctl-mode"; mkdir -p "${PLIST:h}"; print "somebody else's" > "$PLIST"; run on
  check "on leaves a file alone that isn't Offhand's" 'says 1 "Nothing was changed" && [[ $(<"$PLIST") == "somebody else'\''s" && $(items) == "file " ]]'
  run off; check "and so does off" 'says 1 "left it alone" && [[ $(<"$PLIST") == "somebody else'\''s" ]]'
}

# ---------------------------------------------------------------- run them

typeset -A expected=(keys 10 start 10 item 22)   # the number of checks, so that a part that stops halfway can't look like a pass
parts=(${(ok)expected}); (( $# )) && parts=("$@")
for part in $parts; do
  (( ${+expected[$part]} )) || { print -r -- "There is no part called $part. The parts are: ${(okj:, :)expected}"; exit 1; }
done
if (( $(grep -c 'real("' "$F/lib/starter.js") != 4 )); then print "FAIL  The test no longer fits lib/starter.js, so nothing was tested."; exit 1; fi

for part in $parts; do { pretend_mac $part; ${part}_part; } > "$WORK/$part.result" 2>&1 & done
wait
integer passed=0 failed=0 ran
for part in $parts; do
  print -r -- "[$part]"; cat "$WORK/$part.result"
  ran=$(grep -c -E '^(ok|FAIL) ' "$WORK/$part.result"); passed+=$(grep -c '^ok ' "$WORK/$part.result"); failed+=$(grep -c '^FAIL ' "$WORK/$part.result")
  if (( ran != expected[$part] )); then print -r -- "FAIL  $part: $ran checks ran, instead of $expected[$part]"; failed+=1; fi
done
if grep -r -q -w REAL "$WORK"/*/state "$WORK"/*/old 2>/dev/null; then print "FAIL  In test mode, the starter used the real keys or the screen."; failed+=1; fi
if (( failed || ! passed )); then print "FAIL: $failed of $(( passed + failed )) checks"; exit 1; fi
print "PASS: all $passed checks"
