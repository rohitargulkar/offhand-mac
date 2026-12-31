#!/bin/zsh
# Puts Offhand on this Mac, or a newer version of it over the old one. Type "zsh " in Terminal, drag this file in, press Return.
# It changes nothing outside your home folder, needs no password, and says what it does. `offhand --uninstall` takes it off again.
[ -n "$ZSH_VERSION" ] || exec /bin/zsh "$0" "$@"
emulate -R zsh; setopt null_glob; umask 022
HERE=${0:A:h}
APP=$HOME/.local/share/offhand BIN=$HOME/.local/bin STATE=$HOME/.offhand
TOOLS=${OFFHAND_EARS_TOOLS:-/Library/Developer/CommandLineTools}            # these three: tests put stand-ins here
OPEN=${OFFHAND_OPEN:-/usr/bin/open} XCODE_SELECT=${OFFHAND_XCODE_SELECT:-/usr/bin/xcode-select}
MACOS=${OFFHAND_MACOS:-$(/usr/bin/sw_vers -productVersion)}

if [[ -t 1 ]]; then off=$'\e[0m' dim=$'\e[2m' bold=$'\e[1m' green=$'\e[32m' yellow=$'\e[33m'; else off="" dim="" bold="" green="" yellow=""; fi
say() { print -r -- "$*"; }
ok() { say "  ${green}✓${off} $*"; }
note() { say "  ${yellow}!${off} $*"; }
step() { say; say "${bold}$1. $2${off}"; }
give_up() { say; say "${yellow}$1${off}"; say "Nothing has been installed. You can start this again at any time."; exit 1; }
[[ -t 0 ]] || { [[ -n ${OFFHAND_ANSWERS:-} ]] || { exec < /dev/tty } 2>/dev/null; }
ask() { local a; print -rn -- "  $1 "; IFS= read -r a || { say; exit 1; }; [[ -t 0 ]] || say; REPLY=${(L)a// /}; }
yes_to() { ask "$1 [y/n]"; while [[ $REPLY != (y|yes|n|no) ]]; do ask "Please type y or n:"; done; [[ $REPLY == y* ]]; }
ours() { [[ -f $1/offhand && -f $1/VERSION && -d $1/lib ]]; }              # a folder that this installer has made

[[ $OSTYPE == darwin* ]] || give_up "Offhand only works on a Mac."
[[ -f $HERE/offhand && -f $HERE/VERSION && -d $HERE/lib && -f $HERE/uninstall.sh ]] || give_up "Some of Offhand's files are missing beside this installer. Unzip the whole file again, and start install.sh from that folder."
(( ${MACOS%%.*} >= 15 )) || give_up "Offhand needs macOS 15 or newer. This Mac has macOS $MACOS."
[[ $HERE != $APP ]] || give_up "This is the installed Offhand itself. Start install.sh from the folder that you have unzipped."

say "${bold}👋 Offhand$(ours $APP && print ', a new version')${off}  ${dim}$(<$HERE/VERSION)${off}"
say "You say or type what you want, and an AI does it on your Mac, with your mouse and keyboard."
say
say "Before you start, you should know:"
say "  • It sees your main screen. While it works on a task, pictures of it go to Anthropic (Claude) or OpenAI (ChatGPT)."
say "  • It clicks and types for real, and an AI makes mistakes. It asks before many risky steps, but it can't notice all of them."
say "  • Text on a website or in a mail could try to trick the AI. Don't let it work alone where money or secrets are."
say "  • It uses your own Claude or ChatGPT plan, and counts against its limits."
say "  • To stop it at any time: push the mouse into the top left corner, or hold Esc."
say
yes_to "Go on?" || give_up "All right."
marked() { /usr/bin/xattr -r "$1" 2>/dev/null | grep -q 'com\.apple\.quarantine'; }   # macOS marks what comes from the internet or by AirDrop, and may then refuse to run it
trusted=0
if marked "$HERE"; then
  say; say "  macOS has marked these files as downloaded, and can't tell who made them. It would refuse to run them."
  yes_to "Do you know and trust the person you got them from? Then I'll take the mark off Offhand's own files." || give_up "Then better don't install it."
  trusted=1
fi

# ---------------------------------------------------------------- 1. the AI. Everybody signs in with the company's own program; this only looks whether that has been done.
step 1 "Your AI"
HOME_STATE=$(mktemp -d "${TMPDIR:-/tmp}/offhand-install.XXXXXX") || give_up "This Mac has no room for a temporary folder."
trap 'rm -rf -- "${HOME_STATE:?}"' EXIT; trap 'exit 1' INT TERM HUP
look() { OFFHAND_STATE=$HOME_STATE /bin/zsh "$HERE/offhand" --accounts; }   # "claude yes|no|missing|old" and "gpt yes|no|missing"
while :; do
  found=$(look); claude=${${(M)${(f)found}:#claude *}#claude } gpt=${${(M)${(f)found}:#gpt *}#gpt }
  case $claude in
    yes) ok "Claude Code is there, and you are signed in." ;;
    old) note "Claude Code is too old for Offhand. In a new Terminal window, type:  claude update" ;;
    no) note "Claude Code is there, but you aren't signed in. In a new Terminal window, type:  claude" ;;
    *) say "  ${dim}– Claude Code isn't on this Mac.${off}" ;;
  esac
  case $gpt in
    yes) ok "ChatGPT's Codex is there, and you are signed in." ;;
    no) note "ChatGPT's Codex is there, but you aren't signed in. Open the ChatGPT app and sign in, or type in a new Terminal window:  codex login" ;;
    *) say "  ${dim}– ChatGPT's Codex isn't on this Mac.${off}" ;;
  esac
  [[ $claude == yes || $gpt == yes ]] && break
  say; say "  Offhand needs one of the two. Set it up yourself, with your own account:"
  [[ $claude == missing ]] && { say "  • ${bold}Claude${off}, with a paid plan such as Pro or Max: https://code.claude.com/docs/en/setup"; say "    Install Claude Code as it says there. Then type  claude  in a new Terminal window, and sign in." }
  [[ $gpt == missing ]] && { say "  • ${bold}ChatGPT${off}: install the ChatGPT app from https://chatgpt.com/download and sign in. Codex comes with it."; }
  ask "Then come back to this window and press Return. (q and Return: stop here)"; [[ $REPLY == q* ]] && give_up "All right."
