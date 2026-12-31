#!/bin/zsh
# play.sh LIB_DIR NAME: plays texts in the real bubble window (a see-through copy that logs), at real speed, in
# situations from daily use, three at a time. About two minutes; logs in play-NAME/, which must not exist yet.
emulate -R zsh; setopt no_bg_nice
zmodload zsh/datetime zsh/parameter
W=${0:A:h} T=${0:A:h}/play-$2 mark=$'✅ '
mkdir "$T" || exit 1
cp "$1/bubble.js" "$T/bubble.js" && perl "$W/../log-it.pl" "$T/bubble.js" || exit 1
LONG=$(osascript -l JavaScript "$W/plain.js" "$1/printer.js" "$W/long.md")
print -r -- "$LONG" > "$T/long.txt"; osascript -l JavaScript "$W/parts.js" "$1/bubble.js" "$T/long.txt" > "$T/long.parts"
THREE=${(F)${(f)LONG}[1,2]}
print -r -- "$THREE" > "$T/three.txt"; osascript -l JavaScript "$W/parts.js" "$1/bubble.js" "$T/three.txt" > "$T/three.parts"
WIDE=''; for i in {1..12}; do WIDE+='字幕は画面の下に出ます。長い文章は、読みやすいところで分けて、順番に見せます。'; done

begin() {   # begin CASE: a stand-in launcher and the bubble, both only for this case
  D="$T/$1"; mkdir -p "$D/run"; : > "$D/file"
  sleep 400 & launcher=$!
  [[ $1 == long || $1 == wide ]] && { mkdir "$D/shots"; export SHOTS=$D/shots; }
  osascript -l JavaScript "$T/bubble.js" "$D/run/bubble" $launcher 2> "$D/log" & window=$!
  sleep 0.9
}
put() { print -r -- "$EPOCHREALTIME"$'\tfile\t'"$1 ${${2//$'\n'/ }[1,60]}" >> "$D/file"; print -r -- "$1"$'\n'"$2" > "$D/run/bubble.tmp" && mv -f "$D/run/bubble.tmp" "$D/run/bubble"; }
note() { print -r -- "$EPOCHREALTIME"$'\tfile\t'"($1)" >> "$D/file"; }
leaves() { local n=$(( $1 * 20 )); while (( n-- > 0 )); do kill -0 $window 2>/dev/null || { note "window gone"; return; }; sleep 0.05; done; note "WINDOW STILL THERE"; kill $window; }
finish() { note "launcher ends"; kill $launcher 2>/dev/null; leaves ${1:-10}; }
folder_goes() { rm -rf "${D:?}/run"; }

long_case() { begin long; put live "$LONG"; sleep 0.3; put end "$mark$LONG"; sleep 105; finish; }
oneshot_case() { begin oneshot; put live "$THREE"; sleep 0.1; put end "$mark$THREE"; sleep 0.5; note "launcher ends, deletes the file, then the folder"; kill $launcher; rm -f "$D/run/bubble"; sleep 0.4; folder_goes; leaves 40; }
filefirst_case() { begin filefirst; put end "${mark}Done."; sleep 0.5; note "file deleted"; rm -f "$D/run/bubble"; sleep 1; folder_goes; kill $launcher; leaves 12; }
newtext_case() { begin newtext; put live "$LONG"; sleep 1.5; put live "New words."; sleep 8; put end "${mark}New words."; sleep 7; finish; }
hide_case() { begin hide; put end "$mark$LONG"; sleep 1.5; put hide ""; sleep 8; finish; }
onit_case() { begin onit; put end "$mark$LONG"; sleep 1.5; put live "👋 On it…"; sleep 3.5; put live "$THREE"; sleep 2; put hide ""; put live "👋 On it…"; put live "Opening Safari"; sleep 1; finish; }
lateend_case() { begin lateend; put live "$THREE"; sleep 6; put end "$mark$THREE"; sleep 30; finish; }
stays_case() { begin stays; put live "$THREE"; sleep 40; finish 3; }
wide_case() { begin wide; put end "$mark$WIDE"; sleep 60; finish; }
quit_case() { begin quit; put end "$mark$LONG"; sleep 1.5; put hide ""; sleep 0.3; note "folder and launcher go"; folder_goes; kill $launcher; leaves 10; }   # what the launcher could do when its window closes

cases=(${3:-long oneshot filefirst newtext hide quit onit lateend stays wide}); cases=(${=cases})
for c in $cases; do while (( ${#jobstates} >= 3 )); do sleep 0.2; done; ${c}_case & done; wait
for c in $cases; do sort -n "$T/$c/file" <(grep -v $'\tlines\t' "$T/$c/log") > "$T/$c/timeline"; done
[[ -n $3 ]] || perl "$W/judge.pl" "$T"
