# Which model and effort a task gets. Read by ../offhand with `source`; only functions and settings here, nothing runs.
#
# Who decides, first match wins:
#   1. what you say with the task ("use Astra for this: ..."), for that task only
#   2. what you have set: /model, /effort, "effort high", -m, --effort. It stays until you say "automatic".
#   3. the simple rules further down (ChatGPT only), without asking an AI
#   4. the usual: Claude Sonnet 5.6 at low effort, or GPT-6.1 Sol at medium. On a pretend Mac, Sonnet got as much right as Opus,
#      in about a fifth less time, and more effort didn't help it (918 runs, 25 December 2026).
# The AI may ask for one step more or less (see `ladder`), but never changes what you have set. From Sonnet, a step more is Opus,
# which also takes over by itself when Sonnet is stuck (see `gets_help` in ../offhand).

SONNET=claude-sonnet-5-6 OPUS=claude-opus-5-6 HAIKU=claude-haiku-5-5 TERRA=gpt-6.1-terra SOL=gpt-6.1-sol ASTRA=gpt-6.3-astra
TERRA_ON=${OFFHAND_TERRA:-1}      # may the rules pick Terra? (0: no.) You always can, by name.
SET_MODEL="" SET_EFFORT=""         # what you have set for this window; empty is automatic
ONCE_MODEL="" ONCE_EFFORT=""       # what you said for the next or current task only
NOW_MODEL="" NOW_EFFORT=""         # what the current task runs on
MODEL_BY="" EFFORT_BY=""           # you | rules | AI
SESSION_MODEL=""                   # what the conversation so far ran on

model_id() {   # model_id NAME: the full name for a short one. Anything else goes to the AI's program as it is.
  case ${(L)1} in
    opus) print -r -- $OPUS ;;
    sonnet) print -r -- $SONNET ;;
    haiku) print -r -- $HAIKU ;;
    terra) print -r -- $TERRA ;;
    sol) print -r -- $SOL ;;
    astra) print -r -- $ASTRA ;;
    *) print -r -- "$1" ;;
  esac
}
model_name() {   # the short name, for you
  case $1 in
    claude-opus-5-6|opus) print -r -- "Opus 5.6" ;;
    claude-sonnet-5-6|sonnet) print -r -- "Sonnet 5.6" ;;
    claude-haiku-5-5|haiku) print -r -- "Haiku 5.5" ;;
    gpt-*-terra) print -r -- Terra ;;
    gpt-*-sol) print -r -- Sol ;;
    gpt-*-astra) print -r -- Astra ;;
    *) print -r -- "${(C)1}" ;;
  esac
}
effort_id() {   # effort_id WORD: low, medium, high, xhigh or max; fails for anything else
  local w=${${(L)1}//[[:space:]-]/}
  case $w in
    low|medium|high|max) print -r -- $w ;;
    xhigh|extrahigh|veryhigh) print -r -- xhigh ;;
    maximum) print -r -- max ;;
    *) return 1 ;;
  esac
}
model_fits() {   # model_fits NAME BRAIN: a ChatGPT model can't run on Claude, nor the other way round
  local id=$(model_id "$1")
  case $id in
    gpt-*) [[ $2 == gpt ]] ;;
    claude-*|opus|sonnet|haiku|fable) [[ $2 == claude ]] ;;
    *) return 0 ;;
  esac
}
usual_model() { [[ $brain == gpt ]] && print -r -- $SOL || print -r -- $SONNET; }
usual_effort() { [[ $1 == *(astra|sonnet|haiku)* ]] && print -r -- low || print -r -- medium; }

# ---------------------------------------------------------------- what you say about it

