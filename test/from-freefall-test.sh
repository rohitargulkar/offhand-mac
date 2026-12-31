#!/bin/zsh
# Checks the change from the old name, Freefall: settings come along once, and the two never run at the same time.
# Works at any time: it only uses a home folder of its own, and nothing is started but a sleeping stand-in.
emulate -R zsh
here=${0:A:h:h}; D=$(mktemp -d "${TMPDIR:-/tmp}/offhand-moved.XXXXXX") || exit 1; D=${D:A}
trap 'kill $window 2>/dev/null; rm -rf "$D"' EXIT
fail=0; check() { if eval "$2"; then print -r -- "ok    $1"; else print -r -- "FAIL  $1"; fail=1; fi; }
eval "$(sed -n '/^from_freefall() {/,/^}/p' "$here/offhand")"; (( $+functions[from_freefall] )) || { print "FAIL  from_freefall isn't in the launcher"; exit 1; }
say() { said+="$*"; }; c_yellow="" c_off="" said="" window=""
export HOME=$D/home; STATE=$HOME/.offhand; old=$HOME/.freefall; mkdir -p "$HOME"
from_freefall; check "without the old folder, nothing happens" '(( $? == 0 )) && [[ ! -e $STATE ]]'
mkdir -p "$old/run.abc"; print 7 > "$old/noise"; print "40 300" > "$old/limit"; ( umask 077; print "Never buy anything" > "$old/rules" ); print x > "$old/listen.log"
/usr/bin/perl -e 'sleep 60' "$old/run.abc" & window=$!; sleep 0.3
from_freefall; code=$?; check "while an old window is open, it says so and doesn't start" '(( code == 1 )) && [[ $said == *"/quit"* && ! -e $STATE ]]'
kill $window; wait $window 2>/dev/null; said=""
from_freefall; code=$?; check "then it starts, and the settings are there" '(( code == 0 )) && [[ -z $said && $(<"$STATE/noise") == 7 && $(<"$STATE/limit") == "40 300" && $(<"$STATE/rules") == "Never buy anything" ]]'
check "the rules are still readable only by you" '[[ $(stat -f %Lp "$STATE/rules") == 600 ]]'
check "logs stay behind, and the old folder is unchanged" '[[ ! -e $STATE/listen.log && $(<"$old/noise") == 7 && -e $old/rules ]]'
rm "$STATE/rules"; print 3 > "$STATE/noise"
from_freefall; check "that happens only once: what you change or delete later stays that way" '[[ ! -e $STATE/rules && $(<"$STATE/noise") == 3 ]]'
(( fail )) && print FAILED || print PASS; exit $fail
