#!/bin/zsh
# Tests lib/offhand-mic-key without touching this Mac's keyboard, login items or settings: stand-ins take the
# place of hidutil, launchctl and defaults, and temporary folders that of ~/Library/LaunchAgents.
# The parts run at the same time, each on a pretend Mac of its own.
#   mic-key-test.sh [PART...]     all parts by default; their names are at the end of this file
emulate -R zsh
HERE=${0:A:h}
MIC_KEY=${HERE:h}/lib/offhand-mic-key
WORK=$(mktemp -d "${TMPDIR:-/tmp}/offhand-test.XXXXXX") || exit 1
trap 'chmod -R u+w "$WORK"; rm -rf "$WORK"' EXIT

export OFFHAND_HIDUTIL=$WORK/bin/hidutil OFFHAND_LAUNCHCTL=$WORK/bin/launchctl OFFHAND_DEFAULTS=$WORK/bin/defaults
unset OFFHAND_LOGIN_ITEM_WAIT

# Keys as hidutil numbers them.
MIC_CTRL="51539607759 30064771300"    # 🎤 to right Control: ours
MIC_F18="51539607759 30064771181"     # ours too, from Offhand's first version
MIC_F5="51539607759 30064771134"
CAPS_CTRL="30064771129 30064771296"   # caps lock to left Control
CAPS_RCTRL="30064771129 30064771300"  # caps lock to right Control
A_B="30064771076 30064771077"         # letter A to B

# ---------------------------------------------------------------- the stand-ins

mkdir -p "$WORK/bin"

# One pretend keyboard. Its remaps are "FROM TO" lines in two files: "in-use" is what the keyboard does
# and "reported" is what --get prints. They differ only if macOS refuses a list, as described below.
cat > "$WORK/bin/hidutil" <<'EOF'
#!/bin/zsh -f
print -r -- "$*" >> "$FAKE/hidutil.log"
problem() { print -r -- "hidutil $*" >> "$FAKE/problems"; exit 64; }
mode=$(<"$FAKE/hidutil-mode")
json() { /usr/bin/plutil -extract "$1" raw -o - - <<<"$2"; }

