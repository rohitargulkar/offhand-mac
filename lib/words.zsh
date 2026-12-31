# What you say while a task runs goes to Claude at once, between two of its steps, and a long wait ends for it. Claude then goes on, changes course, or
# does both. Nothing is started anew. Read by ../offhand with `source`; only functions and settings here, nothing runs.
#
# Claude's program keeps its input open for that. Each message is a file in a folder of its own: "1" is the task, "2", "3" and so on is what you say later.
# feed_brain hands them over in that order. The program repeats each one at the moment when Claude gets it; lib/printer.js counts them (the file "got"),
# and lets the input end (the file "over" in that folder) when the answer is there and nothing is left to read.
# ChatGPT's program can't do this: there, what you say in hands-free mode waits for the end of the task.
#   takes-words   it is there while a running task can take words
#   words         what the listener has heard for it (lib/listen.js)
#   said-now      how many messages were sent; more than in "got" means: you have just said something (lib/mac-mcp.js ends its waits then)
#   talk          the folder with the messages

TALK_DIR="" SENT=0 MEANWHILE="" LEFT=""
typeset -a SAID_LATER=()          # what was sent after the task, in your words

feed_brain() {   # feed_brain FOLDER: the input of Claude's program
  local dir=$1 n=1
  while [[ -d $dir ]] && kill -0 $$ 2>/dev/null; do
    if [[ -e $dir/$n ]]; then cat "$dir/$n"; n=$(( n + 1 ))
    elif [[ -e $dir/over ]]; then break
    else zselect -t $(( n > 1 ? 5 : 2 )); fi
  done
}
# The screen comes along with a task, so that the AI doesn't have to ask for it first; that took two seconds in every fourth task. Not if the task begins
# with opening something. It also goes along when talk in the room is taken for a task. So it is off at first, and /look on
# switches it on (OFFHAND_FIRST_LOOK=1 or 0 for one window).
# The tools know the picture, too (firstLook in mac-mcp.js), so a click still needs the place to look as it does in there.
LOOK=""   # the file with the picture for this task, or nothing
# Taking the picture and making it smaller needs about 0.3 seconds, and the AI would wait for that. So while you are still speaking it is taken again with each new
# words, and when you pause, the newest one is there. The tools notice if the screen has changed since (takeFirstLook in lib/mac-mcp.js).
LOOKS_AT=0 LOOKS_PID="" LOOKS_ON=""   # LOOKS_ON: what you had said until then
take_look() {   # take_look FILE: the screen as the AI gets it. Nothing is there if it didn't work: not half a picture, and none that is too large
  local new=$1.new.$$
  rm -f "$1" "$new"
  if [[ -n ${OFFHAND_LOOK_FROM:-} ]]; then cp "$OFFHAND_LOOK_FROM" "$new" 2>/dev/null
  else /usr/sbin/screencapture -x -m -t jpg "$new" 2>/dev/null && /usr/bin/sips -z 800 1280 -s format jpeg -s formatOptions 70 "$new" > /dev/null 2>&1; fi
  (( $? == 0 )) && [[ -s $new ]] && mv -f "$new" "$1" && return 0
  rm -f "$new"; return 1
}
may_look() { (( ${OFFHAND_FIRST_LOOK:-$([[ -e $STATE/looks-first ]] && print 1 || print 0)} )) && [[ -n ${OFFHAND_LOOK_FROM:-} || $dry_run != 1 ]] && [[ ! -e $RUN/in-background ]]; }
no_look_needed() { [[ ${(L)1##*\) } =~ '^((okay|ok|so|and|um|uh|please|can you|could you|now|hey),? )*((open|play|search|google|quit|turn|find me) |go to (the )?[a-z.]+[.!]?$)' ]]; }   # it begins with opening something
look_ahead() {   # called all the time while nothing runs
  local now=""
  [[ -s $RUN/speaking ]] && (( EPOCHREALTIME - LOOKS_AT > 0.6 )) && read -r now < "$RUN/speaking" 2>/dev/null
  [[ $now == free\ * && $now != "$LOOKS_ON" ]] && may_look && ! no_look_needed "${now#free }" || return 0   # only for new words. With the box open, that would be in the picture
  [[ -n $LOOKS_PID ]] && kill -0 $LOOKS_PID 2>/dev/null && return 0
  LOOKS_AT=$EPOCHREALTIME LOOKS_ON=$now
  ( trap '' INT; take_look "$RUN/look-ahead.jpg" ) < /dev/null > /dev/null 2>&1 &
  LOOKS_PID=$!
}
first_look() {   # first_look TASK
  emulate -L zsh
  local file=$RUN/first-look.jpg
  LOOK=""; rm -f "$file" "$file".new*(N)
  may_look || return 0
  no_look_needed "$1" && return 0
  if (( EPOCHREALTIME - LOOKS_AT < 1.5 )); then        # the one from while you were speaking; it may be just about to be ready
    local i; for i in {1..15}; do [[ -n $LOOKS_PID ]] && kill -0 $LOOKS_PID 2>/dev/null || break; zselect -t 2; done
    [[ -s $RUN/look-ahead.jpg ]] && mv -f "$RUN/look-ahead.jpg" "$file" && { LOOK=$file; LOOKS_AT=0; return 0; }
  fi
  take_look "$file" && LOOK=$file
  return 0
}
message() {   # message FOLDER NUMBER TEXT [PICTURE]
  local said=$(json_text "$3")
  [[ -n ${4:-} ]] && said='[{"type":"text","text":'"$(json_text "$3"$'\n'"(The picture is my screen just now, 1280x800, the same as from \`screenshot\`.)")"'},{"type":"image","source":{"type":"base64","media_type":"image/jpeg","data":"'"$(/usr/bin/base64 -i "$4" | tr -d '\n')"'"}}]'
  print -r -- '{"type":"user","message":{"role":"user","content":'"$said"'}}' > "$1/new" && mv -f "$1/new" "$1/$2"
}
talk_in() { TALK_DIR=$1 SENT=1 SAID_LATER=(); rm -f "$RUN/said-now" "$RUN/got"; print -r -- "$1" > "$RUN/talk"; }   # this folder is for the task that begins now
new_talk() {   # new_talk TASK: a folder with the task
  local dir=$(mktemp -d "$RUN/talk.XXXXXX") || return 1
  talk_in "$dir"; first_look "$1"; message "$dir" 1 "$1" "$LOOK"
}
say_to_brain() {   # say_to_brain WORDS: to the task that is running
  SENT=$(( SENT + 1 )); SAID_LATER+=("$1")
  message "$TALK_DIR" $SENT "(I say this while you are working.) $1"
  print -r -- $SENT > "$RUN/said-now.new" && mv -f "$RUN/said-now.new" "$RUN/said-now"
}
for_offhand() { ( SPOKEN=1; means_restart "$1" || setting_words "$1" || memory_words "$1" || lock_words "$1" || [[ -n $(find_rules "$1") ]] ) > /dev/null 2>&1; }   # is it about Offhand itself, or a rule?
hear_words() {   # called while a task runs. Fails if the task has to be interrupted for them: then they are in SAID
  local heard=""
  mv -f "$RUN/words" "$RUN/words-taken" 2>/dev/null || return 0
  heard=$(<"$RUN/words-taken"); PICKED=$(written_at "$RUN/words-taken") BY_FILE=1; rm -f "$RUN/words-taken"
  [[ $heard == *[[:alnum:]]* ]] || return 0
  if means_stop "$heard"; then print -r -- "you said \"$heard\"" > "$RUN/STOP"; return 0; fi
  if command_words "$heard"; then   # "set noise 4": at once, and the task goes on
    say "🎤 $heard"
    if [[ $COMMAND == /* ]]; then say "Say that again when the task is done."; else do_command; fi
    return 0
  fi
  if for_offhand "$heard"; then SAID=$heard; return 1; fi
  say "🎤 $heard"
  say_to_brain "$heard"; own_words "$heard" same
}
talk_over() {   # the program has ended: what did Claude get, and what is LEFT?
  local got=1 n
  LEFT=""; rm -f "$RUN/takes-words"
  [[ -n $TALK_DIR ]] || return 0
  [[ -d $TALK_DIR ]] && : > "$TALK_DIR/over"
  [[ -s $RUN/got ]] && got=$(<"$RUN/got"); [[ $got == <1-> ]] || got=1
  for (( n = 1; n <= $#SAID_LATER; n++ )); do
    if (( n < got )); then MEANWHILE+="${MEANWHILE:+ }\"$SAID_LATER[n]\""; else LEFT+="${LEFT:+ }$SAID_LATER[n]"; fi
  done
  [[ -s $RUN/words ]] && { LEFT+="${LEFT:+ }$(<"$RUN/words")"; rm -f "$RUN/words"; }
  TALK_DIR="" SENT=0 SAID_LATER=(); rm -f "$RUN/said-now" "$RUN/got" "$RUN/talk"
}
also_said() { [[ -n $MEANWHILE ]] && print -r -- " (While you were working, I also said: $MEANWHILE)"; return 0; }
