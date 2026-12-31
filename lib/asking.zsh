# How Offhand asks, and what you have allowed for good. Read by ../offhand with `source`; only functions and settings here, nothing runs.
#
# The AI's tools (lib/mac-mcp.js, askHere) write a question into the file "question" of the run folder and wait. It appears in this window and in the
# bubble beside the round button. You answer in your own words: typed in either of them, said, or with a click in the bubble. The words go into the file
# "reply", and the tools go on with the same task. No window opens.
#   question    "check", "own" (the AI's own question) or "careful" (no voice in the background may answer it), a tab, what "always" would mean; then the question
#   $STATE/always   what you have answered "always" to, one line each: kind, app, website, what. Only the tools add to it, and only after your answer.

ASKED_NOW="" NO_TYPING=0
typeset -a EARLIER=()   # lines that you had typed before the question came: they are your next tasks, and no answers

can_ask_here() { (( interactive )) || [[ -t 0 ]] || { (( button )) && [[ -z $fake_screen ]]; }; }   # is there a place where you would see it?

answer_here() {   # called all the time while a task runs. Fails if there is no question, or if it is for the launcher itself, such as "stop"
  local how="" always="" text="" line=""
  [[ -s $RUN/question && ! -e $RUN/STOP ]] || { ASKED_NOW=""; return 1; }
  if [[ "$(<"$RUN/question")" != "$ASKED_NOW" ]]; then   # a new one
    ASKED_NOW=$(<"$RUN/question")
    while (( ! NO_TYPING )) && zselect -t 0 -r 0; do read -r line && EARLIER+=("$line") || NO_TYPING=1; done
    { IFS=$'\t' read -r how always; text=$(cat); } < "$RUN/question" 2>/dev/null
    [[ $how == own ]] || say "${c_yellow}❓ $text${c_off}"   # the AI's own questions are shown by lib/printer.js
    if [[ -n $always ]]; then say "   ${c_bold}yes${c_off} just this time · ${c_bold}always${c_off} never asks again about $always · or say what to do instead"
    elif [[ $how == careful ]]; then say "   ${c_bold}yes${c_off} just this time · or say what to do instead ${c_dim}(money, security and dangerous commands are asked every time)${c_off}"
    else say "   ${c_dim}Answer in your own words: here, in the bubble, or by voice.${c_off}"; fi
  fi
  if [[ -s $RUN/voice-task ]]; then
    old_click && { rm -f "$RUN/voice-task"; return 0; }   # never an answer
    means_stop "$(<"$RUN/voice-task")" && return 1
    mv -f "$RUN/voice-task" "$RUN/reply.new" 2>/dev/null || return 0
    say "🎤 $(<"$RUN/reply.new")"; mv -f "$RUN/reply.new" "$RUN/reply"
  elif (( ! NO_TYPING )) && zselect -t 0 -r 0; then
    read -r line || [[ -n $line ]] || { NO_TYPING=1; return 0; }
    if means_stop "$line"; then print -r -- "you typed \"$line\"" > "$RUN/STOP"
    elif [[ $line == /[a-z]* ]]; then say "${c_dim}Please answer first, or type stop.${c_off}"
    elif [[ $line == *[[:alnum:]]* ]]; then print -r -- "$line" > "$RUN/reply.new" && mv -f "$RUN/reply.new" "$RUN/reply"; fi
  fi
  return 0
}

