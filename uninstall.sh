#!/bin/zsh
# Takes Offhand off this Mac: what install.sh has put there, and nothing else. `offhand --uninstall` starts it.
emulate -R zsh; setopt null_glob
APP=$HOME/.local/share/offhand BIN=$HOME/.local/bin/offhand STATE=$HOME/.offhand
say() { print -r -- "$*"; }
ask() { local a; print -rn -- "$1 [y/n] "; IFS= read -r a || { say; exit 1; }; [[ -t 0 ]] || say; [[ ${(L)a} == (y|yes) ]]; }
[[ -f $APP/offhand && -f $APP/VERSION && -d $APP/lib && ! -e $APP/.git && ! -L $APP ]] || { say "There is no Offhand from install.sh in $APP, so there is nothing to undo."; exit 1; }
for p in "$STATE"/run.*/pid; do kill -0 "$(<$p)" 2>/dev/null && { say "Offhand is still open. Close it with /quit first."; exit 1; }; done
ask "Take Offhand off this Mac?" || { say "All right, nothing has changed."; exit 0; }
for part in offhand-shortcut offhand-mic-key; do   # the two that can start at login, but only if they are from this Offhand
  mine=("$HOME"/Library/LaunchAgents/com.offhand.*.plist)
  [[ -n $mine ]] && grep -q -F "$APP/lib/$part<" $mine && "$APP/lib/$part" off > /dev/null 2>&1
done
[[ -L $BIN && ${BIN:A} == $APP/offhand ]] && rm -f -- "$BIN"
rm -rf -- "${APP:?}"
say "Offhand is gone."
if [[ -d $STATE ]]; then
  say "Your settings, rules and what it remembers are still in ~/.offhand."
  ask "Delete them as well? That can't be undone." && { rm -rf -- "${STATE:?}"; say "Deleted."; }
fi
say "What is left for you: Claude and ChatGPT keep their own conversations, and your terminal app still has the permissions, in System Settings → Privacy & Security."
grep -q 'Added by Offhand' "$HOME/.zprofile" 2>/dev/null && say "One line in ~/.zprofile is from Offhand. It does no harm, and you can delete it."
exit 0
