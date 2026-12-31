#!/bin/zsh
# Tests install.sh, uninstall.sh and share/pack.sh as if on somebody else's Mac: each part has an empty home folder of its own, and stand-ins for
# Claude, ChatGPT, Apple's tools and System Settings. Nothing is installed on this Mac, and no page or window opens.
#   install-test.sh [PART...]      about 20 seconds
emulate -R zsh; setopt null_glob no_bg_nice extended_glob
F=${0:A:h:h}; T=$(mktemp -d "${TMPDIR:-/tmp}/offhand install test.XXXXXX") || exit 1; T=${T:A}   # a path with a space, on purpose
trap 'rm -rf -- "${T:?}"' EXIT
check() { local n=$(( $2 * 20 )); while :; do eval "$3" && { print -r -- "ok    $1"; return 0; }; (( n-- > 0 )) || break; sleep 0.05; done; print -r -- "FAIL  $1"; [[ -s $D/out ]] && tail -n 12 "$D/out" | sed 's/^/        /'; return 1; }
shows() { grep -qF -- "$1" "$D/out"; }

# The folder that somebody has unzipped: what share/pack.sh takes, from this folder as it is now
UNZIPPED="$T/Downloads/Offhand"; mkdir -p "$UNZIPPED/docs"
cp -Rp "$F"/{offhand,install.sh,uninstall.sh,lib,README.md,THIRD-PARTY.md,LICENSE} "$UNZIPPED/" && cp "$F"/docs/{interface.md,how-it-works.md,hand.svg} "$UNZIPPED/docs/" && print "1.0 (test)" > "$UNZIPPED/VERSION" || exit 1

