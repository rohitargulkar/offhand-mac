# log-it.pl BUBBLE_JS: changes a COPY of bubble.js for tests. It then logs to stderr what it hands to the round button, when
# it takes that away again, and how much room each text needs in the bubble (in thirds: more than 3 would not fit).
use strict; use warnings; local $/;
open my $f, '<', $ARGV[0] or die; my $t = <$f>; close $f;
my @pairs = (
  [ 'function show(text) { up = text;', 'function show(text) { up = text; console.log(Date.now() / 1000 + "\tscreen\tshow " + text.replace(/[\u00A0\n]/g, " ")); console.log(Date.now() / 1000 + "\tlines\t" + Math.ceil(3 * room(text) / ROOM));' ],
  [ 'function hide() { if (up)', 'function hide() { if (up) console.log(Date.now() / 1000 + "\tscreen\thide"); if (up)' ],
);
for (@pairs) { my ($a, $b) = @$_; my $n = () = $t =~ /\Q$a\E/g; die "log-it.pl: found $n times: $a\n" if $n != 1; my $i = index($t, $a); substr($t, $i, length $a) = $b; }
open $f, '>', $ARGV[0] or die; print $f $t; close $f;
