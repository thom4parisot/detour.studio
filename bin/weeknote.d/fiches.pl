#!/usr/bin/perl
# Lit les fiches projet (content/works/**/*.md) qui ont un bloc « weeknotes: » dans leur
# front matter, et écrit la liste des projets en JSON sur stdout :
#   [{fiche, section, keyword, depots: [...], imap: [...], imap_ignorer: [...], mots: [...]}]
# « mots » : cherchés dans les titres d'agenda et les objets des mails rangés hors des
# dossiers déclarés.
# Les dépôts sont repris des « resources » (GitHub, GitLab, Framagit), complétés par
# « weeknotes.depots ». Le keyword par défaut est le premier de « keywords ».
# Analyseur YAML volontairement minimal : clés simples, listes en ligne ([a, b]) ou à tirets,
# un niveau d'imbrication. Suffisant pour les fiches du site, pas pour du YAML arbitraire.
use strict;
use warnings;
use utf8;
use open qw(:std :encoding(UTF-8));
use File::Find;
use JSON::PP;

my $racine = shift or die "Usage : fiches.pl <dossier des fiches>\n";
my @fiches;
find({ no_chdir => 1, wanted => sub { push @fiches, $_ if /\.md$/ && !/_index\.md$/ } }, $racine) if -d $racine;

sub valeur {
  my $v = shift;
  $v =~ s/\s+#.*$// unless $v =~ /^["']/;
  $v =~ s/^\s+|\s+$//g;
  $v =~ s/^"(.*)"$/$1/ or $v =~ s/^'(.*)'$/$1/;
  return $v;
}

sub liste_en_ligne {
  my $v = shift;
  $v =~ s/^(\[[^\]]*\]).*$/$1/;   # ignore ce qui suit la liste (commentaire)
  $v =~ s/^\[|\]$//g;
  return [ grep { $_ ne '' } map { valeur($_) } split /,/, $v ];
}

my @projets;
for my $f (sort @fiches) {
  open my $fh, '<', $f or next;
  my @lignes = <$fh>;
  close $fh;
  next unless @lignes && $lignes[0] =~ /^---\s*$/;
  my (%fm, $cle, $sous, $dans_ressource);
  for my $l (@lignes[1 .. $#lignes]) {
    last if $l =~ /^---\s*$/;
    chomp $l;
    next if $l =~ /^\s*(#.*)?$/;
    if ($l =~ /^(\w[\w-]*):\s*(.*)$/) {                 # clé de premier niveau
      ($cle, $sous) = ($1, undef);
      my $v = $2;
      $fm{$cle} = $v eq '' ? undef : $v =~ /^\[/ ? liste_en_ligne($v) : valeur($v);
    } elsif (defined $cle && $l =~ /^\s+(\w[\w-]*):\s*(.*)$/ && !($l =~ /^\s*-/)) {   # clé imbriquée
      next if ref $fm{$cle} eq 'ARRAY';                 # propriété d'un élément de liste (resources…)
      ($sous, my $v) = ($1, $2);
      $fm{$cle} = {} unless ref $fm{$cle} eq 'HASH';
      $fm{$cle}{$sous} = $v eq '' ? [] : $v =~ /^\[/ ? liste_en_ligne($v) : valeur($v);
    } elsif (defined $cle && $l =~ /^(\s*)-\s*(.*)$/) {  # élément de liste
      my ($ind, $v) = (length $1, $2);
      if (defined $sous && $ind > 0 && ref $fm{$cle} eq 'HASH') {
        push @{ $fm{$cle}{$sous} }, valeur($v);
      } else {
        $fm{$cle} = [] unless ref $fm{$cle} eq 'ARRAY';
        # « - src: … » : on garde la valeur de src (resources)
        if ($v =~ /^src:\s*(.*)$/) { push @{ $fm{$cle} }, valeur($1) }
        elsif ($v !~ /^\w[\w-]*:/) { push @{ $fm{$cle} }, valeur($v) }
        else { push @{ $fm{$cle} }, '' }
      }
    }
  }
  my $w = $fm{weeknotes};
  next unless ref $w eq 'HASH';
  my $liste = sub { my $x = shift; ref $x eq 'ARRAY' ? [ grep { $_ ne '' } @$x ] : defined $x && $x ne '' ? [$x] : [] };
  my @depots = map { lc } map { m{^https?://((?:github\.com|gitlab\.com|framagit\.org)/[^/\s]+/[^/\s#?]+)}i ? $1 : () }
    @{ $liste->($fm{resources}) };
  push @depots, map { my $d = lc; $d =~ s{^https?://}{}; $d =~ s{/+$}{}; $d } @{ $liste->($w->{depots}) };
  s{\.git$}{} for @depots;
  my %vu;
  push @projets, {
    fiche        => $f =~ s{^\Q$racine\E/?}{}r,
    section      => (defined $w->{section} && !ref $w->{section} ? $w->{section} : $fm{title} // $f),
    keyword      => (defined $w->{keyword} && !ref $w->{keyword} ? $w->{keyword} : ($liste->($fm{keywords})->[0] // undef)),
    depots       => [ grep { !$vu{$_}++ } @depots ],
    imap         => $liste->($w->{imap}),
    imap_ignorer => $liste->($w->{imap_ignorer}),
    mots         => [ @{ $liste->($w->{mots}) }, @{ $liste->($w->{agenda}) } ],   # « agenda » : ancien nom
  };
}
print JSON::PP->new->utf8(0)->canonical->pretty->encode(\@projets);
