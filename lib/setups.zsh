# "Set up for calc" opens everything that belongs to it, at once and without the AI. Read by ../offhand with `source`; nothing runs here.
#
# You say once what belongs to it: "when I say set up for calc, open Notes, Google Docs and my Calc folder". Each thing is a line in the
# file "setups": NAME, app|url|file and WHAT, with tabs in between. Only you can change that, never the AI. Opening is all that a setup
# can do, and it goes through the same tools and locks as everything else (lib/mac-mcp.js).

setup_names() { [[ -s $STATE/setups ]] && cut -f1 "$STATE/setups" | awk '!seen[$0]++'; }
setup_name() {   # "My Calc 3." -> "calc 3"
  emulate -L zsh; setopt extended_glob
  local s=${(L)1//[^[:alnum:] ]/}
  s=${${${s//[[:space:]]##/ }# }% }
  print -r -- "${${s#my }#the }"
}
find_setup() {   # find_setup NAME: prints the name of the one that is meant; "calc" also means "calc 3" if there is no other
  emulate -L zsh
  local want=$(setup_name "$1"); local -a all=(${(f)"$(setup_names)"}) near
  [[ -n $want ]] || return 1
  (( ${all[(Ie)$want]} )) && { print -r -- "$want"; return 0; }
  want=${want% (class|course|stuff)}
  (( ${all[(Ie)$want]} )) && { print -r -- "$want"; return 0; }
  near=(${(M)all:#$want *})
  (( $#near == 1 )) && print -r -- "$near[1]"
}
find_folder() {   # find_folder NAME: the one folder of that name in Desktop, Documents or Downloads, or one level below
  emulate -L zsh; setopt extended_glob null_glob
  local -a found=($HOME/(Desktop|Documents|Downloads)/(#i)${(b)1}(/) $HOME/(Desktop|Documents|Downloads)/[^.]*/(#i)${(b)1}(/))
  (( $#found == 1 )) && print -r -- "${found[1]#$HOME/}"
}
setup_thing() {   # setup_thing WORDS: sets KIND (app, url or file) and WHAT; fails if it isn't clear what that is
  emulate -L zsh; setopt extended_glob
  local s=${${1##[[:space:]]#}%%[[:space:].!?]#} low found
  s=${s//(#i) dot /.}   # as you say an address
  s=${s#(#i)open }; s=${s#(#i)(the|my) }; low=${(L)s}
  KIND="" WHAT=""
  [[ -n $s && $s != *[[:cntrl:]\"\\]* ]] || return 1
  if [[ $low == (desktop|documents|downloads|movies|music|pictures)/?* && $low != *(../|/..)* ]]; then
    s=${(U)s[1]}${s[2,-1]}; [[ -e $HOME/$s ]] && KIND=file WHAT=${s%/}
  elif [[ $low == http://* ]]; then return 1
  elif [[ $low == (https://|)[a-z0-9-]##(.[a-z0-9-]##)##(|[/?#]*) && $s != *" "* ]]; then KIND=url WHAT=https://${s#(#i)https://}
  elif [[ $low == *" folder" ]] && found=$(find_folder "${s% [fF]older}"); then KIND=file WHAT=$found
  elif found=$(find_app "${low%( app| application)}"); then KIND=app WHAT=$found
  elif [[ -n ${SITES[$low]:-} ]]; then KIND=url WHAT=https://${SITES[$low]}
  elif found=$(find_folder "$s"); then KIND=file WHAT=$found
  fi
  [[ -n $KIND ]]
}
setup_what() { [[ $1 == url ]] && print -r -- "${${2#https://}#www.}" || print -r -- "$2"; }
save_setup() {   # save_setup NAME LIST [add]: "Notes, Google Docs and my Calc folder"
  emulate -L zsh; setopt extended_glob
  local name=$(setup_name "$1") list=$2 part KIND WHAT line; local -a new=() known=() missing=() rest=()
  [[ -n $name && ${#name} -le 40 ]] || return 1
  list=${list//(#i),#[[:space:]]##(and|then|and then|plus)[[:space:]]##/,}
  for part in ${(s:,:)list}; do
    [[ $part == *[[:alnum:]]* ]] || continue
    if setup_thing "$part"; then line="$name"$'\t'"$KIND"$'\t'"$WHAT"; (( ${new[(Ie)$line]} )) || { new+=("$line"); known+=("$(setup_what "$KIND" "$WHAT")"); }
    else missing+=("${${part##[[:space:]]#}%%[[:space:].]#}"); fi
  done
  (( $#new <= 12 )) || { say "That is too much for one setup: 12 things at most."; return 1; }
  if (( $#new )); then
    [[ -s $STATE/setups ]] && for line in "${(@f)$(<"$STATE/setups")}"; do
      [[ ${line%%$'\t'*} == "$name" && ( -z ${3:-} || ${new[(Ie)$line]} -gt 0 ) ]] || rest+=("$line")
    done
    mkdir -p "$STATE" && ( umask 077; print -rl -- "${(@)rest}" "${(@)new}" > "$STATE/setups.tmp" ) && mv -f "$STATE/setups.tmp" "$STATE/setups" || return 1
    say "${c_green}📌 $([[ -n ${3:-} ]] && print Added to || print Saved) \"$name\":${c_off} ${(j:, :)known}. Say \"set up for $name\" to open $([[ -n ${3:-} ]] && print 'it all' || print 'them')."
  fi
  (( $#missing )) && say "${c_yellow}I don't know what to open for: ${(j:, :)missing}.${c_off} Type its address or its place instead: /setup $name + canvas.example.edu, or /setup $name + Documents/Calc"
  if (( $#missing )); then bubble end "📌 \"$name\"$( (( $#new )) && print ' is saved, but' || print ":") I don't know ${(j:, :)missing}. Type its address in the Offhand window."
  else bubble end "📌 Saved \"$name\": ${(j:, :)known}"; fi
  (( $#new ))
}
drop_setup() {
  emulate -L zsh
  local name=$(find_setup "$1") line; local -a rest=()
  [[ -n $name ]] || { say "There is no setup called \"$(setup_name "$1")\"."; show_setups; return 1; }
  for line in "${(@f)$(<"$STATE/setups")}"; do [[ ${line%%$'\t'*} == "$name" ]] || rest+=("$line"); done
  if (( $#rest )); then print -rl -- "${(@)rest}" > "$STATE/setups.tmp" && mv -f "$STATE/setups.tmp" "$STATE/setups"; else rm -f "$STATE/setups"; fi
  say "Forgot the setup \"$name\"."; bubble end "Forgot the setup \"$name\""
}
show_setups() {
  local name line; local -a things
  [[ -s $STATE/setups ]] || { say "No setups yet. Say or type: when I say set up for calc, open Notes, Google Docs and my Calc folder"; return 0; }
  for name in ${(f)"$(setup_names)"}; do
    things=(); for line in "${(@f)$(<"$STATE/setups")}"; do [[ ${line%%$'\t'*} == "$name" ]] && things+=("$(setup_what "${${line#*$'\t'}%%$'\t'*}" "${line##*$'\t'}")"); done
    say "  📌 $name: ${(j:, :)things}"
  done
  say "${c_dim}/setup calc = Notes, docs.google.com replaces one, /setup calc + Mail adds to it, /setup calc off forgets it.${c_off}"
}
set_setup() {   # /setup [NAME = LIST | NAME + LIST | NAME off]
  emulate -L zsh; setopt extended_glob
  local s=${${1##[[:space:]]#}%%[[:space:]]#}
  case $s in
    "") show_setups ;;
    [^=+/]##=*) save_setup "${s%%=*}" "${s#*=}" ;;
    [^=+/]##+*) save_setup "${s%%+*}" "${s#*+}" add ;;
    *" "(#i)(off|forget|delete)) drop_setup "${s% *}" ;;
    *) say "Like this: /setup calc = Notes, docs.google.com. /setup shows them all."; return 2 ;;
  esac
}
setup_words() {   # setup_words LINE: does it teach, change or forget one? Then this does it. Only whole sentences.
  emulate -L zsh; setopt extended_glob; unsetopt case_match
  local s=${${1##[[:space:]]#}%%[[:space:].!]#}
  s=${${s//’/\'}//[[:space:]]##/ }
  [[ $s =~ '^(hey |pay )?(off?[ -]?hand|offand),? (.+)$' ]] && s=$match[3]
  if [[ $s =~ '^(when|whenever|if) i say,? ["“]?set ?up for (.+)$' ]]; then
    s=$match[2]
    [[ $s == *[[:space:],]open" "* ]] || return 1
    save_setup "${s%%[[:space:],\"”]#open *}" "${s#*[[:space:],]open }"
  elif [[ $s =~ '^add (.+) to (my |the )?([a-z0-9 ]+) set ?up$' ]]; then
    local list=$match[1] name=$(find_setup "$match[3]"); [[ -n $name ]] || return 1
    save_setup "$name" "$list" add
  elif [[ $s =~ '^(forget|delete|remove) (my |the )?([a-z0-9 ]+) set ?up$' ]]; then
    [[ -n $(find_setup "$match[3]") ]] || return 1
    drop_setup "$match[3]"
  elif [[ $s =~ "^(show me |show |what are |list )(all )?(my |the )?set ?ups\$" ]]; then show_setups
  else return 1; fi
  return 0
}
wants_setup() {   # wants_setup LINE: "set up for calc", and nothing else. Sets SETUP, or leaves it empty if there is none of that name.
  emulate -L zsh; setopt extended_glob; unsetopt case_match
  local s=${${1##[[:space:]]#}%%[[:space:].!]#}
  s=${s//[[:space:]]##/ }
  SETUP="" SETUP_ASKED=""
  [[ $s =~ '^(hey |pay )?(off?[ -]?hand|offand),? (.+)$' ]] && s=$match[3]
  [[ $s =~ '^(please |can you |could you )?set ?(me |everything |things )?up for (my |the )?([a-z0-9 ]+)$' ]] || return 1
  SETUP_ASKED=$(setup_name "${match[4]% please}")
  [[ ${#SETUP_ASKED} -le 40 && " $SETUP_ASKED " != *" "(and|then|me|a|an|at|with|on|in|by|from|to)" "* ]] || return 1
  SETUP=$(find_setup "$SETUP_ASKED")
  return 0
}
open_setup() {   # opens all of SETUP. 0: done, also if some of it didn't work; 130: you stopped it
  local line kind what rc; local -a done=() not=()
  for line in "${(@f)$(<"$STATE/setups")}"; do
    [[ ${line%%$'\t'*} == "$SETUP" ]] || continue
    [[ -e $RUN/STOP ]] && return 130
    kind=${${line#*$'\t'}%%$'\t'*} what=${line##*$'\t'}
    case $kind in
      app) TOOL=open_app ARGS="{\"name\":$(json_str "$what")}" ;;
      url) TOOL=open_url ARGS="{\"url\":$(json_str "$what")}" ;;
      file) TOOL=open_file ARGS="{\"path\":$(json_str "$what")}" ;;
      *) continue ;;
    esac
    run_instant; rc=$?
    (( rc == 130 )) && return 130
    (( rc )) && not+=("$(setup_what $kind "$what")") || done+=("$(setup_what $kind "$what")")
  done
  DONE="Set up for $SETUP: ${(j:, :)done:-nothing}"
  (( $#not )) && DONE+=". This didn't open: ${(j:, :)not}"
  return 0
}
setups_text() {   # for the AI, if you name one of them in a longer sentence
  emulate -L zsh; setopt extended_glob
  local name line low=" ${${(L)1}//[^[:alnum:]]##/ } "; local -a things
  [[ -s $STATE/setups && $low == *" set"(| )"up for "* ]] || return 0
  for name in ${(f)"$(setup_names)"}; do
    [[ $low == *" up for "(my |the |)"$name "* ]] || continue
    things=(); for line in "${(@f)$(<"$STATE/setups")}"; do [[ ${line%%$'\t'*} == "$name" ]] && things+=("${line##*$'\t'}"); done
    print -rn -- "(My setup \"$name\" means opening: ${(j:, :)things}.) "
  done
}
