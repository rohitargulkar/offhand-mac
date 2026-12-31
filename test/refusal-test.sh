#!/bin/zsh
# Proves that a refusal (refuse.zsh) stops a whole test, wherever it happens. Uses only dummy scripts that count: there
# is nothing of Offhand in here, and nothing that could reach the microphone, the keyboard or the screen.
#   refusal-test.sh [REFUSE_FILE]     another version of refuse(), to see that this notices a bad one
emulate -R zsh
setopt null_glob no_bg_nice no_notify
file=${1:-${0:A:h}/refuse.zsh}; file=${file:A}
W=$(mktemp -d "${TMPDIR:-/tmp}/refusal proof.XXXXXX") || exit 1; W=${W:A}
sleep 120 & bystander=$!   # not part of any dummy test: must survive
trap 'kill $bystander 2>/dev/null; pkill -KILL -f -- "$W/"; rm -rf "$W"' EXIT
cat > "$W/worker" <<'E2'
#!/bin/zsh
trap '' TERM INT HUP
repeat 300; do print x >> "$1"; sleep 0.05; done
E2
chmod +x "$W/worker"
typeset -A how=(
  "in the main script"           'refuse "dummy"'
  "in a function"                'inner() { refuse "dummy"; }; inner'
  "in ( )"                       '( refuse "dummy" )'
  "in \$( )"                     'x=$(refuse "dummy")'
  "in eval \"\$( )\""            'eval "$(refuse "dummy"; print ":")"'
  "on the left of a pipe"        'refuse "dummy" | cat'
  "on the right of a pipe"       'print x | { read -r y; refuse "dummy"; }'
  "in a background job"          '{ sleep 0.1; refuse "dummy"; } & sleep 0.6'
  "in a job inside a job"        '( { sleep 0.1; refuse "dummy"; } & wait ) & sleep 0.6'
  "while the script waits"       '{ sleep 0.1; refuse "dummy"; } & wait %+'
  "with its result ignored"      'refuse "dummy" || true; if ! refuse "dummy"; then :; fi'
  "in a script that ignores TERM" 'trap "" TERM; ( refuse "dummy" )'
)
bad=0 n=0
for name in ${(ok)how}; do
  D="$W/$((++n))"; mkdir -p "$D"
  cat > "$D/test.sh" <<E2
emulate -R zsh
T=\$(mktemp -d "$D/an offhand dummy.XXXXXX"); T=\${T:A}
trap 'rm -rf "\$T"' EXIT
source ${(q)file} || exit 2
"$W/worker" "$D/sibling" &                                  # a part that is already running
{ "$W/worker" "$D/deeper" & "$W/worker" "$D/deeper" & wait; } &   # and one with parts of its own
( "$W/worker" "$D/orphan" "\$T/" & )                         # one that has lost its parent
sleep 0.4
$how[$name]
print WENT_ON > "$D/went on"
sleep 0.2; print PASS > "$D/pass"
E2
  zsh "$D/test.sh" > "$D/out" 2>&1; code=$?
  sleep 0.3; before=$(cat "$D"/{sibling,deeper,orphan} | wc -l); sleep 0.4; after=$(cat "$D"/{sibling,deeper,orphan} | wc -l)
  wrong=()
  (( code )) || wrong+="it ended as if all were well"
  [[ -e "$D/went on" || -e $D/pass ]] && wrong+="the script went on"
  (( before > 3 )) || wrong+="the parts never ran, so this proves nothing"
  (( after == before )) || wrong+="parts in the background went on"
  [[ -z $(pgrep -f -- "$D/") ]] || wrong+="processes are left"
  grep -q '^REFUSED' "$D/out" || wrong+="it didn't say so"
  [[ -z $(print -r -- "$D"/a\ offhand*) ]] || wrong+="its temporary folder is left"
  kill -0 $bystander 2>/dev/null || wrong+="it ended a process that isn't its own"
  if (( $#wrong )); then print -r -- "FAIL  $name: ${(j:; :)wrong}"; bad=1; else print -r -- "ok    a refusal $name stops everything"; fi
  pkill -KILL -f -- "$D/"
done
(( ! bad && n == 12 )) && print "PASS: $n checks" || { print FAIL; exit 1; }
