# Offhand's own commands in plain words, spoken or typed: "set noise 4" does what /noise 4 does. Read by ../offhand with `source`.
# Only whole sentences count, so "search for noise 4" is still a task. What loosens a safeguard or a limit (/always, /unlock, /limit,
# /long) isn't here on purpose: the microphone also hears other people and videos.

typeset -A SPOKEN_NUMBERS=(zero 0 one 1 two 2 three 3 four 4 for 4 five 5 six 6 seven 7 eight 8 ate 8 nine 9 ten 10 eleven 11 twelve 12 thirteen 13 fourteen 14 fifteen 15)
COMMAND=""
command_words() {   # command_words LINE: is it one of them? Then this sets COMMAND, such as "noise 4"
  emulate -L zsh
  local s=$(plain_words "$1") n='([0-9]+([.,][0-9]+)?|'${(j:|:)${(k)SPOKEN_NUMBERS}}')' set='((set|change|put|turn|make) )?(the |my )?' to='( (level|filter|length))?( (to|at|up to|down to))?' v half=""
  COMMAND=""
  if [[ $s =~ "^${set}(background )?noise$to (off|$n)( bars)?\$" ]]; then v=$match[9]
    [[ $v == off ]] || v=${SPOKEN_NUMBERS[$v]:-$v}
    COMMAND="noise $v"
  elif [[ $s =~ '^turn off (the |my )?noise filter$' || $s =~ '^turn (the |my )?noise filter off$' ]]; then COMMAND="noise off"
  elif [[ $s =~ "^((set|change|put|make) (the |my )?|(the |my )?)pause( (length|time))?( (to|at))? $n( and a half)?( (seconds?|secs?))?\$" ]]; then
    v=${SPOKEN_NUMBERS[$match[9]]:-$match[9]}; half=$match[11]
    # "pause 3" alone could be about music
    [[ $s == pause\ * && $s != *sec* ]] && return 1
    [[ -n $half ]] && v+=.5
    COMMAND="pause $v"
  elif [[ $s =~ '^(what|what is|what'\''s) (the |my )?(noise|noise level|noise filter)( (at|on|set to))?$' ]]; then COMMAND="noise"
  elif [[ $s =~ '^turn (on|off) background( mode)?$' || $s =~ '^turn background( mode)? (on|off)$' || $s =~ '^background mode (on|off)$' ]]; then COMMAND="background $([[ $s == *off* ]] && print off || print on)"
  elif [[ $s =~ '^((please )?(talk|speak) to me( again)?|(say|speak) your answers( out loud| aloud)?|answer (me )?(out loud|aloud|with (a|your) voice)|(turn |switch )?(your |the )?voice on|(turn|switch) on (your |the )?voice)$' ]]; then COMMAND="speak on"
  elif [[ $s =~ '^(stop (talking|speaking)( to me)?|(don'\''t|do not) (talk|speak)( to me)?( any more)?|be quiet|(turn |switch )?(your |the )?voice off|(turn|switch) off (your |the )?voice)$' ]]; then COMMAND="speak off"
  elif [[ $s =~ '^(always )?listen to (everything|everyone|all of it|every sentence)$' ]]; then COMMAND="listen always"
  elif [[ $s =~ '^(only listen|listen only) (to|for|when i say|if i say) (your name|the name|offhand|off hand)$' ]]; then COMMAND="listen name"
  elif [[ $s =~ '^listen (normally|as usual|like before)$' ]]; then COMMAND="listen smart"
  elif [[ $s =~ '^((you can |please )?stop (watching|waiting)|(don'\''t|do not) (watch|wait)( any more| any longer)?|forget (the )?(reminder|timer)|cancel (the |my |that )?(reminder|timer|watch))( (for|to) .*)?$' ]]; then COMMAND="watch stop"
  elif [[ $s =~ '^(what are you|are you still) (watching|waiting)( for)?$' ]]; then COMMAND="watch"
  elif [[ $s =~ '^(show )?(me )?(the |my |offhand )?usage$' ]]; then COMMAND=usage
  elif [[ $s =~ '^(show )?(me )?offhand( speed|'\''s speed)$' || $s == "show speed" ]]; then COMMAND=speed
  elif [[ $s =~ '^(turn|switch) (off hands[ -]?free( mode)?|hands[ -]?free( mode)? off)$' ]]; then COMMAND="hands-free off"
  elif [[ $s =~ '^(start |begin )?(a )?(fresh conversation|new offhand (chat|conversation))$' ]]; then COMMAND=/new
  elif [[ $s =~ '^(switch|change|set) (the |your )?brain to (chat ?gpt|gpt|claude)$' || $s =~ '^use (chat ?gpt|gpt|claude) as (the |your )?brain$' ]]; then [[ $s == *claude* ]] && COMMAND=/claude || COMMAND=/gpt
  else return 1; fi
  return 0
}
do_command() {   # after command_words, for those without a slash. The bubble says what it is now: the terminal may be out of sight.
  local rest=${COMMAND#* }; [[ $COMMAND == *' '* ]] || rest=""
  case $COMMAND in
    noise*) set_noise "$rest" && bubble end "🎚 Noise filter: $( (( $(noise_level) )) && print "$(noise_level) of 15" || print off)" || bubble end "The noise filter goes from 0 to 15. It is $(noise_level) now." ;;
    pause*) set_pause "$rest" && bubble end "⏱ Pause: $(pause_length)" || bubble end "The pause can be 0.5 to 10 seconds. It is $(pause_length) now." ;;
    background*) set_background "$rest" && bubble end "Background: $rest" ;;
    speak*) set_speaks "$rest"; [[ $rest == off ]] && bubble end "🔇 I only show my answers now. “Talk to me” brings my voice back." || { bubble end "🔊 I say my answers now."; aloud "I say my answers now." } ;;
    listen*) set_listens "$rest"; case $rest in always) bubble end "👂 I listen to everything now." ;; name) bubble end "👂 I only react when you begin with “Offhand”." ;; *) bubble end "👂 I listen as usual." ;; esac ;;
    watch*) set_watch "$rest" ;;
    usage) show_usage; bubble end "$TASKS tasks and $STEPS steps in this window. The rest is in the Offhand window." ;;
    speed) show_speed; bubble end "The times are in the Offhand window." ;;
    "hands-free off") (( voice )) && print "talk off" > "$RUN/listen.request" ;;
  esac
  return 0
}
