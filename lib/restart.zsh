# /restart, and the same by itself when there is a new version. Read by ../offhand with `source`; only functions and settings here, nothing runs.
#
# The window stays, and so does everything that you have said: the program replaces itself with the newest version, and gets the conversation, your
# settings and the counters in a file that only you can read and that is gone a moment later. Hands-free mode is on again if it was on.
# A new version is a new commit in Offhand's own folder, or another number in its file VERSION if install.sh has put it there. It is taken over when nothing is going on: no task, no question, and you aren't talking or typing.

typeset -a START_ARGS=()          # the options that this window was started with
CAME_BACK=0 WHY_BACK=""           # was this window just restarted? why?
VERSION="" VERSION_LOG="" VERSION_SEEN=0 VERSION_AT=0 QUIET_SINCE=0
GIT=/Library/Developer/CommandLineTools/usr/bin/git   # never /usr/bin/git: without Apple's tools, that opens a window that offers to install them
KEPT=(brain SESSION_ID SESSION_BRAIN SESSION_MODEL NOW_MODEL NOW_EFFORT MODEL_BY EFFORT_BY SET_MODEL SET_EFFORT SIZE TALK NOTE QUICK AFRESH NOTES NOTES_OF BEFORE BEFORE_AT
  TASKS STEPS PICTURES SINCE LAST PAUSED PAUSE_OVER RETRY_LINE RETRY_SPOKEN RETRY_AT OFFER_SINCE LONG LAST_LOCK HALF)

which_version() {   # what is installed now; empty if nobody can tell
  if [[ -n ${OFFHAND_VERSION_FILE:-} ]]; then cat "$OFFHAND_VERSION_FILE" 2>/dev/null   # for tests
  elif [[ -e $OFFHAND_HOME/.git ]]; then [[ -x $GIT ]] && $GIT -C "$OFFHAND_HOME" rev-parse HEAD 2>/dev/null
  else cat "$OFFHAND_HOME/VERSION" 2>/dev/null; fi
}
watch_version() {   # at the start: remember it
  VERSION=$(which_version)
  [[ -n $VERSION ]] || return 0
  if [[ -n ${OFFHAND_VERSION_FILE:-} ]]; then VERSION_LOG=$OFFHAND_VERSION_FILE
  elif [[ -e $OFFHAND_HOME/.git ]]; then VERSION_LOG=$($GIT -C "$OFFHAND_HOME" rev-parse --absolute-git-dir 2>/dev/null)/logs/HEAD
  else VERSION_LOG=$OFFHAND_HOME/VERSION; fi
  VERSION_SEEN=$(written_at "$VERSION_LOG")
}
sound_version() {   # can the shell read all of it? Otherwise this window rather stays as it is
  local f; for f in "$OFFHAND_HOME/offhand" "$LIB"/*.zsh; do zsh -n "$f" 2>/dev/null || return 1; done
}
TICKED_AT=0 AWAKE_SINCE=0
time_to_update() {   # called all the time while nothing runs
  # A closed MacBook wakes for about 10 seconds now and then. That is too short to start the microphone again, so it waits until the Mac is really awake.
  (( EPOCHSECONDS - TICKED_AT > 5 )) && AWAKE_SINCE=$EPOCHSECONDS
  TICKED_AT=$EPOCHSECONDS
  (( EPOCHSECONDS - AWAKE_SINCE >= ${OFFHAND_AWAKE_FOR:-30} )) || return 1
  [[ -n $VERSION ]] && (( SECONDS - VERSION_AT >= ${OFFHAND_VERSION_EVERY:-5} )) || return 1
  VERSION_AT=$SECONDS
  [[ $(written_at "$VERSION_LOG") != "$VERSION_SEEN" ]] || return 1
  you_are_speaking || [[ -e $STATE/listening || -s $RUN/speaking || -s $RUN/early || -s $RUN/voice-task || -s $RUN/question ]] && return 1
  local now=$(which_version)
  VERSION_SEEN=$(written_at "$VERSION_LOG")
  [[ -n $now && $now != "$VERSION" ]] || return 1
  VERSION=$now
  sound_version && return 0
  say "${c_yellow}There is a new version of Offhand, but it has an error, so this window stays with the old one.${c_off}"
  return 1
}
means_restart() { [[ $(bare_word "$1") == (/restart|/update|restart|restartoffhand|restartyourself|updateoffhand|updateyourself|offhandrestart) ]]; }

keep_for_restart() {   # keep_for_restart HANDS_FREE WHY: everything that the next one must know, as assignments
  local n
  for n in $KEPT; do print -r -- "$n=${(qqqq)${(P)n}}"; done
  print -r -- "EARLIER=(${(j: :)${(@qqqq)EARLIER}})"
  print -r -- "WATCHES=(${(j: :)${(@qqqq)WATCHES}})"
  print -r -- "hands_free=$1 WHY_BACK=${(qqqq)2} CAME_BACK=1"
}
do_restart() {   # do_restart WHY: only comes back if it can't
  local file talk=0 pid i
  sound_version || { say "${c_yellow}The version in Offhand's folder has an error, so this window stays as it is.${c_off}"; return 1; }
  if [[ -z $fake_screen ]]; then   # parts that have to be compiled first: while this window still works
    for i in elements screen button voice ears; do [[ -x $LIB/$i ]] && OFFHAND_STATE=$STATE "$LIB/$i" --prepare < /dev/null > /dev/null 2>&1; done
  fi
  [[ -e $RUN/ears ]] && talk=1
  file=$(umask 077; mktemp "$STATE/restart.XXXXXX") || return 1
  keep_for_restart $talk "$1" > "$file" || { rm -f "$file"; return 1; }
  say "${c_dim}♻️  Restarting …${c_off}"
  cool_down; stop_brain; stop_tools; release_work
  [[ -n $HAND_PID ]] && kill $HAND_PID 2>/dev/null
  [[ -n $WATCHER ]] && kill $WATCHER 2>/dev/null   # the next one starts it again
  [[ -d $RUN ]] && rm -rf "$RUN"; RUN=""
  # The listener and the button end when that folder is gone. The microphone must be off before the next one may switch it on.
  for pid in $LISTENER $BUTTON_PID; do
    for i in {1..60}; do kill -0 $pid 2>/dev/null || break; zselect -t 10; done
    kill -0 $pid 2>/dev/null && { kill -TERM $pid 2>/dev/null; zselect -t 50; }
  done
  trap - EXIT INT HUP TERM
  export OFFHAND_RESUME=$file
  exec "$OFFHAND_HOME/offhand" $START_ARGS
}
come_back() {   # at the start of the new one
  local file=${OFFHAND_RESUME:-}; unset OFFHAND_RESUME
  [[ -n $file && $file == "$STATE"/restart.?????? && -O $file && ! -L $file ]] || return 0
  source "$file"; rm -f "$file"
}