[[ $# == 5 && $1 == property && $2 == --matching && $4 == --[gs]et ]] || problem "got unexpected arguments: $*"
[[ $(json Product "$3") == "Apple Internal Keyboard / Trackpad" && $(json PrimaryUsagePage "$3") == 1 &&
   $(json PrimaryUsage "$3") == 6 ]] || problem "was not limited to the built-in keyboard: $3"

if [[ $4 == --get ]]; then
  [[ $5 == UserKeyMapping ]] || problem "read something else: $5"
  case $mode in
    get-fails) print -u2 "Unable to create client"; exit 1 ;;
    no-keyboard) exit 0 ;;                         # like the real one: no output, and no error either
    garbled) print "RegistryID  Key                   Value"; print "1000008ff   UserKeyMapping   ( { Surprise = 1; } )"; exit 0 ;;
  esac
  print "RegistryID  Key                   Value"
  if [[ ! -e $FAKE/reported ]]; then print "1000008ff   UserKeyMapping   (null)"; exit 0; fi
  print "1000008ff   UserKeyMapping   ("
  pairs=(${(f)"$(<"$FAKE/reported")"})
  for (( i = 1; i <= $#pairs; i++ )); do
    print "        {"
    print "        HIDKeyboardModifierMappingDst = ${pairs[i]#* };"
    print "        HIDKeyboardModifierMappingSrc = ${pairs[i]% *};"
    (( i < $#pairs )) && print "    }," || print "    }"
  done
  print ")"
  exit 0
fi

case $mode in
  set-fails) print -u2 "Unable to create client"; exit 1 ;;
  set-ignored) exit 0 ;;                           # the real one can fail and still exit 0
  second-set-fails) (( $(grep -c -e --set "$FAKE/hidutil.log") > 1 )) && { print -u2 "Unable to create client"; exit 1; } ;;
esac
count=$(json UserKeyMapping "$5") || problem "was given a list it can't read: $5"
pairs=() needs_permission=0
for (( i = 0; i < count; i++ )); do
  from=$(json UserKeyMapping.$i.HIDKeyboardModifierMappingSrc "$5") || problem "was given a remap without a source: $5"
  to=$(json UserKeyMapping.$i.HIDKeyboardModifierMappingDst "$5") || problem "was given a remap without a target: $5"
  pairs+=("$from $to")
  # Apple's rule (IOHIDLibPrivate.c): letters, digits and symbols on the keyboard page.
  key=$(( from & 0xFFFFFFFF ))
  (( from >> 32 == 7 && (key >= 0x04 && key <= 0x27 || key >= 0x2D && key <= 0x38 || key >= 0x54 && key <= 0x57 ||
     key >= 0x59 && key <= 0x64 || key == 0x67) )) && needs_permission=1
done
print -rl -- $pairs > "$FAKE/reported"
if (( needs_permission )) && ! grep -q -x -e "${FAKE_RUN_BY:-terminal}" "$FAKE/input-monitoring" 2>/dev/null; then
  print "Attempt to remap alphanumerics / special characters. If setting fails, ensure Terminal has input monitoring permissions. "
  sleep 0.5   # long enough for anyone looking right now to be fooled by "reported"
else
  print -rl -- $pairs > "$FAKE/in-use"
fi
EOF

# launchd with room for one login item: "loaded" exists while it's loaded, "job-running" while it runs,
# and "job-exit" has its last exit code.
cat > "$WORK/bin/launchctl" <<'EOF'
#!/bin/zsh -f
print -r -- "$*" >> "$FAKE/launchctl.log"
problem() { print -r -- "launchctl $*" >> "$FAKE/problems"; exit 64; }
mode=$(<"$FAKE/launchctl-mode")
domain=gui/$UID label=com.offhand.mic-key
plist() { /usr/bin/plutil -extract "$1" raw -o - "$file"; }

case "$1 $2" in
  "print $domain/$label")
    [[ -e $FAKE/loaded ]] && exit 0
    print -u2 "Bad request."; print -u2 "Could not find service \"$label\" in domain for user gui: $UID"; exit 113 ;;
  "list ")
    [[ $mode == list-fails ]] && exit 1
    print "PID\tStatus\tLabel"; print -- "-\t0\tcom.apple.something.else"
    [[ -e $FAKE/job-running ]] && pid=4242 || pid=-
    [[ -e $FAKE/loaded ]] && print -- "$pid\t$(cat "$FAKE/job-exit" 2>/dev/null || print 0)\t$label"
    exit 0 ;;
  "bootout $domain/$label")
    [[ $mode == bootout-fails ]] && { print -u2 "Boot-out failed: 1: Operation not permitted"; exit 1; }
    [[ -e $FAKE/loaded ]] || { print -u2 "Boot-out failed: 3: No such process"; exit 3; }
    if [[ $mode == slow-bootout ]]; then
      { sleep 0.5; rm -f "$FAKE/loaded"; } > /dev/null 2>&1 &!
      print -u2 "Boot-out failed: 36: Operation now in progress"; exit 36
    fi
    rm -f "$FAKE/loaded" ;;
  "bootstrap $domain")
    file=$3
    [[ $mode == bootstrap-fails-once ]] && { print ok > "$FAKE/launchctl-mode"; refuse=1; }
    if [[ -n $refuse || $mode == bootstrap-fails || -e $FAKE/loaded ]] || ! /usr/bin/plutil -lint -s "$file"; then
      print -u2 "Bootstrap failed: 5: Input/output error"; print -u2 "Try re-running the command as root for richer errors."; exit 5
    fi
    [[ $(plist Label) == $label ]] || problem "was given the wrong label"
    print -r -- "$file" > "$FAKE/loaded"
    rm -f "$FAKE/job-exit"
    [[ $mode == job-blocked ]] && print 126 > "$FAKE/job-exit"   # e.g. macOS won't let it read the script
    if [[ $(plist RunAtLoad) == true && $mode != job-(blocked|never-runs) ]]; then
      args=()
      for (( i = 0; i < $(plist ProgramArguments); i++ )); do args+=("$(plist ProgramArguments.$i)"); done
      # launchd starts it a moment later, on its own and with a bare environment
      touch "$FAKE/job-running"
      { sleep 0.2
        /usr/bin/env -i HOME="$HOME" PATH=/usr/bin:/bin:/usr/sbin:/sbin FAKE="$FAKE" FAKE_RUN_BY=launchd \
          OFFHAND_HIDUTIL="$OFFHAND_HIDUTIL" OFFHAND_LAUNCHCTL="$OFFHAND_LAUNCHCTL" \
          OFFHAND_DEFAULTS="$OFFHAND_DEFAULTS" OFFHAND_LAUNCH_AGENTS="$OFFHAND_LAUNCH_AGENTS" "${args[@]}" > "$FAKE/job.log" 2>&1
        print $? > "$FAKE/job-exit"
        rm -f "$FAKE/job-running"
      } > /dev/null 2>&1 &!
    fi ;;
  *) problem "got unexpected arguments: $*" ;;
