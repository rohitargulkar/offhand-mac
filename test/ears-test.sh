#!/bin/zsh
# Checks Offhand's ears (lib/ears, lib/ears.swift): pauses, stop words, noise, other apps' sound, and the ways to end.
#   ears-test.sh [EARS]
# Works at any time: it "hears" only files that it makes itself, so the microphone stays off and nothing is played.
emulate -R zsh; zmodload zsh/datetime
ears=${1:-${0:A:h:h}/lib/ears}
T=$(mktemp -d "${TMPDIR:-/tmp}/offhand-ears.XXXXXX") || exit 1; T=${T:A}
trap 'rm -rf "$T"' EXIT
export OFFHAND_LISTEN_TEST=1   # lib/ears then refuses to listen to anything but a file
export OFFHAND_STATE=$T/state OFFHAND_EARS_SOUND=$T/none; cd "$T" || exit 1

# sound.pl OUT PART... joins parts into a WAV file (one channel, 16 kHz). A part is FILE.wav or KIND:SECONDS:LEVEL;
# +KIND:LEVEL lies under everything. With WIDE=N the file has N channels at 48 kHz, and all but the first only hiss.
cat > sound.pl <<'EOP'
use strict; my $out = shift; my (@s, @under); srand 7;
sub make { my ($k, $n, $a, $o) = @_; my $l = 0; map { my $t = ($_ + $o) / 16000; my $r = rand(2) - 1;
  $k eq 'hiss' ? $a * ($l += .3 * ($r - $l)) : $k eq 'hum' ? $a * (sin(377 * $t) + .5 * sin(754 * $t)) / 1.5 : $k eq 'tone' ? $a * sin(2765 * $t)
  : $k eq 'typing' ? ($_ % 2900 < 90 ? $a * $r * exp(-($_ % 2900) / 25) : 0) : $k eq 'bangs' ? $a * $r * exp(-($_ % 24000) / 1600)
  : $k eq 'knocks' ? ($_ % 16000 < 1100 ? $a * $r : 0)
  : $k eq 'music' ? $a * (sin(6.2832 * (220, 277, 330, 440)[int($t * 4) % 4] * $t) + .5 * sin(6.2832 * (110, 82)[int($t) % 2] * $t)) * exp(-3 * ($t * 4 - int($t * 4))) : 0 } 0 .. $n - 1 }
