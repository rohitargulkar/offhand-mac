# "Tell me when Claude on the left is finished", "each time Skip is there, click it", "remind me in 20 minutes". Read by ../offhand with `source`; only
# functions and settings here, nothing runs.
#
# The AI gives the order with its tool keep_watch, and is done. What looks then is a small process without any AI (watchOn in lib/mac-mcp.js). It ends when
# there is nothing left to watch, or with this window. This file keeps the orders, starts that process, and tells you what has happened.
#   watch.new   orders from the tool, one line each: number, then, each time?, what the bubble says, what you hear, all of it as JSON; with tabs between them
#   watches     what is watched for now       watching   the line for the bubble       watched   what has happened: number, hit|did|end|seen, text

typeset -a WATCHES=()      # the lines, each with "spoken?" and your own words in front of the JSON
WATCHER="" WATCH_AT=0 WATCH_TRIED=0 BELL="" WATCH_CLICKS=0 WATCH_SPOKEN=0 WORKED_UNTIL=0 WOKEN=0

watch_field() { local -a f=("${(@s:	:)1}"); print -r -- "${f[$2]}"; }   # watch_field LINE N
watch_lines() {   # writes down what is watched for now, for the process and for the bubble
  if (( ! $#WATCHES )); then rm -f "$RUN/watches" "$RUN/watching"; WATCH_CLICKS=0; return 0; fi
  ( umask 077; print -rl -- $WATCHES > "$RUN/watches.new" ) && mv -f "$RUN/watches.new" "$RUN/watches"
  print -r -- "$(watch_field "$WATCHES[1]" 4)$( (( $#WATCHES > 1 )) && print -r -- ", and $(( $#WATCHES - 1 )) more" )$( (( WATCH_CLICKS )) && print -r -- " · $WATCH_CLICKS" )" > "$RUN/watching.new" && mv -f "$RUN/watching.new" "$RUN/watching"
}
start_watcher() {
  (( $#WATCHES )) && ! { [[ -n $WATCHER ]] && kill -0 $WATCHER 2>/dev/null } && (( EPOCHREALTIME - WATCH_TRIED > 5 )) || return 0
  WATCH_TRIED=$EPOCHREALTIME
  if [[ -n ${OFFHAND_WATCHER:-} ]]; then "$OFFHAND_WATCHER" "$RUN/watches" $$ < /dev/null > /dev/null 2>&1 &   # for tests
  else ( trap '' INT; exec /usr/bin/env "${(@f)$(mcp_env_pairs 1280 800)}" /usr/bin/osascript -l JavaScript "$LIB/mac-mcp.js" --watch "$RUN/watches" $$ "offhand-run-$$" ) < /dev/null > /dev/null 2>> "$RUN/brain.log" &
  fi
  WATCHER=$!
}
ring() {   # ring TEXT: you may be somewhere else. It stays in the bubble until you are back, and is said aloud with a bell in front
  BELL=$1
  say "${c_bold}🔔 $1${c_off}"; bubble live "🔔 $1"
  print -r -- $'tell\n'"$1" > "$RUN/aloud.tmp" && mv -f "$RUN/aloud.tmp" "$RUN/aloud"
}
watch_on() {   # called all the time while nothing runs. Succeeds if there is something for the AI to go on with: then REPLY, SPOKEN and NOTE are set
  (( EPOCHREALTIME - WATCH_AT > 0.25 )) || return 1
  WATCH_AT=$EPOCHREALTIME
  local line id what text asked spoken i; local -a new f
  if [[ -s $RUN/watch.new ]]; then   # the task that has just ended has given an order: remember in whose words
    mv -f "$RUN/watch.new" "$RUN/watch.now"; new=("${(@f)$(<"$RUN/watch.now")}"); rm -f "$RUN/watch.now"
    asked=""; [[ -s $RUN/asked ]] && asked=${"$(<"$RUN/asked")"//[$'\n\t']/. }
    for line in $new; do
      f=("${(@s:	:)line}"); (( $#f == 6 )) || continue
      WATCHES+=("${(pj:\t:)f[1,5]}"$'\t'"$WATCH_SPOKEN"$'\t'"$asked"$'\t'"$f[6]")
      say "${c_dim}👁  $f[4]. \"Stop\" ends it.${c_off}"
    done
    watch_lines
  fi
  start_watcher
  [[ -s $RUN/watched ]] || return 1
  mv -f "$RUN/watched" "$RUN/watched.now"; new=("${(@f)$(<"$RUN/watched.now")}"); rm -f "$RUN/watched.now"
  while (( $#new )); do
    line=$new[1]; new[1]=(); id=${line%%$'\t'*} line=${line#*$'\t'}; what=${line%%$'\t'*} text=${line#*$'\t'}
    if [[ $what == seen ]]; then [[ -n $BELL ]] && bubble end "🔔 $BELL"; BELL=""; continue; fi
    i=${WATCHES[(i)$id	*]}; (( i <= $#WATCHES )) || continue   # you have ended it meanwhile
    f=("${(@s:	:)WATCHES[i]}")
    if [[ $what == did ]]; then
      (( ++WATCH_CLICKS )); say "${c_dim}👁  Clicked $text.${c_off}"
      [[ $f[3] == 1 ]] || { WATCHES[i]=(); WATCH_CLICKS=0; ring "I clicked $text."; }
      watch_lines; continue
    fi
    [[ $what == end || $f[3] != 1 ]] && WATCHES[i]=()
    watch_lines
    if [[ $what == hit && $f[2] == go_on ]]; then   # the AI goes on, with your own words: those decide what it may do without asking
      (( $#new )) && print -rl -- $new >> "$RUN/watched"   # the rest comes after that
      say "${c_bold}🔔 $text${c_off}"; BELL=""
      REPLY=$f[7] SPOKEN=$f[6] WOKEN=1
      NOTE+="(You were watching for something for me, and it has happened just now: $text Do now what was to come after that in my words below, and only that. $([[ $f[3] == 1 ]] && print "Don't watch for it again: that goes on by itself." || print "If it turns out to be something else, watch for it again. Otherwise don't.")) "
      return 0
    fi
    ring "$text"
  done
  return 1
}
stop_watching() {   # stop_watching [quiet]
  local what=""; (( $#WATCHES )) && what=$(watch_field "$WATCHES[1]" 4) && (( $#WATCHES > 1 )) && what="$#WATCHES things"
  WATCHES=(); rm -f "$RUN/watch.new" "$RUN/watched"; watch_lines
  [[ -n $WATCHER && -z $BELL ]] && kill $WATCHER 2>/dev/null; WATCHER="" WATCH_TRIED=0
  [[ -n $what && ${1:-} != quiet ]] || return 0
  say "${c_yellow}■ No longer: ${c_off}$what."; bubble end "■ Stopped: ${(L)what[1]}${what[2,-1]}."
}
show_watches() {   # /watch
  local line i=0
  (( $#WATCHES )) || { say "Offhand isn't waiting for anything. Say \"tell me when …\", \"when … is done, …\" or \"each time …, click …\"."; bubble end "I’m not waiting for anything."; return 0; }
  for line in $WATCHES; do say "  $(( ++i )). $(watch_field "$line" 4)"; done
  say "${c_dim}\"Stop\" or /watch stop ends it.${c_off}"
  bubble end "$(watch_field "$WATCHES[1]" 4)$( (( i > 1 )) && print -r -- ", and $(( i - 1 )) more" )."
}
set_watch() {   # /watch [stop]
  case ${${(L)1}//[[:space:]]/} in
    "") show_watches ;;
    stop|off|end|none) if (( $#WATCHES )); then stop_watching; else show_watches; fi ;;
    *) say "/watch shows what Offhand is waiting for, /watch stop ends it. To begin, just say it: \"tell me when the download is done\"." ;;
  esac
}
