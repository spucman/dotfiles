#!/usr/bin/env bash
# Sourced by run-matrix.sh and test-validity.sh. Defines skill_path_violations and
# task_file_violations, both built on _path_token_violations.

# skill_path_violations <fixture-dir> <tools.jsonl>
#
# Prints one line per path token that contains `skills/nitpick` and resolves outside
# <fixture>/.opencode/skills/nitpick and <fixture>/.claude/skills/nitpick. Prints nothing
# when every such token is inside the fixture's project-level arm copy.
#
# Tokens are split on whitespace, quotes, ; & | ( ) < > = and backticks. A relative token is
# resolved against the fixture, or against the target of a preceding `cd <dir>` in the same
# tool-input string (or the input's `workdir`). `~` and $HOME expand to $HOME.
skill_path_violations() {
  _path_token_violations "$1" "$2" 'skills/nitpick' "$1/.opencode/skills/nitpick
$1/.claude/skills/nitpick"
}

# task_file_violations <fixture-dir> <tools.jsonl> <passed-task-path-or-empty>
#
# Same tokenising and resolving, for tokens naming a task.md / task-<v>.md. Only a token that
# resolves to the task file this run's prompt passed (<passed-task-path>; empty = none passed)
# is accepted; every other task file token is printed.
task_file_violations() {
  _path_token_violations "$1" "$2" '(?:^|/)task(?:-[a-z0-9]+)?\.md\b' "$3"
}

# _path_token_violations <fixture-dir> <tools.jsonl> <token-regex> <ok-paths, one per line>
# Prints each matching token that resolves outside every ok path (equal to it or under it).
_path_token_violations() {
  FX="$1" HOME_DIR="$HOME" PAT="$3" OKS="$4" perl -MJSON::PP -e '
    my $fx = $ENV{FX}; my $home = $ENV{HOME_DIR};
    sub norm {
      my ($p) = @_;
      $p =~ s{^/tmp(/|$)}{/private/tmp$1};
      my @out;
      for my $seg (split m{/}, $p) {
        next if $seg eq "" || $seg eq ".";
        if ($seg eq "..") { pop @out; next }
        push @out, $seg;
      }
      return "/" . join("/", @out);
    }
    sub resolve {
      my ($tok, $cwd) = @_;
      $tok =~ s{^~(?=/|$)}{$home};
      $tok =~ s{^\$HOME(?=/|$)}{$home};
      $tok =~ s{^\$\{HOME\}(?=/|$)}{$home};
      $tok = "$cwd/$tok" unless $tok =~ m{^/};
      return norm($tok);
    }
    sub strings {
      my ($v, $acc) = @_;
      if (ref $v eq "HASH") { strings($_, $acc) for values %$v }
      elsif (ref $v eq "ARRAY") { strings($_, $acc) for @$v }
      elsif (defined $v && !ref $v) { push @$acc, $v }
    }
    my $nfx = norm($fx);
    my $pat = qr/$ENV{PAT}/;
    my @ok = map { norm($_) } grep { length } split /\n/, $ENV{OKS};
    while (my $line = <>) {
      my $rec = eval { decode_json($line) } or next;
      my $in = $rec->{input};
      my $cwd0 = $nfx;
      $cwd0 = resolve($in->{workdir}, $nfx) if ref $in eq "HASH" && defined $in->{workdir} && !ref $in->{workdir};
      my @strs; strings($in, \@strs);
      for my $s (@strs) {
        next unless $s =~ $pat;
        my $cwd = $cwd0; my $prev = "";
        for my $tok (grep { length } split /[\s\x27"`;&|()<>=]+/, $s) {
          if ($prev eq "cd") { $cwd = resolve($tok, $cwd); }
          $prev = $tok;
          next unless $tok =~ $pat;
          $tok =~ s/[.,:*]+$//;
          my $r = resolve($tok, $cwd);
          next if grep { $r eq $_ || index($r, "$_/") == 0 } @ok;
          print "$r\n";
        }
      }
    }
  ' "$2"
}