esac
EOF

# The two settings that offhand-mic-key looks at. By default this Mac has neither of them saved.
cat > "$WORK/bin/defaults" <<'EOF'
#!/bin/zsh -f
print -r -- "$*" >> "$FAKE/defaults.log"
case "$*" in
  "-currentHost read -g") file=$FAKE/modifier-keys ;;
  "read com.apple.symbolichotkeys AppleSymbolicHotKeys") file=$FAKE/shortcuts ;;
  *) print -r -- "defaults got unexpected arguments: $*" >> "$FAKE/problems"; exit 64 ;;
esac
[[ -e $file ]] && exec cat "$file"
print -u2 "Error: Could not find key"; exit 1
EOF
chmod +x "$WORK/bin/"*

# Both print the way the real `defaults read` does.
modifier_keys_are() {   # modifier_keys_are "FROM TO"...   for the built-in keyboard, in System Settings
  local pair sep="" out="{\n    \"com.apple.keyboard.modifiermapping.1452-641-0\" =     ("
  for pair in "$@"; do
    out+="$sep\n                {\n            HIDKeyboardModifierMappingDst = ${pair#* };\n            HIDKeyboardModifierMappingSrc = ${pair% *};\n        }"
    sep=","
  done
  print -- "$out\n    );\n    \"com.apple.trackpad.version\" = 5;\n}" > "$FAKE/modifier-keys"
}
dictation_shortcut_is() {   # dictation_shortcut_is ENABLED TYPE PARAMETER...
  local enabled=$1 type=$2; shift 2
  local parameters="                ${(j:,\n                :)@}"
  print -- "{\n    15 =     {\n        enabled = 0;\n    };\n    164 =     {\n        enabled = $enabled;\n        value =         {\n            parameters =             (\n$parameters\n            );\n            type = $type;\n        };\n    };\n    17 =     {\n        enabled = 1;\n    };\n}" > "$FAKE/shortcuts"
}

# ---------------------------------------------------------------- the checks

pass_if() {   # pass_if "what should be true" COMMAND...
  local what="$scenario: $1"; shift
  if "$@"; then print -r -- "ok    $what"; return; fi
  print -r -- "FAIL  $what"
  print -r -- "      out: ${out//$'\n'/ | }"; print -r -- "      err: ${err//$'\n'/ | }"; print -r -- "      exit $code, $(state)"
  [[ -e $FAKE/problems ]] && print -r -- "      unexpected: ${(j: | :)${(f)"$(<"$FAKE/problems")"}}"
}
is() { [[ $1 == "$2" ]]; }
has() { [[ $1 == *"$2"* ]]; }
has_no() { [[ $1 != *"$2"* ]]; }
fails() { (( code != 0 )) && [[ -z $out && -n $err ]]; }   # a non-zero exit, with the reason on stderr
works() { (( code == 0 )) && [[ -n $out && -z $err ]]; }

