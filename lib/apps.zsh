# Which apps and websites Offhand may use. Read by ../offhand with `source`; only functions here, nothing runs.
#
# The rules are lines in the file "apps": "yes app Notes", "no app Robinhood", "no site robinhood.com", "ask on". lib/mac-mcp.js looks
# at them before each action, and adds a line when you click Yes. The AI can't change them, and no voice can take a lock away.

apps_with() { [[ -s $STATE/apps ]] && grep -i -- "^$1 " "$STATE/apps" | cut -d" " -f3-; }   # apps_with "no app"
change_apps() {   # change_apps ADD REMOVE...: whole lines, any case
  local add=$1 line drop=0; shift
  local -a keep=()
  mkdir -p "$STATE" || return 1
  [[ -s $STATE/apps ]] && for line in "${(@f)$(<"$STATE/apps")}"; do
    [[ -z $line || ${(L)line} == ${(L)add} ]] && continue
    drop=0; for gone; do [[ ${(L)line} == ${(L)gone} ]] && drop=1; done
    (( drop )) || keep+=("$line")
  done
  [[ -n $add ]] && keep+=("$add")
  if (( $#keep )); then print -rl -- "${(@)keep}" > "$STATE/apps.tmp"; else : > "$STATE/apps.tmp"; fi
  mv -f "$STATE/apps.tmp" "$STATE/apps"
}
lock_kind() {   # lock_kind NAME: sets KIND (app or site) and WHAT; fails if it is neither a website nor an app that is installed
  emulate -L zsh; setopt extended_glob
  local name=${${1##[[:space:]]#}%%[[:space:].!]#} app
  KIND="" WHAT=""
  if [[ $name == *.[a-zA-Z]* && $name != *" "* ]]; then KIND=site WHAT=${${${(L)name#http*://}#www.}%%/*}
  elif app=$(find_app "$name"); then KIND=app WHAT=$app
  else return 1; fi
}
LOCKED_NOTE=""   # what the AI should hear about it, in the middle of a task
LAST_LOCK=""     # the newest lock, if no rule has come after it: "forget that rule" then means this one
lock_it() {   # lock_it NAME
  setopt local_options extended_glob
  local name=$1
  LOCKED_NOTE=""
  [[ -n ${name//[[:space:]]/} ]] || { say "Like this: /lock Robinhood, or /lock robinhood.com. /unlock takes it back, and /apps shows the list."; return 2; }
  if ! lock_kind "$name"; then KIND=site WHAT=${${(L)name}//[[:space:]]##/ }; say "${c_dim}No app of that name is installed, so this locks websites with \"$WHAT\" in their address or title.${c_off}"; fi
  change_apps "no $KIND $WHAT" "yes $KIND $WHAT" || return 1
  LAST_LOCK=$WHAT
  LOCKED_NOTE="(I have just locked \"$WHAT\": don't use it any more.) "
  say "🔒 Locked: $WHAT. Offhand can't click or type there any more, whatever the AI wants. /unlock $WHAT takes it back."
  bubble end "🔒 Locked: $WHAT"
}
unlock_it() {   # unlock_it NAME: only typed
  setopt local_options extended_glob
  local name=${1##[[:space:]]#} line hit=0
  name=${${${(L)name%%[[:space:]]#}#http*://}#www.}
  for line in "${(@f)$(grep -i "^no " "$STATE/apps" 2>/dev/null)}"; do
    [[ -n $name && ( ${(L)${line#no * }} == $name || ${(L)${line#no * }} == *" $name" ) ]] && { change_apps "" "$line"; say "🔓 Unlocked: ${line#no * }. Offhand may use it again."; hit=1; }
  done
  (( hit )) || { say "That isn't locked."; show_apps; return 1; }
}
still_locked() {   # still_locked NAME: is that, or an app with this word in its name, locked? Sets WHAT.
  local line name=${(L)1}
  for line in ${(f)"$(apps_with 'no app')"} ${(f)"$(apps_with 'no site')"}; do
    [[ -n $name && ( ${(L)line} == $name || " ${(L)line} " == *" $name "* || ${(L)line} == $name.* ) ]] && { WHAT=$line; return 0; }
  done
  return 1
}
by_typing() { say "🔒 $1 is locked, which is more than a rule. Only you can unlock it, by typing: /unlock $1"; bubble end "🔒 To unlock $1, type /unlock $1"; }
locks_stay() {
  local -a no=(${(f)"$(apps_with 'no app')"} ${(f)"$(apps_with 'no site')"})
  (( $#no )) && say "🔒 Still locked: ${(j:, :)no}. /unlock takes that back."
  return 0
}
asks_first() { grep -qi '^ask on$' "$STATE/apps" 2>/dev/null; }   # only if you want it to
show_apps() {
  local -a no=(${(f)"$(apps_with 'no app')"} ${(f)"$(apps_with 'no site')"}) yes=(${(f)"$(apps_with 'yes app')"})
  (( $#no )) && { say "Locked, never used:"; print -rl -- "  🔒 "$^no; } || say "Nothing is locked. /lock Robinhood locks an app, /lock robinhood.com a website."
  (( $#yes )) && asks_first && say "You have said Yes to: ${(j:, :)yes}"
  asks_first && say "${c_dim}Offhand asks before it uses any other app for the first time. /apps ask off stops that, /apps forget Notes asks again for one.${c_off}" ||
    say "${c_dim}Offhand uses all other apps without asking. /apps ask on changes that.${c_off}"
}
set_apps() {   # /apps [ask on|off | forget NAME]
  setopt local_options extended_glob
  local s=${${1##[[:space:]]#}%%[[:space:]]#}
  case ${(L)s} in
    "") show_apps ;;
    "ask on") change_apps "ask on" "ask off"; show_apps ;;
    "ask off") change_apps "" "ask off" "ask on"; show_apps ;;
    "forget "*) local app=${s#* }; app=$(find_app "$app" || print -r -- "$app"); change_apps "" "yes app $app"; say "Offhand will ask again before it uses $app." ;;
    *) say "Like this: /apps, /apps ask on, /apps forget Notes. /lock and /unlock lock an app or a website."; return 2 ;;
  esac
}
lock_words() {   # lock_words LINE: "never touch Robinhood", "lock Chrome": sets TO_LOCK. Only if it is clear which app or website that is.
  emulate -L zsh
  local s=$(plain_words "$1") name=""
  TO_LOCK="" TO_UNLOCK=""
  if [[ $s =~ "^(never|don't ever|do not ever) (touch|use|open|go on|go into) (my |the )?(.+)$" ]]; then name=$match[4]
  elif [[ $s =~ '^lock (my |the )?(.+)$' ]]; then name=$match[2]
  elif [[ $s =~ '^unlock (my |the )?(.+)$' ]]; then lock_kind "${match[2]% app}" && grep -qi "^no $KIND $WHAT$" "$STATE/apps" 2>/dev/null && { TO_UNLOCK=$WHAT; return 0; }; return 1
  else return 1; fi
  name=${${name% app}% website}
  lock_kind "$name" && TO_LOCK=$WHAT
}
locks_text() {   # for the AI, so that it doesn't even try
  local -a no=(${(f)"$(apps_with 'no app')"} ${(f)"$(apps_with 'no site')"})
  (( $#no )) && print -r -- "The user has locked these apps and websites, so you can't use them: ${(j:, :)no}."
}
