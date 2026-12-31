# judge-run.pl RUN_DIR: checks the logs of long-run.sh
use strict; use warnings; use utf8; binmode STDOUT, ':utf8';
my $T = shift; my ($ok, $bad) = (0, 0);
sub lines { open my $f, '<:utf8', "$T/$_[0]" or return (); chomp(my @l = <$f>); @l }
sub check { my ($what, $good, $why) = @_; if ($good) { $ok++ } else { $bad++; print "FAIL  $what", defined $why ? ": $why" : '', "\n" } }
sub log_of { my ($part, $who) = @_; map { my @f = split /\t/, $_, 3; $f[1] eq $who ? [ @f[0, 2] ] : () } lines("$part/timeline") }
sub at { my ($part, $re, $n) = @_; my $i = 0; for (log_of($part, 'user')) { return $_->[0] if $_->[1] =~ $re && ++$i == ($n || 1) } -1 }
sub with { my $c = shift; $c =~ s/^(\(1\/\d+\) )?/($1 \/\/ '') . "✅ "/e; $c }   # the mark comes after the number
my @p = map { [ split /\t/, $_, 2 ] } lines('parts');
my @s = log_of('one-shot', 'screen'); my ($i) = grep { $s[$_][1] eq "show " . with($p[0][1]) } 0 .. $#s; $i //= 0;
my @got = map { $_->[1] } @s[$i .. $#s]; my @want = ("show " . with($p[0][1]), (map { "show $_->[1]" } @p[1 .. $#p]), 'hide');
check('one-shot: every bubble of the long answer, in order, then none', "@got" eq "@want", scalar(@got) . ' entries, wanted ' . scalar(@want));
my $end = at('one-shot', qr/has ended/);
check('one-shot: most of them after Offhand had ended', (grep { $_->[0] > $end && $_->[1] =~ /^show/ } @s) == $#p, scalar grep { $_->[0] > $end && $_->[1] =~ /^show/ } @s);
check('one-shot: then the bubble leaves', at('one-shot', qr/has gone/) - $s[-1][0] < 1 && at('one-shot', qr/has gone/) > 0);
my $why = ''; for my $k (0 .. $#p) { my $need = $p[$k][0]; $need = 6 if $k == $#p && $need < 6; my $up = ($s[$i + $k + 1][0] // 0) - $s[$i + $k][0]; $why .= sprintf ' %d: %.2f s, wanted %.2f', $k + 1, $up, $need if $up < $need - 0.02 || $up > $need + 0.45 }
check('one-shot: each one up for its reading time', $why eq '', $why);
printf "one-shot: Offhand ran for %.1f s, its bubble went on for another %.0f s\n", $end - at('one-shot', qr/^runs/), $s[-1][0] - $end;
@s = log_of('window', 'screen');
sub after { my $t = shift; grep { $_->[0] > $t } @s }
my $two = at('window', qr/zebra two/); my @a = after($two);
check('window: a new task takes the long answer down at once', @a && $a[0][1] =~ /^(hide|show 👋 On it….*)$/ && $a[0][0] - $two < 0.6, $a[0][1]);
my @between = grep { $_->[0] < at('window', qr/zebra long three/) } @a; my $texts = join ' | ', map { $_->[1] } @between[1 .. $#between];
check('window: then only the new task\'s words', $texts eq 'show First words of task 2. | show Last words of task 2. | show ✅ Last words of task 2.', $texts);
my $talk = at('window', qr/starts to talk/); @a = after($talk);
check('window: talking takes it down at once, for good', @a == 1 && $a[0][1] eq 'hide' && $a[0][0] - $talk < 0.4, join ' | ', map { $_->[1] } @a);
my $out = join "\n", lines('one-shot/out');
check('the Terminal window has the whole answer as the AI wrote it', index($out, '**Checkpoint 5.**') > 0 && index($out, 'copper lantern umbrella.') > 0);
check('the prompt is never in a bubble', !(grep { $_->[1] =~ /zebra/ } map { (log_of($_, 'screen'), log_of($_, 'file')) } qw(one-shot window)));
print "$ok ok, $bad failed\n"; exit($bad ? 1 : 0);