done
brain=$([[ $claude == yes ]] && print claude || print gpt)
if [[ $claude == yes && $gpt == yes ]]; then
  ask "Which one should Offhand use? Return: Claude. g and Return: ChatGPT."; [[ $REPLY == g* ]] && brain=gpt
fi

# ---------------------------------------------------------------- 2. Apple's tools
step 2 "Apple's Command Line Tools"
have_tools() { [[ -x $TOOLS/usr/bin/swiftc && -d $TOOLS/SDKs/MacOSX.sdk ]]; }
if have_tools; then ok "They are there."; else
  say "  Offhand makes some of its parts on your Mac, and needs these free tools from Apple for that. They take up about 1.5 GB."
  if yes_to "Install them now? A window from Apple opens."; then
    "$XCODE_SELECT" --install > /dev/null 2>&1
    say "  Click Install in Apple's window. This can take 5 to 20 minutes. I'll go on by myself when they are there. (Ctrl+C: stop here)"
    until have_tools; do sleep ${OFFHAND_WAIT:-3}; done; ok "They are there."
  else note "Without them there is no hands-free mode, no round button and no pressing buttons by name. You can start this installer again later."; fi
fi

# ---------------------------------------------------------------- 3. the files
step 3 "Offhand"
mkdir -p "$APP:h" "$BIN" "$STATE" || give_up "Your home folder can't be written to."
if [[ -e $APP || -L $APP ]] && ! ours $APP; then give_up "There is already something else in $APP, so I didn't touch it. Move it away first."; fi
new=$(mktemp -d "$APP:h/offhand-new.XXXXXX") || give_up "The folder $APP:h can't be written to."
trap 'rm -rf -- "${HOME_STATE:?}" "${new:?}"' EXIT
cp -RX "$HERE"/{offhand,lib,VERSION,uninstall.sh,README.md,THIRD-PARTY.md} "$new/" && chmod 755 "$new" "$new/offhand" || give_up "The files couldn't be copied."
[[ -f $HERE/LICENSE ]] && cp -X "$HERE/LICENSE" "$new/"; [[ -d $HERE/docs ]] && cp -RX "$HERE/docs" "$new/"
(( trusted )) && /usr/bin/xattr -dr com.apple.quarantine "$new" 2>/dev/null   # you have said yes to that; the files that you unzipped keep it
for f in "$new/offhand" "$new"/lib/*.zsh; do /bin/zsh -n "$f" 2>/dev/null || give_up "The file ${f:t} is damaged. Download Offhand again."; done
old=""; if [[ -d $APP ]]; then old=$(mktemp -d "$APP:h/offhand-old.XXXXXX") && mv "$APP" "$old/offhand" || give_up "The old version couldn't be moved away."; fi
mv "$new" "$APP" || { [[ -n $old ]] && mv "$old/offhand" "$APP"; give_up "The files couldn't be put in their place."; }
new=$HOME_STATE; [[ -n $old ]] && ours "$old/offhand" && rm -rf -- "${old:?}"
ok "It is in ${APP/#$HOME/~}."
[[ $brain == gpt ]] && print gpt > "$STATE/brain" || rm -f "$STATE/brain"
if have_tools; then
  print -rn -- "  Getting its parts ready (about a minute) … "; bad=()
  for part in elements screen background button voice ears; do ( [[ $part == ears && ${MACOS%%.*} -lt 26 ]] || OFFHAND_STATE=$STATE "$APP/lib/$part" --prepare < /dev/null > /dev/null 2>&1 ) & done; wait
  for part in elements screen background button voice ears; do made=("$STATE"/$part-<->-<->); [[ -n $made || $part == ears && ${MACOS%%.*} -lt 26 ]] || bad+=($part); done
  if (( $#bad )); then say; note "These parts couldn't be made: $bad. Offhand works without them, but not as well. Updating macOS and Apple's tools may help."; else say "done."; fi
fi
link=$BIN/offhand
if [[ -L $link && ${link:A} == $APP/offhand || ! -e $link && ! -L $link ]]; then ln -sfn "$APP/offhand" "$link"; linked=1
else
  note "There is already another command named offhand: $link$([[ -L $link ]] && print " → ${link:A}")"
  if yes_to "Should it start this Offhand from now on?"; then [[ -L $link ]] && ln -sfn "$APP/offhand" "$link" || { mv "$link" "$link.before-offhand" && ln -s "$APP/offhand" "$link" && say "  The old one is now $link.before-offhand."; }; linked=1; else linked=0; fi
fi
start=offhand
if (( ! linked )); then start=${APP/#$HOME/~}/offhand
elif [[ ":$PATH:" != *":$BIN:"* ]]; then
  if [[ -f $HOME/.zprofile ]] && grep -q 'Added by Offhand' "$HOME/.zprofile"; then :
  elif yes_to "So that you can just type offhand, one line has to go into your file ~/.zprofile. Add it?"; then print -r -- $'\nexport PATH="$HOME/.local/bin:$PATH"   # Added by Offhand, so that Terminal finds the command' >> "$HOME/.zprofile"
  else start=${BIN/#$HOME/~}/offhand; fi
fi
[[ $start == offhand ]] && ok "The command  offhand  starts it."

# ---------------------------------------------------------------- 4. how it starts
step 4 "Your microphone"
if (( ${MACOS%%.*} < 26 )); then rm -f "$STATE/starts-quiet" "$STATE/starts-listening"; : > "$STATE/starts-quiet"; say "  Hands-free listening needs macOS 26 or newer. You can type, or hold Cmd + Right Shift and talk."
elif [[ -n $old ]]; then [[ -e $STATE/starts-quiet || -e $STATE/starts-listening ]] || : > "$STATE/starts-listening"   # older versions listened unless you had said no
  ok "It stays as you have set it."
else
  say "  Offhand can listen all the time while its window is open. Your Mac turns speech into text by itself; only the text goes to the AI."
  say "  But whatever is said in the room can be taken for a task."
  if yes_to "Should it listen as soon as you start it?"; then rm -f "$STATE/starts-quiet"; : > "$STATE/starts-listening"; ok "It will. Cmd+Comma switches listening off and on."
  else rm -f "$STATE/starts-listening"; : > "$STATE/starts-quiet"; ok "It won't. Press Cmd+Comma when you want to talk."; fi
fi

# ---------------------------------------------------------------- 5. what macOS has to allow
step 5 "Permissions"
app=${${TERM_PROGRAM:-your terminal app}/Apple_Terminal/Terminal}
perms() { OFFHAND_STATE=$HOME_STATE /bin/zsh "$APP/offhand" --permissions; }  # "screen yes|no" and "control yes|no"
p=$(perms)
if [[ $p == *"screen yes"* && $p == *"control yes"* ]]; then ok "$app may see the screen and use the mouse and keyboard."
else
  say "  macOS has to allow $app two things: to see the screen, and to click and type. Everything else that you run in $app can do that, too, then."
  say "  macOS may ask about that in a window of its own. Choose Open System Settings there."
  [[ -n ${OFFHAND_OPEN:-} ]] || /usr/bin/osascript -l JavaScript "$APP/lib/mac-mcp.js" --doctor > /dev/null 2>&1   # makes macOS ask, and puts the app into both lists
  settings="x-apple.systempreferences:com.apple.settings.PrivacySecurity.extension?Privacy_"
  if [[ $p != *"control yes"* ]]; then ask "Press Return, and the first page opens. Turn $app on there. If it isn't in the list, add it with +:"; "$OPEN" "${settings}Accessibility"; fi
  if [[ $p != *"screen yes"* ]]; then ask "$([[ $p != *'control yes'* ]] && print 'When you have done that, press Return for the second page' || print 'Press Return, and the page opens'). Turn $app on there, too:"; "$OPEN" "${settings}ScreenCapture"; fi
  again=1
fi

say; say "${bold}${green}Offhand is installed.${off}"
if [[ -n ${again:-} ]]; then say "One more thing: quit $app with Cmd+Q and open it again, because macOS only then lets it see the screen. Then type:"
elif [[ ":$PATH:" != *":$BIN:"* && $start == offhand ]]; then say "Open a new $app window, and type:"
else say "To start it, type:"; fi
say; say "    ${bold}$start${off}"; say
say "Try: ${bold}open Notes and write a note that says hello${off}"
say "${dim}Is something not working? Type  $start --doctor.  To take it off again: $start --uninstall${off}"
