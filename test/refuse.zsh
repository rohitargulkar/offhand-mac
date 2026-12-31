# refuse REASON: ends the whole test at once, wherever it is called: also inside ( ), $( ), a pipe or a background job,
# where "exit" would only end that piece and the test would go on. Tests read this file with `source`.
# It first freezes the test's main script and everything that was started from it, so that nothing new can begin, and
# then ends all of it by force. Processes that have lost their parent are found by the test's own temporary folder, $T.
refuse() {
  emulate -L zsh
  print -u2 -r -- "REFUSED, the whole test was stopped: $1"
  zmodload zsh/system || kill -KILL $$
  local self=$sysparams[pid] pid parent name new=1 passes=0
  local -a all=($$)
  (( self != $$ )) && kill -STOP $$
  while (( new && passes++ < 50 )); do
    new=0
    ps -axo pid=,ppid=,comm= | while read -r pid parent name; do
      (( ${all[(Ie)$parent]} && ! ${all[(Ie)$pid]} )) || continue
      [[ $parent == $self && $name == *ps ]] && continue   # the one that makes this list
      all+=($pid); new=1
      (( pid != self )) && kill -STOP $pid 2>/dev/null
    done
  done
  for pid in ${all:#($$|$self)}; do kill -KILL $pid 2>/dev/null; done
  if [[ -n $T && ${T:A} == (/private/tmp|/private/var/folders)/*offhand* ]]; then
    pkill -KILL -f -- "${${T:A}//[^A-Za-z0-9\/_ -]/.}/"
    rm -rf -- "$T"
  fi
  kill -KILL $$
  exit 2
}