new_mac() {   # new_mac NAME CLAUDE GPT: an empty home folder, and an AI that is: yes, no (not signed in), old or missing
  D=$T/$1; mkdir -p "$D/home" "$D/bin"; export HOME=$D/home D; unset OFFHAND_STATE OFFHAND_BRAIN OFFHAND_MODEL ANTHROPIC_API_KEY OFFHAND_USE_API_KEY
  export OFFHAND_CLAUDE=$D/bin/claude OFFHAND_CODEX=$D/bin/codex OFFHAND_ANSWERS=1 OFFHAND_MACOS=27.3 OFFHAND_WAIT=0.1 PATH=/usr/bin:/bin:/usr/sbin:/sbin TERM_PROGRAM=Apple_Terminal
  export OFFHAND_OPEN=$D/bin/open OFFHAND_XCODE_SELECT=$D/bin/xcode-select OFFHAND_EARS_TOOLS=$D/tools OFFHAND_LAUNCHCTL=/usr/bin/true
  print -r -- $'#!/bin/zsh\nprint -r -- "$*" >> "$D/opened"' > "$D/bin/open"; print -r -- $'#!/bin/zsh\nprint -r -- "$*" >> "$D/asked-apple"; "$D/bin/get-tools"' > "$D/bin/xcode-select"
  cat > "$D/bin/get-tools" <<'EOF'
#!/bin/zsh
mkdir -p "$D/tools/usr/bin" "$D/tools/SDKs/MacOSX.sdk"
print -r -- $'#!/bin/zsh\nwhile (( $# )); do [[ $1 == -o ]] && { print -r -- "#!/bin/zsh" > "$2"; chmod +x "$2"; }; shift; done' > "$D/tools/usr/bin/swiftc"; chmod +x "$D/tools/usr/bin/swiftc"
EOF
  chmod +x "$D"/bin/*; sets_up claude $2; sets_up codex $3
}
sets_up() {   # sets_up claude|codex HOW
  local help="--restricted --replay-user-messages --effort --strict-mcp-config" in=true
  rm -f "$D/bin/$1"; [[ $2 == missing ]] && return; [[ $2 == old ]] && help="--effort"; [[ $2 == no ]] && in=false
  if [[ $1 == claude ]]; then print -r -- $'#!/bin/zsh\nprint -r -- "$*" >> "$D/calls"\ncase "$*" in --help) print -r -- "'$help$'" ;; "auth status") print -r -- \'{"loggedIn":'$in$',"authMethod":"claude.ai","orgName":"Test"}\' ;; esac' > "$D/bin/new"
  else print -r -- $'#!/bin/zsh\nprint -r -- "$*" >> "$D/calls"\n[[ "$*" == "login status" ]] && print "'$([[ $in == true ]] && print Logged in using ChatGPT || print Not logged in)$'"' > "$D/bin/new"; fi
  chmod +x "$D/bin/new"; mv "$D/bin/new" "$D/bin/$1"
}
installs() { print -rl -- "$@" | /bin/zsh "$UNZIPPED/install.sh" > "$D/out" 2>&1; code=$?; }     # installs ANSWERS...
app() { print -r -- "$HOME/.local/share/offhand"; }
nothing_there() { [[ ! -e $(app) && ! -e $HOME/.local/bin/offhand && ! -e $HOME/.zprofile && ! -e $HOME/.offhand ]]; }

fresh_part() (
  check "what GitHub gives as a zip has all that the installer needs" 0 '[[ -s "$F/VERSION" && -f "$F/offhand" && -d "$F/lib" && -f "$F/uninstall.sh" && -s "$F/lib/careful.md" ]]'
  new_mac fresh yes missing; "$D/bin/get-tools"
  cp -Rp "$UNZIPPED" "$D/Offhand"; UNZIPPED=$D/Offhand; xattr -rw com.apple.quarantine "0081;0;Safari;" "$UNZIPPED"
  installs y n; check "files that macOS has marked as downloaded aren't installed if you don't trust them" 0 '(( code == 1 )) && nothing_there'
  installs y y y n "" ""       # go on, trusted, the line for the command, don't listen, the two pages
  check "on a new Mac with Claude, it installs in one go" 0 '(( code == 0 )) && shows "Offhand is installed." && [[ -x $(app)/offhand && -s $(app)/LICENSE && -L $HOME/.local/bin/offhand ]]'
  check "the command starts it, and knows its version" 0 '[[ "$("$HOME/.local/bin/offhand" --version)" == "Offhand 1.0 (test)" ]]'
  check "all six parts are ready" 0 '() { (( $# == 6 )) } "$HOME"/.offhand/(elements|screen|background|button|voice|ears)-<->-<->'
  check "it doesn't listen unless you want that" 0 '[[ -e $HOME/.offhand/starts-quiet ]]'
  check "if you do, its own copy loses the mark, so that macOS lets it run, and the download keeps it" 0 '! xattr -r "$(app)" | grep -q quarantine && xattr "$UNZIPPED/offhand" | grep -q quarantine'
  check "the command is found in a new window" 0 '[[ "$(env -i HOME="$HOME" /bin/zsh -lc "whence -p offhand")" == "$HOME/.local/bin/offhand" ]]'
  check "it opens the two pages for the permissions, or none if they are there" 0 '[[ ! -e $D/opened ]] || (( $(grep -c "Privacy_" "$D/opened") <= 2 ))'
  check "it only looks whether you are signed in, and asks Claude and ChatGPT for nothing else" 0 '[[ -s $D/calls ]] && ! grep -qvxE -- "--help|auth status|login status" "$D/calls"'
)
update_part() (
  new_mac update yes missing; "$D/bin/get-tools"; installs y y y "" ""; check "if you want it to listen from the start, it does" 0 '[[ ! -e $HOME/.offhand/starts-quiet && -e $HOME/.offhand/starts-listening && -x $(app)/offhand ]]'
  print 7 > "$HOME/.offhand/noise"; print "a rule" > "$HOME/.offhand/rules"; print old > "$(app)/lib/left-over.zsh"
  cp -Rp "$UNZIPPED" "$D/Offhand 2"; print "2.0 (test)" > "$D/Offhand 2/VERSION"; UNZIPPED="$D/Offhand 2"
  installs y "" ""
  check "a newer version goes over the old one, without the same questions" 0 '(( code == 0 )) && [[ "$(<"$(app)/VERSION")" == 2.0* && ! -e $(app)/lib/left-over.zsh ]] && ! shows "Should it listen" && ! shows "one line has to go"'
  check "your settings stay" 0 '[[ $(<"$HOME/.offhand/noise") == 7 && $(<"$HOME/.offhand/rules") == "a rule" ]] && (( $(grep -c "Added by Offhand" "$HOME/.zprofile") == 1 ))'
  check "nothing is left of the old one" 0 '() { (( $# == 1 )) } "$HOME"/.local/share/*'
  check "an open window sees the new version" 0 '( OFFHAND_HOME=$(app) LIB=$(app)/lib STATE=$HOME/.offhand; written_at() { stat -f %Fm "$1"; }; source "$(app)/lib/restart.zsh"; watch_version; [[ $VERSION == 2.0* && $VERSION_LOG == */VERSION && -n $VERSION_SEEN ]] )'
)
accounts_part() (
  new_mac nobody missing missing; installs y q; check "without Claude and ChatGPT, it says how to get one, and leaves everything as it was" 0 '(( code == 1 )) && shows "code.claude.com" && shows "chatgpt.com/download" && nothing_there'
  new_mac later no missing; "$D/bin/get-tools"; { print y; sleep 1; sets_up claude yes; print ""; print -l y n "" "" } | /bin/zsh "$UNZIPPED/install.sh" > "$D/out" 2>&1; code=$?
  check "if you sign in meanwhile, it goes on" 0 '(( code == 0 )) && shows "you aren'\''t signed in" && shows "Claude Code is there, and you are signed in." && [[ ! -e $HOME/.offhand/brain ]]'
  new_mac chatgpt missing yes; "$D/bin/get-tools"; installs y y n "" ""; check "with ChatGPT only, Offhand uses ChatGPT" 0 '(( code == 0 )) && [[ $(<"$HOME/.offhand/brain") == gpt ]]'
  check "you can change that later" 0 '"$(app)/offhand" --use claude > /dev/null; [[ ! -e $HOME/.offhand/brain ]] && "$(app)/offhand" --use gpt > /dev/null && [[ $("$(app)/offhand" --use) == *"Now it is gpt."* ]]'
  new_mac both yes yes; "$D/bin/get-tools"; installs y g y n "" ""; check "with both, you choose" 0 '(( code == 0 )) && [[ $(<"$HOME/.offhand/brain") == gpt ]]'
  new_mac too_old old missing; installs y q; check "a Claude Code that is too old is noticed" 0 'shows "claude update" && nothing_there'
)
tools_part() (
  new_mac apple yes missing; installs y y y n "" ""; check "without Apple's tools, it asks Apple's installer, waits for them, and goes on" 0 '(( code == 0 )) && [[ $(<"$D/asked-apple") == --install ]] && () { (( $# == 6 )) } "$HOME"/.offhand/(elements|screen|background|button|voice|ears)-<->-<->'
  new_mac without yes missing; installs y n y n "" ""; check "if you don't want them, it says what is missing, and still works" 0 '(( code == 0 )) && [[ ! -e $D/asked-apple ]] && shows "no round button" && [[ "$("$(app)/offhand" --version)" == *1.0* ]]'
)
careful_part() (
  new_mac no_thanks yes missing; installs n; check "\"no\" at the start changes nothing" 0 '(( code == 1 )) && nothing_there'
  new_mac taken yes missing; "$D/bin/get-tools"; mkdir -p "$(app)"; print mine > "$(app)/mine"; installs y; check "a folder of somebody else with that name stays as it is" 0 '(( code == 1 )) && [[ $(<"$(app)/mine") == mine && ! -e $(app)/offhand && ! -e $HOME/.local/bin/offhand ]]'
  new_mac command yes missing; "$D/bin/get-tools"; mkdir -p "$HOME/.local/bin"; print other > "$HOME/.local/bin/offhand"; installs y n n "" ""
  check "another command named offhand stays, if you want that" 0 '(( code == 0 )) && [[ $(<"$HOME/.local/bin/offhand") == other ]] && shows ".local/share/offhand/offhand"'
  installs y y y "" ""; check "or it is kept under another name" 0 'link=$HOME/.local/bin/offhand; [[ $(<"$link.before-offhand") == other && ${link:A} == $(app)/offhand ]]'
  new_mac old_mac yes missing; OFFHAND_MACOS=14.6 installs y; check "on macOS 14 it says that it can't work there" 0 '(( code == 1 )) && shows "macOS 15 or newer" && nothing_there'
  new_mac mac15 yes missing; "$D/bin/get-tools"; OFFHAND_MACOS=15.6 installs y y "" ""; check "on macOS 15 it works without hands-free listening" 0 '(( code == 0 )) && [[ -e $HOME/.offhand/starts-quiet ]] && ! () { (( $# )) } "$HOME"/.offhand/ears-<->-<-> && ! shows "couldn'\''t be made"'
  new_mac half yes missing; cp -Rp "$UNZIPPED" "$D/Offhand"; UNZIPPED=$D/Offhand; rm -r "${D:?}/Offhand/lib"; installs y; check "if files are missing, it says so" 0 '(( code == 1 )) && shows "Unzip the whole file again" && nothing_there'
)
uninstall_part() (
  new_mac gone yes missing; "$D/bin/get-tools"; installs y y n "" ""; print "a rule" > "$HOME/.offhand/rules"; print keep > "$HOME/.local/bin/other"
  mkdir "$HOME/.offhand/run.abc"; print $$ > "$HOME/.offhand/run.abc/pid"; "$(app)/offhand" --uninstall > "$D/out" 2>&1 <<< $'y\ny'; check "while a window is open, it isn't taken off" 0 'shows "/quit first" && [[ -x $(app)/offhand ]]'
  rm -r "$HOME/.offhand/run.abc"; "$(app)/offhand" --uninstall > "$D/out" 2>&1 <<< n; check "\"no\" keeps it" 0 '[[ -x $(app)/offhand && -L $HOME/.local/bin/offhand ]]'
  "$(app)/offhand" --uninstall > "$D/out" 2>&1 <<< $'y\nn'; check "it goes completely, and your settings can stay" 0 '[[ ! -e $(app) && ! -L $HOME/.local/bin/offhand && $(<"$HOME/.offhand/rules") == "a rule" && $(<"$HOME/.local/bin/other") == keep ]]'
  installs y n "" ""; "$(app)/offhand" --uninstall > "$D/out" 2>&1 <<< $'y\ny'; check "or go as well" 0 '[[ ! -e $(app) && ! -e $HOME/.offhand && -e $HOME/.local/bin/other ]]'
  check "a source folder is never taken off" 0 '[[ ! -e $F/.git ]] || { "$F/offhand" --uninstall > "$D/out" 2>&1 <<< $'\''y\ny'\''; shows "nothing to undo" && [[ -e $F/offhand ]]; }'
)
pack_part() (
  D=$T/pack; mkdir -p "$D/out-folder"; G=/Library/Developer/CommandLineTools/usr/bin/git; R=$D/repo; mkdir "$R"; cp -Rp "$F"/{offhand,install.sh,uninstall.sh,lib,README.md,THIRD-PARTY.md,LICENSE,docs,share,test} "$R/"
  cd "$R" && $G init -q && $G config user.name "Kim Testperson" && $G config user.email "kim.testperson@example.com" && $G add -A && $G commit -qm one || exit 1
  ./share/pack.sh "$D/out-folder" > "$D/out" 2>&1; check "the zip file is made" 0 '() { (( $# == 1 )) } "$D"/out-folder/Offhand-*.zip'
  mkdir "$D/unzipped"; /usr/bin/unzip -q "$D"/out-folder/*.zip -d "$D/unzipped"; check "it has what is needed, and no tests or notes" 0 '[[ -x $D/unzipped/Offhand/install.sh && -x $D/unzipped/Offhand/offhand && -s "$D/unzipped/Offhand/START HERE.txt" && -s $D/unzipped/Offhand/VERSION && -s $D/unzipped/Offhand/LICENSE && ! -e $D/unzipped/Offhand/test && ! -e $D/unzipped/Offhand/.git && ! -e $D/unzipped/Offhand/CONTRIBUTING.md ]] && () { (( $# == 3 )) } "$D"/unzipped/Offhand/docs/*'
  print "# by Kim Testperson" >> lib/words.zsh; ./share/pack.sh "$D/out-folder" > "$D/out" 2>&1; check "not with changes that aren't committed" 0 'shows "NOT made: there are changes"'
  $G commit -qam two; rm "$D"/out-folder/*.zip; ./share/pack.sh "$D/out-folder" > "$D/out" 2>&1; check "not with your name in it" 0 'shows "NOT made: \"Kim" && ! () { (( $# )) } "$D"/out-folder/*.zip'
  $G revert --no-edit HEAD > /dev/null; print '# mail me: somebody@gmail.com' >> lib/words.zsh; $G commit -qam three; ./share/pack.sh "$D/out-folder" > "$D/out" 2>&1; check "nor with a mail address" 0 'shows "something private seems to be in: lib/words.zsh"'
)

parts=(fresh update accounts tools careful uninstall pack) expected=40
(( $# )) && parts=("$@") expected=0
for part in $parts; do { ${part}_part > "$T/$part.result" 2>&1; (( $? > 128 )) && print "FAIL  this part ended early" >> "$T/$part.result"; } & done; wait
for part in $parts; do print "[$part]"; cat "$T/$part.result"; done
passed=$(cat "$T"/*.result | grep -c '^ok')
if grep -q '^FAIL' "$T"/*.result || (( expected && passed != expected )); then print "FAIL: $passed passed$( (( expected )) && print ", $expected expected")"; exit 1; fi
print "PASS: $passed checks"