plain_words() {   # small letters, single spaces, straight quotes, no full stop at the end and no "Offhand," or "please"
  emulate -L zsh; setopt extended_glob
  local s=${${(L)1}//’/\'} was=""
  s=${${s##[[:space:]]#}%%[[:space:].!?,]#}; s=${s//[[:space:]]##/ }
  while [[ $s != $was ]]; do
    was=$s
    [[ $s =~ '^(hey |pay )?(off?[ -]?hand|offand),? (.+)$' ]] && s=$match[3]   # as speech recognition writes it
    [[ $s =~ '^(please|can you|could you|ok|okay|now),? (.+)$' ]] && s=$match[2]
    [[ $s =~ '^(.+[^,]),? please$' ]] && s=$match[1]
  done
  print -r -- "$s"
}
EFFORTS='low|medium|high|extra[ -]?high|very high|x[ -]?high|max|maximum'
MODELS='opus|sonnet|haiku|fable|terra|sol|astra'

# setting_words LINE: is the whole sentence about the model or the effort? Then this sets SAYS_MODEL, SAYS_EFFORT ("auto" is
# automatic), SAYS_ONCE (for one task) and SAYS_ASK (you want to know).
setting_words() {
  emulate -L zsh
  local s=$(plain_words "$1")
  s=${s//(saul|soul)/sol}; s=${s//(tara|tera)/terra}   # how Dictation may write them
  SAYS_MODEL="" SAYS_EFFORT="" SAYS_ONCE=0 SAYS_ASK=0
  if [[ $s =~ '^((set|switch|change|turn|put) )?(the )?effort ((level )?(to|up to|down to|on) )?('$EFFORTS'|automatic|auto)$' ]]; then SAYS_EFFORT=$match[7]
  elif [[ $s =~ '^((use|switch to|go to|set) )?('$EFFORTS'|automatic|auto) effort$' ]]; then SAYS_EFFORT=$match[3]
  elif [[ $s =~ '^use ('$EFFORTS') effort for (this|this task|this one)$' ]]; then SAYS_EFFORT=$match[1] SAYS_ONCE=1
  elif [[ $s =~ '^((use|switch to|change to|go to) )(the )?('$MODELS')( model)?$' ]]; then SAYS_MODEL=$match[4]
  elif [[ $s =~ '^use ('$MODELS') for (this|this task|this one)$' ]]; then SAYS_MODEL=$match[1] SAYS_ONCE=1
  elif [[ $s =~ '^((use|switch to|change to|go to|set) )?((the )?model (to )?(automatic|auto)|(the )?(automatic|auto) model)$' ]]; then SAYS_MODEL=auto
  elif [[ $s =~ '^(which|what|what'\''s|what is) (the )?(model|effort|ai)( and (model|effort))?( (are you|is offhand|am i|is this|do you)( using| use| on| running on)?( now| right now)?)?$' ]]; then SAYS_ASK=1
  else return 1; fi
  [[ $SAYS_MODEL == astra ]] && SAYS_ONCE=1        # Astra uses up your plan quickly: for one task at a time only
  if [[ $SAYS_EFFORT == auto* ]]; then SAYS_EFFORT=auto
  elif [[ -n $SAYS_EFFORT ]]; then SAYS_EFFORT=$(effort_id "$SAYS_EFFORT"); fi
  return 0
}
# once_words LINE: does the task itself say which model or effort to use? Only at its beginning or end, and only in these
# forms, so that "search for astra" or "write a high effort essay" mean nothing.
once_words() {
  emulate -L zsh
  local s=$(plain_words "$1") m="" e=""
  if [[ $s =~ '^use ('$MODELS')( (at|with|on) ('$EFFORTS') effort)?( for (this|this task|this one))?( to |[:,.] ?)(.+)$' ]]; then m=$match[1] e=$match[4]
  elif [[ $s =~ '^(use|with|at|on) ('$EFFORTS') effort( for (this|this task|this one))?( to |[:,.] ?)(.+)$' ]]; then e=$match[2]
  elif [[ $s =~ '^.+[,.;:]? (use|with|using|on|at) ('$MODELS')( for (this|this task|this one))$' ]]; then m=$match[2]
  elif [[ $s =~ '^.+[,.;:] (use|with|using) ('$MODELS')( (at|with|on) ('$EFFORTS') effort)?$' ]]; then m=$match[2] e=$match[5]
  elif [[ $s =~ '^.+[,.;:] (and )?(use|with|using|on|at) ('$EFFORTS') effort( for (this|this task|this one))?$' ]]; then e=$match[3]
  elif [[ $s =~ '^.+ (use|with|using|on|at) ('$EFFORTS') effort for (this|this task|this one)$' ]]; then e=$match[2]
  fi
  [[ -n $m$e ]] || return 1
  [[ -n $m ]] && ONCE_MODEL=$m
  [[ -n $e ]] && ONCE_EFFORT=$(effort_id "$e")
  return 0
}

set_model() {   # /model, /model sol, /model automatic. The second argument is 1 if it is for one task only.
  local new=${${(L)1}//[[:space:]]/}
  if [[ $new == (auto|automatic) ]]; then SET_MODEL="" ONCE_MODEL="" TASK_MODEL=""   # also what you had said for the current task
  elif [[ -n $new ]]; then
    model_fits "$new" $brain || { say "$(model_name "$(model_id "$new")") runs on $([[ $brain == gpt ]] && print Claude || print ChatGPT). Type $([[ $brain == gpt ]] && print /claude || print /gpt) first."; return 1; }
    [[ $new == ($~MODELS|gpt-*|claude-*) ]] || { say "I don't know the model \"$1\". $([[ $brain == gpt ]] && print 'These work: terra, sol, astra, automatic.' || print 'These work: opus, sonnet, haiku, automatic.')"; return 1; }
    if [[ $(model_id "$new") == *astra* ]] || (( ${2:-0} )); then
      ONCE_MODEL=$new
      say "$(model_name "$(model_id "$new")") for the next task only.$([[ $(model_id "$new") == *astra* ]] && print ' It uses up your ChatGPT plan several times as fast as Sol.')"
      return 0
    fi
    SET_MODEL=$(model_id "$new") ONCE_MODEL="" TASK_MODEL=""
  fi
  show_choice
}
set_effort() {   # /effort, /effort high, /effort automatic
  local new
  case ${${(L)1}//[[:space:]]/} in
    auto|automatic) SET_EFFORT="" ONCE_EFFORT="" TASK_EFFORT="" ;;
    "") ;;
    *) new=$(effort_id "$1") || { say "Like this: /effort high. The levels are low, medium, high, extra high and max; /effort automatic lets Offhand choose."; return 1; }
       (( ${2:-0} )) && { ONCE_EFFORT=$new; say "${(C)new} effort for the next task only."; return 0; }
       SET_EFFORT=$new ONCE_EFFORT="" TASK_EFFORT="" ;;
  esac
  show_choice
}
by_whom() {
  case $1 in you) print -r -- "you chose this" ;; AI) print -r -- "the AI asked for this" ;; *) print -r -- "automatic" ;; esac
}
show_choice() {   # for /model, /effort and "which model are you using?"
  local m=${SET_MODEL:-$(usual_model)} e
  e=${SET_EFFORT:-$(usual_effort "$m")}
  say "Model: $(model_name "$m") ($(by_whom ${SET_MODEL:+you})) · effort: $e ($(by_whom ${SET_EFFORT:+you}))"
  [[ $brain == claude && -z $SET_MODEL ]] && say "${c_dim}If it gets stuck, Opus 5.6 takes over that task. \"Use Opus for this: ...\" begins with Opus.${c_off}"
  [[ $brain == gpt && -z $SET_MODEL ]] && (( TERRA_ON )) && say "${c_dim}Short, harmless tasks run on Terra, everything else on Sol. Astra only if you ask for it by name.${c_off}"
  [[ -n $NOW_MODEL ]] && say "${c_dim}The last task ran on $(now_label): model $(by_whom $MODEL_BY), effort $(by_whom $EFFORT_BY).${c_off}"
  return 0
}
now_label() { print -r -- "$(model_name "$NOW_MODEL") · $NOW_EFFORT"; }

# ---------------------------------------------------------------- the rules for ChatGPT

# Is this short, harmless, and clear by itself? Then Terra can do it. Everything has to fit; anything unclear goes to Sol.
RISKY='send|sends|sending|reply|respond|answer|message|messages|text|texts|email|emails|mail|post|tweet|comment|share|publish|submit|buy|purchase|order|orders|pay|payment|checkout|cart|book|reserve|subscribe|unsubscribe|cancel|delete|remove|erase|empty|trash|move|rename|install|uninstall|update|upgrade|settings|preferences|password|passwords|login|log|sign|account|bank|transfer|money|call|facetime|dial|accept|agree|allow|approve|download|upload|terminal|run|command|format|reset|restart|shut|shutdown|quit|close|save|edit|change|replace|type|fill|form|apply|invite|rsvp|donate|vote|block|report|unfollow|follow|like|merge|push|deploy|confirm|register|enroll|return|refund'
CREATIVE='build|make|create|code|program|script|design|develop|write|draft|plan|compare|analyze|analyse|research|summarize|summarise|summary|explain|fix|solve|organize|organise|sort|clean|figure|decide|best|cheapest|translate|convert|calculate|game|essay|homework|quiz|exam|assignment|every|all|each'
harmless() {   # no word in it that could reach others, cost something, change something, or needs thinking
  emulate -L zsh
  local s=" ${$(plain_words "$1")//[^a-z0-9\']/ } "
  local -a words=(${=s})
  (( $#words <= 12 )) || return 1
  s=${s// /  }
  [[ $s =~ " ($RISKY|$CREATIVE) " ]] && return 1
  [[ $1 != *(\$|€|£)* ]]
}
simple_task() {
  emulate -L zsh
  local s=$(plain_words "$1")
  [[ $s =~ '^(open|show( me)?|go to|search( for)?|look up|find|play|pause|mute|unmute|start playing|check|what time|what'\''s|what is|turn (up|down) the volume|turn the volume (up|down))( |$)' ]] || return 1
  [[ $s == *(" then "|" and "*" and "|";"|". ")* ]] && return 1
  harmless "$1"
}

# ---------------------------------------------------------------- choosing

# choose LINE [same]: sets NOW_MODEL, NOW_EFFORT, MODEL_BY and EFFORT_BY. "same" is for what you say in the middle of a task,
# or to go on after a pause: what you had said for that task still counts then, and so does what the AI had asked for.
# With another model than before, it also sets HOW: "resume" the whole conversation there, or start a "new" one that gets
# all you said (see carry in memory.zsh).
TASK_MODEL="" TASK_EFFORT="" HOW=resume
choose() {
  local line=$1 same=${2:-} before=$SESSION_MODEL was=$NOW_EFFORT was_by=$EFFORT_BY took_over=""
  [[ $same == same && $NOW_MODEL == $OPUS && $MODEL_BY == rules ]] && (( RAISED )) && took_over=1
  once_words "$line"
  [[ $same == same ]] && : ${ONCE_MODEL:=$TASK_MODEL} ${ONCE_EFFORT:=$TASK_EFFORT}
  [[ -n $SESSION_ID && $SESSION_BRAIN == $brain ]] || before=""
  if [[ -n $ONCE_MODEL ]] && ! model_fits "$ONCE_MODEL" $brain; then
    say "${c_yellow}$(model_name "$(model_id "$ONCE_MODEL")") doesn't run on $(brain_label), so this uses the usual model.${c_off}"
    ONCE_MODEL=""
  fi
  HOW=resume
  if [[ -n $ONCE_MODEL ]]; then NOW_MODEL=$(model_id "$ONCE_MODEL") MODEL_BY=you
  elif [[ -n $SET_MODEL ]]; then NOW_MODEL=$SET_MODEL MODEL_BY=you
  else
    NOW_MODEL=$(usual_model) MODEL_BY=rules
    if [[ $brain == claude ]]; then
      [[ -n $took_over ]] && NOW_MODEL=$OPUS   # it has taken over this task, and keeps it
    elif (( TERRA_ON )); then
      if [[ $same == same ]] && (( RAISED )); then :   # Sol has taken over this task, and keeps it
      elif [[ $before == $TERRA ]]; then
        # Terra may go on with something harmless. Anything else goes up to Sol, with the whole conversation.
        if [[ $same == same ]] || refers_back "$line"; then harmless "$line" && NOW_MODEL=$TERRA
        elif simple_task "$line"; then NOW_MODEL=$TERRA; fi
      elif simple_task "$line" && [[ $same != same && -z $NOTE ]] && ! refers_back "$line"; then
        # Down to Terra only if the sentence is clear by itself and nothing is unfinished: the old pictures don't come along.
        (( ${#TALK} <= 30000 )) && NOW_MODEL=$TERRA HOW=new
      fi
    fi
  fi
  if [[ -n $ONCE_EFFORT ]]; then NOW_EFFORT=$ONCE_EFFORT EFFORT_BY=you
  elif [[ -n $SET_EFFORT ]]; then NOW_EFFORT=$SET_EFFORT EFFORT_BY=you
  elif [[ $same == same && $was_by == AI && $NOW_MODEL == "$before" ]]; then NOW_EFFORT=$was EFFORT_BY=AI
  else NOW_EFFORT=$(usual_effort "$NOW_MODEL") EFFORT_BY=rules; fi
  [[ -n $before && $before != "$NOW_MODEL" ]] || HOW=resume
  TASK_MODEL=$ONCE_MODEL TASK_EFFORT=$ONCE_EFFORT ONCE_MODEL="" ONCE_EFFORT=""
}

# ladder up|down: the model and effort one step further, if the AI may have that by itself. Fails if not.
# Never Astra, never more than high, and nothing that you have set yourself.
ladder() {
  local bigger=""
  [[ $1 == up && $MODEL_BY != you ]] && case $brain/$NOW_MODEL in
    gpt/$TERRA) bigger=$SOL ;;
    claude/$SONNET) bigger=$OPUS ;;
  esac
  [[ -n $bigger ]] && { print -r -- "$bigger $([[ $EFFORT_BY == you ]] && print -r -- $NOW_EFFORT || print medium)"; return 0; }
  [[ $EFFORT_BY != you && $NOW_MODEL != *astra* ]] || return 1
  case $1/$NOW_EFFORT in
    up/low) print -r -- "$NOW_MODEL medium" ;;
    up/medium) print -r -- "$NOW_MODEL high" ;;
    down/medium) print -r -- "$NOW_MODEL low" ;;
    down/high) print -r -- "$NOW_MODEL medium" ;;
    *) return 1 ;;
  esac
}