tidy_always() {   # lines from before 26 December named every single program and button. They become one line for each app or website
  [[ -s $STATE/always ]] || return 0
  local new=$(awk -F'\t' -v OFS='\t' '$1 == "run" || $1 == "agree" { $4 = "" } { l = $1 OFS $2 OFS $3 OFS $4 } !had[l]++ { print l }' "$STATE/always")
  [[ $new == "$(<"$STATE/always")" ]] || { ( umask 077; print -r -- "$new" > "$STATE/always.new" ) && mv -f "$STATE/always.new" "$STATE/always"; }
}
always_list() {   # one line for each, in plain words
  local kind app site what
  [[ -s $STATE/always ]] && while IFS= read -r line; do
    kind=${line%%$'\t'*} line=${line#*$'\t'}; app=${line%%$'\t'*} line=${line#*$'\t'}; site=${line%%$'\t'*} what=${line#*$'\t'}
    case $kind in
      run) print -r -- "in $app, run normal commands" ;;
      send|delete|agree) [[ -z $what ]] && print -r -- "${${kind/agree/install and agree}} ${${site:+on $site}:-in $app}" || print -r -- "click \"${what#dialog }\" ${${site:+on $site}:-in $app}" ;;
      *) print -r -- "click \"$what\" ${${site:+on $site}:-in $app}" ;;
    esac
  done < "$STATE/always"
}
set_always() {   # /always, /always forget 2, /always forget
  local arg=${${(L)1}##[[:space:]]#} i=0 row; local -a rows
  setopt local_options extended_glob; arg=${${(L)1}##[[:space:]]#}
  tidy_always
  [[ -s $STATE/always ]] || { say "Nothing is allowed for good. When Offhand asks \"Can I …?\", answer \"always\", and it never asks that again."; return 0; }
  rows=("${(@f)$(<"$STATE/always")}")
  if [[ $arg =~ '^(forget|remove|delete|off|clear)( all| everything)?$' ]]; then rm -f "$STATE/always"; say "Offhand asks again about everything that was allowed for good."
  elif [[ $arg =~ '^(forget|remove|delete) ([0-9]+)$' ]] && (( match[2] >= 1 && match[2] <= $#rows )); then
    i=$match[2]; row=$(always_list | sed -n "${i}p"); rows[i]=()
    if (( $#rows )); then ( umask 077; print -rl -- $rows > "$STATE/always.new" ) && mv -f "$STATE/always.new" "$STATE/always"; else rm -f "$STATE/always"; fi
    say "Offhand asks again before it may: $row"
  else
    say "Offhand never asks again before it may:"; always_list | while IFS= read -r row; do say "  $(( ++i )). $row"; done
    say "${c_dim}/always forget 1 takes one back, /always forget all of them.${c_off}"
  fi
}
rule_ends_always() {   # a new rule such as "Always ask me before you send something" counts more than an old "always"
  [[ -s $STATE/always && ${(L)1} == (*ask*|*permission*|*check with*|*confirm*|never*) ]] || return 0
  rm -f "$STATE/always"; say "${c_dim}   So Offhand asks again, also about what you had allowed for good.${c_off}"
}

# ---- What the bubble offers beside a text: "Resume" after a pause to save your AI usage, and "Retry" when the AI couldn't be reached and nothing at all
# had been done. A click there sends "/resume NUMBER" or "/retry NUMBER". Each offer has a new number, and a click counts once, and only for the offer
# that is there at that moment. Then the same happens as when you say "continue", or give the task again: every question comes as usual.
#   resume, retry   the number, a tab, a heading, a tab, the rest of the text (lib/button.swift shows them)
OFFER="" OFFER_KIND="" OFFER_SINCE=0 PAUSE_OVER=0 RETRY_LINE="" RETRY_SPOKEN=0 RETRY_AT=0

offers() {   # called before Offhand waits for you: what would be possible now?
  (( interactive )) || return 0
  if [[ -n $RETRY_LINE ]]; then [[ $OFFER_KIND == retry ]] || new_offer retry "No connection to $(brain_label)" "Check the internet."
  elif (( PAUSED && ! PAUSE_OVER )); then [[ $OFFER_KIND == resume ]] || new_offer resume
  else no_offer; paused && rm -f "$RUN/STOP"; fi   # e.g. after /new: nothing is paused any more, and the bubble mustn't say so
  return 0
}
new_offer() {   # new_offer KIND [HEADING TEXT]
  no_offer; OFFER_KIND=$1 OFFER=${EPOCHREALTIME//[^0-9]/}
  print -r -- "$OFFER"$'\t'"${2:-}"$'\t'"${3:-}" > "$RUN/$1.new" && mv -f "$RUN/$1.new" "$RUN/$1"
}
no_offer() { OFFER="" OFFER_KIND=""; rm -f "$RUN/resume" "$RUN/retry"; }
forget_offers() {   # after a stop. You can still say "continue" or give the task again; only the button is gone
  RETRY_LINE="" PAUSE_OVER=1; offers
}
old_offer() {   # called all the time while nothing runs: after two minutes, you may have forgotten what it was about
  [[ -n $RETRY_LINE ]] && (( EPOCHSECONDS - RETRY_AT > ${OFFHAND_RETRY_FOR:-120} )) || return 0
  RETRY_LINE=""; offers
}
nothing_done() {   # did the AI's tools do or ask anything since the task began?
  awk '$2 == "TASK" && NF == 2 { n = 0 } $1 ~ /^[0-9-]+T/ && $2 ~ /^(DO|DRY|ASK|ANSWER)$/ { n++ } END { exit n > 0 }' "$RUN/actions.log" 2>/dev/null
}
may_retry() {   # may_retry LINE [same]: the task ended with an error before its first step. Offer it again if only the connection was missing
  [[ -e $RUN/explained ]] && nothing_done || return 0      # "explained": see plainError in lib/printer.js
  RETRY_LINE=$1 RETRY_SPOKEN=$SPOKEN RETRY_AT=$EPOCHSECONDS OFFER_SINCE=$EPOCHREALTIME
  [[ ${2:-} == same ]] && means_go_on "$1" && PAUSED=1 PAUSE_OVER=0   # that "continue" never arrived, so the pause isn't over
  return 0
}
old_click() {   # during a task: is what has just come a click on an offer from before it? Looked at right where the words are used: once they are there, they stay the same
  [[ "$(<"$RUN/voice-task")" == /(resume|retry)\ <-> ]]
}
take_offer() {   # take_offer /KIND NUMBER: a click in the bubble. Sets REPLY and SPOKEN as if you had said or typed it
  if [[ -z $OFFER || $1 != "/$OFFER_KIND" || $2 != "$OFFER" ]]; then
    say "${c_dim}That button was from before, so nothing happens.${c_off}"; return 1
  fi
  if [[ $OFFER_KIND == resume ]]; then REPLY=continue; else REPLY=$RETRY_LINE SPOKEN=$RETRY_SPOKEN; fi
  say "👆 $([[ $OFFER_KIND == resume ]] && print Resume || print -r -- "Retry: $REPLY")"
  no_offer
}
