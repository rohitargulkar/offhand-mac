# record.pl STATE_DIR: prints "TIME<tab>file<tab>MODE TEXT" each time Offhand's bubble file changes. Looks every 5 ms.
use strict; use warnings; use Time::HiRes qw(time sleep);
$| = 1;
my ($state, $file, $last) = ($ARGV[0], undef, '');
while (1) {
  if (!$file && opendir(my $d, $state)) { my ($r) = grep { /^run\./ } readdir $d; $file = "$state/$r/bubble" if $r; }
  if ($file && open(my $f, '<', $file)) {
    my $now = do { local $/; <$f> } // '';
    if ($now ne $last) { $last = $now; (my $s = $now) =~ s/\s+/ /g; $s =~ s/ $//; printf "%.3f\tfile\t%s\n", time, $s; }
  }
  sleep 0.005;
}