for (@ARGV) {
  if (/^\+(\w+):([\d.]+)$/) { push @under, [$1, $2] } elsif (/^(\w+):([\d.]+):?([\d.]*)$/) { push @s, make($1, int($2 * 16000), $3 || 0, scalar @s) }
  else { my $by = s/@([\d.]+)$// ? $1 : 1; open my $f, '<:raw', $_ or die "$_: $!"; local $/; my $d = <$f>; push @s, map { $_ * $by / 32768 } unpack 's<*', substr($d, index($d, 'data') + 8) } }
for (@under) { my @u = make($_->[0], scalar @s, $_->[1], 0); $s[$_] += $u[$_] for 0 .. $#s }
my $c = $ENV{WIDE} || 1; if ($c > 1) { @s = map { my $v = $_; map { $v, map { (rand(2) - 1) * .2 } 2 .. $c } 1 .. 3 } @s }
my $rate = $c > 1 ? 48000 : 16000; my $d = pack 's<*', map { my $v = int($_ * 32767); $v > 32767 ? 32767 : $v < -32768 ? -32768 : $v } @s;
open my $f, '>:raw', $out or die; print $f 'RIFF', pack('V', 36 + length $d), 'WAVEfmt ', pack('VvvVVvv', 16, 1, $c, $rate, $rate * 2 * $c, 2 * $c, 16), 'data', pack('V', length $d), $d;
EOP
# When the voice in a file ends, in seconds
cat > end.pl <<'EOP'
open my $f, '<:raw', $ARGV[0]; local $/; my $d = <$f>; my @s = unpack 's<*', substr($d, index($d, 'data') + 8); my $e = 0; for (0 .. $#s) { $e = $_ if abs $s[$_] > 500 } printf "%.2f", $e / 16000;
EOP
# Puts the seconds since "ready" before each event
print 'use Time::HiRes "time"; $| = 1; my $t; while (<STDIN>) { my $n = time; $t = $n if /^ready/; printf "%.2f %s", $t ? $n - $t : 0, $_ }' > stamp.pl
sound() { /usr/bin/perl sound.pl "$@"; }
words() { say -o "$1.wav" --data-format=LEI16@16000 "$2"; }      # -o writes a file and plays nothing

# hear NAME SPEED SECONDS COMMANDS FILE...: what the ears report, in NAME.out. COMMANDS is code that prints commands.
hear() {
  local name=$1 speed=$2 seconds=$3 commands=$4 f; local -a files; shift 4
  for f; do files+=(--file $f.wav); done
  { eval "$commands"; sleep $seconds; } | OFFHAND_EARS_SPEED=$speed "$ears" $files 2> $name.err | /usr/bin/perl stamp.pl > $name.out
}
events() { grep -vE '^[0-9.]+ (preparing|ready|words|early|loud|how|closed)' $1.out | cut -d' ' -f2- | tr '\t\n' ':/'; }      # like "stop:Stop./prompt:Yes./"
at() { grep -m1 "^[0-9.]* $2" $1.out | cut -d' ' -f1; }                                                      # when an event came
check() { if eval "$2"; then print -r -- "ok    $1"; else print -r -- "FAIL  $1   ${3:+[$(eval "$3")]}"; fail=1; fi; }
is() { local got=$(events $2); check "$1" '[[ $got == ${~want} ]]' 'print -r -- "$got"'; }
fail=0

# At most three run at the same time.
job() { while (( ${(M)#jobstates:#running*} >= 3 )); do sleep 0.02; done; "$@" & }

# --- the starter: compiling
mkdir empty
OFFHAND_STATE=$T/other OFFHAND_EARS_TOOLS=$T/empty "$ears" --file none.wav < /dev/null > tools.out; code=$?
check "without a compiler it says what to install, and exits with 1" '(( code == 1 )) && [[ "$(<tools.out)" == preparing$'\''\nproblem\t'\''*xcode-select\ --install*$'\''\nclosed'\'' ]]' 'cat tools.out'
words yes "Yes."; sound start.wav yes.wav
hear first 4 14 '' start & hear second 4 14 '' start &      # compiling both takes 6 to 10 seconds. Their results are checked below

# --- the sounds
words open "Open Safari."; words weather "Open Safari and search for the weather in Boston."; words think "Open Safari and [[slnc 1300]] search for cats."
words brother "Send a message to [[slnc 1900]] my brother."; words stop "Stop."; words okstop "Okay, stop."; words nono "No no, stop!"
words namestop "Offhand, stop."; words never "Never mind."; words bus "Open the page about bus stops."; words dont "Don't stop the music."
words instead "Stop, open Safari instead."; words music "Stop the music."; words undo "Undo that."; words louder "Louder."; words um "Um."
words scroll "Scroll down a bit."; words song2 "Next song."; words down "Offhand, turn it down."; words clock "What time is it?"; words zoomin "Zoom in."; words canwe "Can we [[slnc 2300]] open the news."; words opens "Open Safari."; words downand "Scroll down and [[slnc 1000]] open the first link."
words named "Offhand, open the calendar."; words hey "Hey Offhand, scroll down."; words offend "Offend, scroll up."   # the recogniser has written the name like that
sound short.wav yes.wav silence:4 undo.wav silence:4 louder.wav silence:4 um.wav silence:4
sound stops.wav okstop.wav silence:4 nono.wav silence:4 namestop.wav silence:4 never.wav silence:4
sound normal.wav bus.wav silence:4 dont.wav silence:4
sound noise1.wav hiss:5:0.3 silence:2 typing:6:0.8 silence:2 bangs:5:0.9 silence:3
sound noise2.wav hum:6:0.5 silence:2 tone:4:0.3 silence:2 music:8:0.4 silence:3
words friday "Open the calendar. What do I have on Friday afternoon?"; sound loud2.wav friday.wav silence:4 +music:0.05
sound loud.wav music:1:0.05 weather.wav music:4:0.05 silence:1
sound other.wav open.wav silence:4 named.wav silence:4 hey.wav silence:4 offend.wav silence:4 stop.wav silence:3
sound mute.wav open.wav silence:0.5 undo.wav silence:1.5 yes.wav silence:3
words book "Who wrote this book? And when was it published for the first time?"; words night "Open the settings. Is the night mode switched on at the moment?"
words table "Look at this table. Which of these numbers is the largest?"; sound whole.wav book.wav silence:5 night.wav silence:7 table.wav silence:4
sound two.wav weather.wav silence:2.3 undo.wav silence:3
WIDE=9 sound wide.wav open.wav silence:3
afconvert -f caff -d LEF32@44100 -c 2 undo.wav stereo.caf && afconvert -f WAVE -d LEI16@24000 yes.wav low.wav && mv stereo.caf stereo.wav
sound gap.wav silence:4
# How loud: FILE.wav@FACTOR. Someone in another room is far quieter than you. The voice of "say" reaches about 10 bars.
sound far.wav open.wav@0.04 silence:3; sound hush.wav stop.wav@0.04 silence:1
sound family.wav weather.wav@0.04 silence:3 undo.wav silence:3 think.wav@0.04 silence:3
sound spikes.wav silence:1 +knocks:0.9; sound spikes.wav weather.wav@0.04 silence:3 +knocks:0.9
sound partly.wav open.wav silence:0.4 undo.wav@0.08 silence:3
sound hour.wav silence:1; /usr/bin/perl -e 'srand 3; my $d = pack "s<*", map { int(rand(20) - 10) } 1 .. 160000; print "RIFF", pack("V", 36 + 115200000), "WAVEfmt ", pack("VvvVVvv", 16, 1, 1, 16000, 32000, 2, 16), "data", pack("V", 115200000); print $d for 1 .. 360' > hour.wav

wait
check "two starts at once both compile, and both work" '[[ $(events first)$(events second) == "prompt:Yes./prompt:Yes./" ]] && grep -q preparing first.out && [[ -z $(print state/ears-new.*(N)) ]]' 'cat first.out second.out'

# --- what they hear
hour() { { sleep 13; } | OFFHAND_EARS_SPEED=400 /usr/bin/time -l "$ears" --file hour.wav --file yes.wav > hour.out 2> hour.time; }
other() { local -x OFFHAND_EARS_SOUND=$T/plays; : > plays; hear other 4 7.5 'print working on' other; }
job hour       # an hour of a quiet room at 400 times the speed, then a word
job hear wide 4 6.5 '' wide gap stereo gap low gap
job other
job hear stops 4 6 'print working on' stops
job hear short 4 6 '' short
job hear noise1 4 6.5 'print working on' noise1
job hear noise2 4 7 '' noise2
job hear mute 1 2.8 'sleep 1.0; print mute on; sleep 1.9; print mute off; sleep 2' mute
job hear normal 4 3.5 'print working on' normal
job hear brother 1 7.6 '' brother
job hear think 1 6 '' think
job hear pause 1 5 '' weather
job hear fast1 1 3 '' scroll; job hear fast2 1 3 '' song2; job hear fast3 1 3 '' down; job hear fast4 1 3 '' clock; job hear fast5 1 3 '' zoomin; job hear canwe 1 8 '' canwe
job hear slow1 1 3.5 '' opens; job hear slow2 1 6 '' downand
job hear quick 1 4 'print pause 1' weather
job hear stop 1 1.5 'print working on' stop
job hear hush 1 2.5 'print speaking on' stop
job hear instead 1 4.7 'print working on' instead
job hear loud2 4 3.5 '' loud2
job hear loud 4 3.5 '' loud
job hear two 4 3.5 '' two
job hear whole 4 7.5 '' whole
job hear idle 4 1.5 '' stop
job hear song 4 1.5 'print working on' music
job hear family 4 7 'print level 5' family
job hear all 4 7 '' family
job hear spikes 4 4 'print level 5' spikes
job hear partly 4 4 'print level 5' partly
job hear hush 1 1.5 'print level 5; print working on' hush
job hear lower 4 3 'print level 5; print level 1' far
wait

want='prompt:Open Safari and search for the weather in Boston./'; is "a sentence becomes one prompt" pause
end=$(/usr/bin/perl end.pl weather.wav)
took=$(( $(at pause prompt) - end )); check "it is sent 1.5 seconds after the last word (measured: ${took[1,4]})" '(( took > 1.3 && took < 1.8 ))'
took=$(( $(at pause early) - end )); check "the AI may think about it well before that (measured: ${took[1,4]})" '(( took > 0.5 && took < 1.1 )) && [[ "$(grep -m1 " early" pause.out | cut -f2)" == "$(grep -m1 " prompt" pause.out | cut -f2)" ]]'
check "but not about a sentence that sounds unfinished" '[[ $(grep " early" brother.out | cut -f2) == "Send a message to "[Mm]"y brother." ]]' 'grep " early" brother.out'
took=$(( $(at quick prompt) - end )); check "\"pause 1\" makes that 1 second (measured: ${took[1,4]})" '(( took > 0.8 && took < 1.3 ))'
for f in "fast1 scroll" "fast2 song2" "fast3 down" "fast4 clock" "fast5 zoomin"; do set -- ${=f}; end=$(/usr/bin/perl end.pl $2.wav); took=$(( $(at $1 prompt) - end )); check "a short command that is whole is sent sooner: $2 (measured: ${took[1,4]})" '(( took > 0.25 && took < 1.2 ))' "events $1"; done
end=$(/usr/bin/perl end.pl opens.wav); took=$(( $(at slow1 prompt) - end )); check "\"open Safari\" still gets the whole pause, because it often goes on (measured: ${took[1,4]})" '(( took > 1.3 && took < 1.8 ))'
want='prompt:Scroll down*pen the*link./'; is "and so does \"scroll down and ...\"" slow2
want='prompt:Open Safari*earch for cats./'; is "a short thinking pause doesn't end the prompt" think
want='prompt:Send a message to [Mm]y brother./'; is "after an unfinished sentence it waits longer" brother
want='prompt:Can we*pen the news[.?]/'; is "also after \"can we\", for up to three seconds" canwe
want='prompt:Open Safari and search for the weather in Boston./prompt:Undo that./'; is "two prompts in a row lose and repeat nothing" two
want='prompt:Who wrote*published for the*time[.?]/prompt:Open*switched on at the moment[.?]/prompt:Look*is the largest[.?]/'; is "two sentences in one prompt stay whole" whole
want='prompt:Yes./prompt:Undo that./prompt:Louder./dropped:only a filler word/'; is "short prompts get through, and \"um\" doesn't" short
want='stop:Stop./'; is "while working, \"stop\" is reported, and isn't a prompt" stop
end=$(/usr/bin/perl end.pl stop.wav)
took=$(( $(at stop stop) - end )); check "it is reported within 0.7 seconds (measured: ${took[1,4]})" '(( took > 0 && took < 0.7 ))'
want='stop:Stop./'; is "while Offhand itself is speaking, \"stop\" counts as well" hush
want='stop:*top./stop:*top*/stop:*top./stop:Never mind./'; is "so are \"okay stop\", \"no no stop\", \"Offhand, stop\" and \"never mind\"" stops
want='prompt:Open the page about bus stops./prompt:Don*t stop the music./'; is "\"bus stops\" and \"don't stop\" are normal words" normal
want='stop:Stop*/prompt:Open Safari instead./'; is "what follows \"stop\" is the next prompt" instead
want='stop:Stop*/prompt:Stop the music./'; is "\"stop the music\" stops, and stays whole" song
want='prompt:Stop./'; is "without a task, \"stop\" is a prompt like any other" idle
want=''; is "hiss, typing and bangs send nothing" noise1; is "hum, a tone and music send nothing" noise2
want='prompt:Open Safari and search for the weather in Boston./'; is "words over music are heard, and the prompt still ends" loud
want='prompt:Open the calendar*hat do I have on Friday afternoon[.?]/'; is "so are two sentences" loud2
want='sound:on/dropped:another app*/prompt:Open the calendar./prompt:Scroll down./prompt:Scroll up./stop:Stop./'; is "while another app plays, only the name or \"stop\" counts" other
check "it tells how loud you were, and whether you began with the name" '(( $(grep -cE " how	[0-9]+ named$" other.out) >= 3 ))' 'grep " how" other.out'
want='dropped:too quiet*/prompt:Undo that./dropped:too quiet*/'; is "a voice in the next room is ignored, yours isn't" family
want='prompt:Open Safari*Boston./prompt:Undo that./prompt:Open Safari*cats./'; is "without the filter, all of it counts" all
want='dropped:too quiet*/'; is "loud knocks don't make a far voice count" spikes
want='prompt:Open Safari*ndo that./'; is "your quieter words stay, if the rest is loud enough" partly
want='stop:Stop./'; is "a quiet \"stop\" still stops" hush
want='prompt:Open Safari./'; is "a lower level counts at once" lower
want='prompt:Yes./'; is "while muted it hears nothing, and forgets what came before" mute
want='prompt:Open Safari./prompt:Undo that./prompt:Yes./'; is "9 channels, stereo and other sample rates work, also one after another" wide

# --- the ends
mkfifo input
for how in quit end TERM; do
  "$ears" --file weather.wav < input > $how.out & pid=$!
  exec 7> input; within=40; while (( within-- )) && ! grep -q words $how.out; do sleep 0.05; done
  start=$EPOCHREALTIME; case $how in quit) print quit >&7 ;; end) exec 7>&- ;; TERM) kill -TERM $pid ;; esac
  wait $pid; code=$? took=$(( EPOCHREALTIME - start )); exec 7>&-
  check "$how ends it within half a second, with \"closed\" as the last line" '(( code == 0 && took < 0.5 )) && [[ $(tail -1 $how.out) == closed ]]' 'print $code $took; tail -1 $how.out'
done

memory=$(( $(awk '/maximum resident/ { print $1 }' hour.time) / 1048576 ))
check "after an hour of silence it still hears, and uses less than 100 MB (measured: $memory)" '[[ $(grep prompt hour.out) == $'\''prompt\tYes.'\'' ]] && (( memory < 100 ))' 'cat hour.out'

# --- which microphone. (It only says which one it would be. The devices are made up.)
mac="1 MacBook Air Microphone|own hears" speaker="2 MacBook Air Speakers|own plays" sony="3 WH-CH730N|wireless hears" sound="4 WH-CH730N|wireless plays"
pods="5 Ann's Pods|wireless apple hears" music="6 Ann's Pods|wireless apple plays" usb="7 USB Microphone|hears"
which() { local want=$2; got=$("$ears" --which "${@[3,-1]}"); check "$1" '[[ $got == "$want" ]]' 'print -r -- "$got"'; }
which "without headphones: the usual one" "MacBook Air Microphone" 1 2 "$mac" "$speaker"
which "with headphones: the Mac's own, so that they keep playing music as before" "MacBook Air Microphone, read directly" 3 4 "$mac" "$speaker" "$sony" "$sound"
which "also if they are only the loudspeaker" "MacBook Air Microphone, read directly" 1 4 "$mac" "$speaker" "$sony" "$sound"
which "with AirPods: theirs" "Ann's Pods, as a headset, read directly" 5 6 "$mac" "$speaker" "$pods" "$music"
which "also if macOS would use the Mac's own" "Ann's Pods, as a headset, read directly" 1 6 "$mac" "$speaker" "$pods" "$music"
which "with the lid closed: the one in the headphones" "WH-CH730N, as a headset, read directly" 3 4 "$sony" "$sound"
which "a microphone of its own on the desk stays the one" "USB Microphone" 7 4 "$mac" "$speaker" "$usb" "$sound"

(( fail )) && { print FAIL; exit 1; } || print PASS
