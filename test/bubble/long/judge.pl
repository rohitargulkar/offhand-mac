# judge.pl PLAY_DIR: reads the logs of play.sh and says what was right and wrong
use strict; use warnings; use utf8; binmode STDOUT, ':utf8';
my $T = shift; my ($ok, $bad) = (0, 0);
sub lines { open my $f, '<:utf8', "$T/$_[0]" or return (); chomp(my @l = <$f>); @l }
sub check { my ($what, $good, $why) = @_; if ($good) { $ok++ } else { $bad++; print "FAIL  $what", defined $why ? ": $why" : '', "\n" } }
my %parts = map { my $n = $_; $n => [ map { [ split /\t/, $_, 2 ] } lines("$n.parts") ] } qw(long three);
my $slack = 0.45;   # the window looks every 0.1 s, and nine of them run at once here
sub screen { map { my @f = split /\t/, $_, 3; $f[1] eq 'screen' ? [ @f[0, 2] ] : () } lines("$_[0]/timeline") }
sub file { map { my @f = split /\t/, $_, 3; $f[1] eq 'file' ? [ @f[0, 2] ] : () } lines("$_[0]/timeline") }
sub at { my ($c, $re) = @_; for (file($c)) { return $_->[0] if $_->[1] =~ $re } -1 }
sub with { my ($mark, $c) = @_; $c =~ s/^(\(1\/\d+\) )?/($1 \/\/ '') . $mark/e; $c }   # the mark comes after the number
# the bubble of a text one after the other, each long enough and not much longer, starting at entry $i of the screen log
sub plays { my ($name, $s, $i, $p, $first, $last) = @_; my $why;
  for my $k (0 .. $#$p) {
    my $want = 'show ' . ($k ? $p->[$k][1] : with($first, $p->[$k][1])); my $got = $s->[$i + $k][1] // 'nothing';
    return check("$name: bubble " . ($k + 1), 0, "got \"$got\", wanted \"$want\"") if $got ne $want;
    my $need = $p->[$k][0]; $need = 6 if $k == $#$p && $need < 6; next if $k == $#$p && !$last;
    my $up = ($s->[$i + $k + 1][0] // 0) - $s->[$i + $k][0];
    $why .= sprintf ' bubble %d was up %.2f s instead of %.2f', $k + 1, $up, $need if $up < $need - 0.02 || $up > $need + $slack;
  }
  check("$name: every bubble in order, each up for its reading time", !$why, $why);
}
my @s = screen('long');
check('long: starts without the ✅, then with it', ($s[0][1] // '') eq 'show ' . $parts{long}[0][1] && ($s[1][1] // '') eq 'show ' . with('✅ ', $parts{long}[0][1]));
plays('long', \@s, 1, $parts{long}, '✅ ', 1);
check('long: then it goes away, and nothing else comes', @s == @{$parts{long}} + 2 && $s[-1][1] eq 'hide', scalar(@s) . ' entries');
@s = grep { $_->[1] ne 'show ' . $parts{three}[0][1] } screen('oneshot');
plays('one-shot, launcher gone', \@s, 0, $parts{three}, '✅ ', 1);
check('one-shot: the window leaves after the last bubble', at('oneshot', qr/window gone/) - ($s[-1][0] // 0) < 1 && at('oneshot', qr/STILL/) < 0);
@s = screen('filefirst');
check('file deleted before the folder: the last bubble still gets its 6 seconds', @s == 2 && $s[1][0] - $s[0][0] >= 5.9 && $s[1][0] - $s[0][0] < 6.5, @s == 2 ? sprintf('%.1f s', $s[1][0] - $s[0][0]) : scalar(@s) . ' entries');
@s = screen('newtext'); my $t = at('newtext', qr/^live New/);
check('new text: takes over at once', @s > 1 && $s[1][1] eq 'show New words.' && $s[1][0] - $t < 0.3, @s > 1 ? "$s[1][1] after " . sprintf('%.2f s', $s[1][0] - $t) : 'nothing');
check('new text: nothing old comes back', @s == 4 && $s[2][1] eq 'show ✅ New words.' && $s[3][1] eq 'hide', join ' | ', map { $_->[1] } @s);
@s = screen('hide'); $t = at('hide', qr/^hide/);
check('hide: at once, and nothing comes back', @s == 2 && $s[1][1] eq 'hide' && $s[1][0] - $t < 0.3, join ' | ', map { $_->[1] } @s);
@s = screen('quit'); $t = at('quit', qr/^hide/);
check('hide just before Offhand closes: the long answer stops, the window leaves', @s == 2 && $s[1][1] eq 'hide' && $s[1][0] - $t < 0.3 && at('quit', qr/window gone/) - $t < 1, join ' | ', map { $_->[1] } @s);
@s = screen('onit'); $t = at('onit', qr/^live 👋/); my $w = at('onit', qr/^live This/);
check('On it…: replaces a long answer at once', ($s[1][1] // '') eq 'show 👋 On it…' && $s[1][0] - $t < 0.3, $s[1][1]);
check('On it…: the first words replace it at once', ($s[2][1] // '') eq 'show ' . $parts{three}[0][1] && $s[2][0] - $w < 0.3, $s[2][1]);
check('On it…: skipped when the words are there already', ($s[3][1] // '') eq 'show Opening Safari' && @s == 5, join ' | ', map { $_->[1] } @s[3 .. $#s]);
@s = screen('lateend');
plays('final message known late', \@s, 0, $parts{three}, '', 1);
check('final message known late: nothing starts again', @s == @{$parts{three}} + 1, join ' | ', map { substr $_->[1], 0, 25 } @s);
@s = screen('stays'); $t = at('stays', qr/launcher ends/);
plays('note while working', \@s, 0, $parts{three}, '', 0);
check('note while working: the last bubble stays until Offhand ends', @s == @{$parts{three}} + 1 && $s[-1][1] eq 'hide' && $s[-1][0] > $t && $s[-1][0] - $t < 3, sprintf '%.1f s after', ($s[-1][0] // 0) - $t);
@s = screen('wide'); my @n = map { (split /\t/)[2] } grep { /\tlines\t/ } lines('wide/log');
my $all = join '', map { $_->[1] =~ /^show (?:\(\d+\/\d+\) )?(?:✅ )?(.*)/ ? $1 : '' } @s;
check('Japanese: every bubble fits three lines', @n > 1 && !(grep { $_ > 3 } @n), "lines: @n");
check('Japanese: nothing missing', length($all) == 12 * length('字幕は画面の下に出ます。長い文章は、読みやすいところで分けて、順番に見せます。'), length $all);
check('Japanese: cut at the end of sentences', !(grep { $_->[1] =~ /^show/ && $_->[1] !~ /。$/ } @s));
@n = map { (split /\t/)[2] } grep { /\tlines\t/ } lines('long/log'); check('long: every bubble fits three lines', @n > 1 && !(grep { $_ > 3 } @n), "lines: @n");
print "$ok ok, $bad failed\n"; exit($bad ? 1 : 0);
