#!/bin/zsh
# grow.sh LIB_DIR: a long answer in the bubble. Every bubble has its number, the total is the same from the first
# one on, and nothing starts again when the answer comes a second time, as the final one with a ✅.
emulate -R zsh; setopt no_bg_nice
W=${0:A:h} T=$(mktemp -d "${0:A:h}/grow.XXXXXX") || exit 1
trap 'kill $launcher $window 2>/dev/null; rm -rf "$T"' EXIT
cp "$1/bubble.js" "$T/bubble.js" && perl "$W/../log-it.pl" "$T/bubble.js" && sed -i '' 's/^var MAX_CHARS = 170;/var MAX_CHARS = 50;/' "$T/bubble.js" || exit 1
mkdir "$T/run"; sleep 60 & launcher=$!
osascript -l JavaScript "$T/bubble.js" "$T/run/bubble" $launcher 2> "$T/log" & window=$!
put() { print -r -- "$1"$'\n'"$2" > "$T/run/bubble.tmp" && mv -f "$T/run/bubble.tmp" "$T/run/bubble"; }
one="A parachute catches a lot of air." two="It slows you down quite a bit." three="Then you land on your feet."
sleep 0.9; put live "👋 On it…"; sleep 0.5; put live "$one $two $three"; sleep 0.5; put end "✅ $one $two $three"
sleep 8; put live "Something else"; sleep 0.5; put end "✅ Something else"; sleep 0.5
shown=$(awk -F '\t' '$2 == "screen" { print $3 }' "$T/log")
wanted="show 👋 On it…"$'\n'"show (1/3) $one"$'\n'"show (1/3) ✅ $one"$'\n'"show (2/3) $two"$'\n'"show (3/3) $three"$'\n'"show Something else"$'\n'"show ✅ Something else"
took=$(awk -F '\t' -v one="show (1/3) $one" -v two="show (2/3) $two" '$3 == one { t = $1 } $3 == two { printf "%d", ($1 - t) * 1000 }' "$T/log")
[[ $shown == "$wanted" ]] || { print -r -- "FAIL  it showed:"$'\n'"$shown"; exit 1; }
(( took >= 2450 && took < 3500 )) || { print "FAIL  the first bubble was up for $took ms, not about 2500 to 3000"; exit 1; }
# What the round button reads. While the AI is still writing: the first sentence, without a number, and then the first piece with one.
kill $window 2>/dev/null; mkdir "$T/run2"; seen=""
osascript -l JavaScript "$T/bubble.js" "$T/run2/bubble" $launcher 2> "$T/log2" & window=$!
sleep 0.6; print -r -- "first"$'\n'"$one" > "$T/run2/x" && mv -f "$T/run2/x" "$T/run2/bubble"; sleep 0.4; seen+="$(<"$T/run2/said")|"
print -r -- "live"$'\n'"$one $two" > "$T/run2/x" && mv -f "$T/run2/x" "$T/run2/bubble"; sleep 0.6; seen+="$(<"$T/run2/said")|"
print -r -- "hide" > "$T/run2/x" && mv -f "$T/run2/x" "$T/run2/bubble"; sleep 0.5; [[ -e $T/run2/said ]] && seen+="still there"
[[ $seen == "$one|(1/2) $one|" ]] || { print -r -- "FAIL  the button got: $seen"; exit 1; }
grep -qE 'NSPanel|NSWindow|Cocoa|AppKit' "$1/bubble.js" && { print "FAIL  it could show a window of its own"; exit 1; }
print PASS