pretend_mac() {   # pretend_mac NAME   its own folder, $D, for everything that a part changes
  D=$WORK/$1; mkdir -p "$D"
  export FAKE=$D/fake HOME="$D/my home"
  export OFFHAND_LAUNCH_AGENTS=$HOME/Library/LaunchAgents
  PLIST=$OFFHAND_LAUNCH_AGENTS/com.offhand.mic-key.plist
  scenario=""
}
test_that() {   # a new scenario, on a Mac with the given "FROM TO" remaps already there
  finish_scenario
  scenario=$1 code=0 out="" err=""; shift
  chmod -R u+w "$OFFHAND_LAUNCH_AGENTS" 2>/dev/null
  rm -rf "$FAKE" "$OFFHAND_LAUNCH_AGENTS"; mkdir -p "$FAKE"
  print ok > "$FAKE/hidutil-mode"; print ok > "$FAKE/launchctl-mode"
  (( $# )) && has_remaps "$@"
}
finish_scenario() { [[ -n $scenario ]] && pass_if "nothing unexpected was asked of the stand-ins" test ! -e "$FAKE/problems"; }

has_remaps() { print -rl -- "$@" > "$FAKE/reported"; cp "$FAKE/reported" "$FAKE/in-use"; }
run() { "$MIC_KEY" "$@" > "$D/out" 2> "$D/err"; ran $?; }
ran() {
  code=$1 out=$(<"$D/out") err=$(<"$D/err")
  while [[ -e $FAKE/job-running ]]; do sleep 0.05; done   # let the login item finish before looking around
}
show() { cat "$1" 2>/dev/null; }
hidutil_is() { print -r -- "$1" > "$FAKE/hidutil-mode"; }
launchctl_is() { print -r -- "$1" > "$FAKE/launchctl-mode"; }

state() {   # the whole pretend Mac, in one line
  local s
  s="remaps: ${${(j:, :)${(f)"$(cat "$FAKE/in-use" 2>/dev/null)"}}:-none}"
  cmp -s "$FAKE/in-use" "$FAKE/reported" || [[ ! -e $FAKE/in-use && ! -s $FAKE/reported ]] || s+=" (reported differently)"
  [[ -e $PLIST ]] && s+="; item file"
  [[ -e $FAKE/loaded ]] && s+="; item loaded"
  print -r -- "$s"
}
ALL_OFF="remaps: none"
ALL_ON="remaps: $MIC_CTRL; item file; item loaded"

# ---------------------------------------------------------------- the parts

on_part() {
  test_that "status, before anything is set up"
  run status
  pass_if "exits 1" is $code 1
  pass_if "says the remap is off" has "$out" "Remap: off"
  pass_if "says there's no login item" has "$out" "Login item: not installed"

  test_that "a fresh on"
  run on
  pass_if "works, and says so" works
  pass_if "gives the undo command" has "$out" "offhand --mic-key off"
  pass_if "mentions no clash" has_no "$out" "Note"
  pass_if "sets up both parts" is "$(state)" "$ALL_ON"
  pass_if "writes a valid plist" /usr/bin/plutil -lint -s "$PLIST"
  pass_if "runs this script with 'apply'" is "$(/usr/bin/plutil -extract ProgramArguments json -o - "$PLIST" | /usr/bin/plutil -extract 0 raw -o - -) $(/usr/bin/plutil -extract ProgramArguments.1 raw -o - "$PLIST")" "$MIC_KEY apply"
  pass_if "runs at login" is "$(/usr/bin/plutil -extract RunAtLoad raw -o - "$PLIST")" true
  pass_if "the login item did the remap itself, silently" is "$(show "$FAKE/job-exit") $(show "$FAKE/job.log")" "0 "
  run status
  pass_if "status exits 0" works

  test_that "on twice"
  run on; run on
  pass_if "works, and says so" works
  pass_if "gives the undo command" has "$out" "offhand --mic-key off"
  pass_if "has one remap and one login item" is "$(state)" "$ALL_ON"
  pass_if "doesn't register the login item again" is "$(grep -c bootstrap "$FAKE/launchctl.log")" 1
}

off_part() {
  test_that "off"
  run on; run off
  pass_if "works, and says so" works
  pass_if "removes both parts" is "$(state)" "$ALL_OFF"
  run status
  pass_if "status exits 1" is $code 1

  test_that "off twice"
  run on; run off; run off
  pass_if "works, and says so" works
  pass_if "leaves nothing behind" is "$(state)" "$ALL_OFF"

  test_that "off when it was never on"
  run off
  pass_if "works, and says so" works
  pass_if "doesn't change the keyboard's list" test ! -e "$FAKE/reported"

  test_that "apply"
  run apply; run apply
  pass_if "says nothing" is "$code$out$err" 0
  pass_if "only does the remap, once" is "$(state) $(grep -c -e --set "$FAKE/hidutil.log")" "remaps: $MIC_CTRL 1"

  test_that "an unknown command, or none"
  run sideways
  pass_if "fails, and says why" fails
  run
  pass_if "fails without a command too, and changes nothing" is "$code $(state)" "2 $ALL_OFF"
}

other_remaps_part() {
  test_that "another remap is kept" "$CAPS_CTRL"
  run on
  pass_if "on works" works
  pass_if "on keeps it" is "$(state)" "remaps: $CAPS_CTRL, $MIC_CTRL; item file; item loaded"
  run off
  pass_if "off works" works
  pass_if "off keeps it" is "$(state)" "remaps: $CAPS_CTRL"
  run apply
  pass_if "apply keeps it" is "$(state)" "remaps: $CAPS_CTRL, $MIC_CTRL"

  test_that "something else already remaps the 🎤 key" "$MIC_F5"
  run on
  pass_if "on refuses, and says why" fails
  pass_if "on leaves it alone" is "$(state)" "remaps: $MIC_F5"
  run status
  pass_if "status exits 1 and says so" is "$code ${${out#*. }%%.*}" "1 Something else remaps the 🎤 key"
  run off
  pass_if "off leaves it alone too" is "$code $(state)" "0 remaps: $MIC_F5"
}

# The remap to F18 that Offhand's first version made counts as Offhand's own.
first_version_part() {
  test_that "the first version's remap" "$CAPS_CTRL" "$MIC_F18"
  run status
  pass_if "status exits 1, and says it's out of date" has "$code $out" "1 Remap: out of date."
  pass_if "status says how to fix it" has "$out" "offhand --mic-key on"
  run apply
  pass_if "apply replaces it, without a word" is "$code$out$err $(state)" "0 remaps: $CAPS_CTRL, $MIC_CTRL"

  test_that "the first version's remap, then on" "$CAPS_CTRL" "$MIC_F18"
  run on
  pass_if "works, and says so" works
  pass_if "replaces it, and keeps the other remap" is "$(state)" "remaps: $CAPS_CTRL, $MIC_CTRL; item file; item loaded"

  test_that "the first version's remap, then off" "$CAPS_CTRL" "$MIC_F18"
  run off
  pass_if "works, and says so" works
  pass_if "removes it, and keeps the other remap" is "$(state)" "remaps: $CAPS_CTRL"

  test_that "the first version's remap, then an on that fails" "$CAPS_CTRL" "$MIC_F18"
  launchctl_is bootstrap-fails
  run on
  pass_if "fails, and says why" fails
  pass_if "puts it back" is "$(state)" "remaps: $CAPS_CTRL, $MIC_F18"

  test_that "the first version's remap and login item"
  run on; has_remaps "$MIC_F18"; run on
  pass_if "on works" works
  pass_if "on only has to replace the remap" is "$(state) $(grep -c bootstrap "$FAKE/launchctl.log")" "$ALL_ON 1"
  has_remaps "$MIC_F18"; run off
  pass_if "off removes both" is "$code $(state)" "0 $ALL_OFF"

  test_that "both versions' remaps at once" "$MIC_F18" "$MIC_CTRL"
  run status
  pass_if "status exits 1, and says it's out of date" has "$code $out" "1 Remap: out of date."
  run apply
  pass_if "apply leaves only the new one" is "$code $(state)" "0 remaps: $MIC_CTRL"
  has_remaps "$MIC_F18" "$MIC_CTRL"; run off
  pass_if "off removes both" is "$code $(state)" "0 $ALL_OFF"

  test_that "the first version's remap next to somebody else's" "$MIC_F18" "$MIC_F5"
  run on
  pass_if "on refuses, and says why" fails
  pass_if "on leaves them alone" is "$(state)" "remaps: $MIC_F18, $MIC_F5"
}

hidutil_fails_part() {
  local mode
  for mode in set-fails set-ignored get-fails no-keyboard garbled; do
    test_that "hidutil fails ($mode)" "$CAPS_CTRL"
    hidutil_is $mode
    run on
    pass_if "on fails, and says why" fails
    pass_if "on changes nothing" is "$(state)" "remaps: $CAPS_CTRL"
    run apply
    pass_if "apply fails, and says why" fails
    pass_if "apply changes nothing" is "$(state)" "remaps: $CAPS_CTRL"
  done

  test_that "hidutil fails halfway through on"
  hidutil_is second-set-fails
  run on
  pass_if "fails, and says why" fails
  pass_if "says how to clean up" has "$err" "offhand --mic-key off"
  hidutil_is ok
  run off
  pass_if "off then cleans up" is "$code $(state)" "0 $ALL_OFF"

  test_that "hidutil fails during off"
  run on; hidutil_is set-fails; run off
  pass_if "fails, and says why" fails
  pass_if "still removes the login item" is "$(state)" "remaps: $MIC_CTRL"
  pass_if "says a restart will do the rest" has "$err" "a restart puts the key back to normal"
}

launchctl_fails_part() {
  test_that "launchctl won't load the login item" "$CAPS_CTRL"
  launchctl_is bootstrap-fails
  run on
  pass_if "on fails, and says why" fails
  pass_if "on undoes the remap, and nothing else" is "$(state)" "remaps: $CAPS_CTRL"

  test_that "launchctl won't unload the login item"
  run on; launchctl_is bootout-fails; run off
  pass_if "off fails, and says why" fails
  pass_if "off still undoes the rest" is "$(state)" "remaps: none; item loaded"

  test_that "launchctl is slow to unload the login item"
  run on; launchctl_is slow-bootout; run off
  pass_if "off waits for it" is "$code $(state)" "0 $ALL_OFF"

  test_that "launchctl won't say how the login item did"
  launchctl_is list-fails
  run on
  pass_if "on goes by the remap alone" works
  pass_if "on sets up both parts" is "$(state)" "$ALL_ON"
}

login_item_fails_part() {
  local mode
  for mode in job-never-runs job-blocked; do
    test_that "the login item can't do its job ($mode)"
    launchctl_is $mode
    OFFHAND_LOGIN_ITEM_WAIT=2 run on   # it gives up after 2 seconds instead of 10
    pass_if "on notices, and says why" fails
    pass_if "on undoes everything" is "$(state)" "$ALL_OFF"
  done

  test_that "on is interrupted"
  launchctl_is job-never-runs
  "$MIC_KEY" on > "$D/out" 2> "$D/err" &
  while [[ ! -e $FAKE/loaded ]] && kill -0 $! 2>/dev/null; do sleep 0.05; done   # it's now waiting for the login item
  kill -TERM $!; wait $!; ran $?
  pass_if "stops, and says so" is "$code ${err%%.*}" "130 Interrupted"
  pass_if "undoes everything" is "$(state)" "$ALL_OFF"

  test_that "the login items folder can't be written to"
  mkdir -p "$OFFHAND_LAUNCH_AGENTS"; chmod 555 "$OFFHAND_LAUNCH_AGENTS"
  run on
  pass_if "on fails, and says why" fails
  pass_if "on undoes the remap" is "$(state)" "$ALL_OFF"
}

# macOS wants the Input Monitoring permission for a list that includes a letter key. Without it, it ignores
# the list but reports it back as if it were in use.
permission_part() {
  test_that "a letter key is remapped too: no permission" "$A_B"
  run on
  pass_if "on notices, and says why" has "$code $err" "1 macOS refused the change"
  pass_if "on changes nothing" is "$(state)" "remaps: $A_B"

  test_that "a letter key is remapped too: only Terminal has the permission" "$A_B"
  print terminal > "$FAKE/input-monitoring"
  run on
  pass_if "on notices that the login item is refused" has "$code $err" "1 The login item couldn't remap"
  pass_if "on says it's about the permission" has "$err" "Input Monitoring"
  pass_if "on undoes everything" is "$(state)" "remaps: $A_B"

  test_that "a letter key is remapped too: both have the permission" "$A_B"
  print -l terminal launchd > "$FAKE/input-monitoring"
  run on
  pass_if "on works" works
  pass_if "on keeps the letter's remap" is "$(state)" "remaps: $A_B, $MIC_CTRL; item file; item loaded"
}

moved_part() {
  local odd before
  test_that "a project path with spaces, then Offhand is moved there"
  run on
  odd="$D/My Projects & <Tools>/free fall/lib/offhand-mic-key"
  mkdir -p "${odd:h}"; cp "$MIC_KEY" "$odd"
  before=$(show "$PLIST"); MIC_KEY=$odd
  run status
  pass_if "status notices the move" is "$code" 1
  launchctl_is bootstrap-fails-once
  run on
  pass_if "if on fails, the old login item is put back" is "$code $(state) $(show "$PLIST")" "1 $ALL_ON $before"
  run on
  pass_if "on works from there" works
  pass_if "on replaces the old login item" is "$(state)" "$ALL_ON"
  pass_if "the plist is valid" /usr/bin/plutil -lint -s "$PLIST"
  pass_if "the plist has the exact path" is "$(/usr/bin/plutil -extract ProgramArguments.0 raw -o - "$PLIST")" "${odd:A}"
  run status
  pass_if "status is happy" works
  run off
  pass_if "off works from there" is "$code $(state)" "0 $ALL_OFF"
}

# Settings that clash with 🎤 as right Control: `on` and `status` mention them, and still work.
clashes_part() {
  local note setting
  test_that "Modifier Keys turns caps lock into Control"
  note="Modifier Keys turns a different key into Control"
  modifier_keys_are "$CAPS_RCTRL"
  run on
  pass_if "on works" works
  pass_if "on mentions it" has "$out" "$note"
  run status
  pass_if "status mentions it, and exits 0" has "$code $err$out" "0 Remap: on."
  pass_if "status mentions it in one line" is "$(grep -c "^Note: .*$note" <<<"$out") $(grep -c "^Note" <<<"$out")" "1 1"

  test_that "Modifier Keys that don't matter"
  modifier_keys_are "$CAPS_CTRL" "30064771300 30064771129" "30064771300 30064771300"   # the last two are right Control itself
  run status
  pass_if "status doesn't mention them" is "$(grep -c "^Remap" <<<"$out") $(grep -c "^Note" <<<"$out")" "1 0"

  test_that "another program turns caps lock into right Control" "$CAPS_RCTRL"
  run on
  pass_if "on works" works
  pass_if "on mentions it" has "$out" "another program turns a different key into right Control"
  pass_if "on keeps it" is "$(state)" "remaps: $CAPS_RCTRL, $MIC_CTRL; item file; item loaded"

  test_that "Dictation starts with Control twice"
  note='two quick taps on it also start Dictation'
  dictation_shortcut_is 1 modifier 262144 18446744073709289471
  run status
  pass_if "status mentions it in one line" is "$(grep -c "^Note: .*$note" <<<"$out") $(grep -c "^Note" <<<"$out")" "1 1"
  run on
  pass_if "on works" works
  pass_if "on mentions it" has "$out" "$note"
  run on
  pass_if "a second on mentions it too" has "$code $out" "$note"
  run status
  pass_if "status exits 0 all the same" works
  pass_if "nobody changes the setting" is "$(grep -c -v -w read "$FAKE/defaults.log")" 0

  # Off, but with Control still in it; Fn twice; right Command twice; Control+Space.
  for setting in "0 modifier 262144 18446744073709289471" "1 modifier 8388608 18446744073701163007" \
                 "1 modifier 1048592 18446744073708503023" "1 standard 32 49 262144"; do
    test_that "a Dictation shortcut that doesn't matter ($setting)"
    dictation_shortcut_is ${=setting}
    run status
    pass_if "status doesn't mention it" is "$(grep -c "^Remap" <<<"$out") $(grep -c "^Note" <<<"$out")" "1 0"
  done
}

# ---------------------------------------------------------------- run them

# Every part and its number of checks, so that one that stops halfway can't look like a pass.
typeset -A expected=(on 19 off 16 other_remaps 11 first_version 24 hidutil_fails 33 launchctl_fails 11
                      login_item_fails 12 permission 10 moved 9 clashes 26)
parts=(${(ok)expected}); (( $# )) && parts=("$@")
for part in $parts; do
  (( ${+expected[$part]} )) || { print -r -- "There is no part called $part. The parts are: ${(okj:, :)expected}"; exit 1; }
done

# The parts change things, so none of them starts unless the stand-ins are really the ones being used.
pretend_mac "dry run"; test_that "status"; run status
if [[ ! -s $FAKE/hidutil.log || ! -s $FAKE/launchctl.log || ! -s $FAKE/defaults.log ]]; then
  print "FAIL  The stand-ins aren't being used, so nothing was tested."; exit 1
fi

for part in $parts; do { pretend_mac $part; ${part}_part; finish_scenario; } > "$WORK/$part.result" 2>&1 & done
wait

integer passed=0 failed=0 ran
for part in $parts; do
  print -r -- "[$part]"; cat "$WORK/$part.result"
  passed+=$(grep -c '^ok ' "$WORK/$part.result"); ran=$(grep -c -E '^(ok|FAIL) ' "$WORK/$part.result")
  if (( ran != expected[$part] )); then print -r -- "FAIL  $part: $ran checks ran, instead of $expected[$part]"; failed+=1; fi
  failed+=$(grep -c '^FAIL ' "$WORK/$part.result")
done
if (( failed || ! passed )); then print "FAILED: $failed, passed: $passed"; exit 1; fi
print "PASS: all $passed checks"
