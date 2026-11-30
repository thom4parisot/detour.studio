# IMAP : emails de la semaine (date, expéditeur, objet) dans certains dossiers.
# Lecture seule garantie : dossiers ouverts avec EXAMINE, en-têtes lus avec BODY.PEEK
# (rien n'est marqué comme lu), jamais de corps de message.
# On parle IMAP directement via openssl : curl perd les blocs littéraux des réponses FETCH,
# et sa récupération par URL utilise BODY[], qui marque les messages comme lus.
# Secrets : GALAE_USER, GALAE_PASSWORD, envoyés par stdin (jamais en argument).
# Traces privées : elles vont dans la frise, jamais dans le JSON lu par l'archétype.

: ${IMAP_HOTE:=mail.galae.net}
# Dossiers lus : ceux que déclarent les fiches projet (IMAP_CHEMINS, sous-dossiers compris),
# plus ceux dont le nom correspond à IMAP_DOSSIERS ; sauf ceux de IMAP_IGNORER.
: ${IMAP_DOSSIERS:='^détour\.studio(/|$)'}

# imap_session NOM COMMANDES… : connexion, LOGIN, commandes, LOGOUT ; réponse brute sur stdout.
# NOM désigne la réponse simulée en mode test ($WEEKNOTE_FIXTURES/imap/NOM).
imap_session() {
  local nom=$1; shift
  if [[ -n ${WEEKNOTE_FIXTURES:-} ]]; then
    local f=$WEEKNOTE_FIXTURES/imap/$(http_cle "$nom")
    [[ -f $f ]] || { warn "réponse simulée absente : imap/${f:t}"; return 22 }
    cat $f; return
  fi
  local u=${SECRETS[GALAE_USER]//\\/\\\\} p=${SECRETS[GALAE_PASSWORD]//\\/\\\\} i=0 c
  u=${u//\"/\\\"}; p=${p//\"/\\\"}
  {
    print -rn -- "a LOGIN \"$u\" \"$p\""$'\r\n'
    for c in "$@"; do print -rn -- "c$(( ++i )) $c"$'\r\n'; done
    print -rn -- $'z LOGOUT\r\n'
  } | openssl s_client -quiet -connect $IMAP_HOTE:993 -servername $IMAP_HOTE \
        -verify_return_error -verify_hostname $IMAP_HOTE 2>/dev/null
}

# Décodage UTF-7 modifié (noms de dossiers IMAP).
IMAP_UTF7='use Encode; use MIME::Base64;
  sub utf7 { my $s = shift; $s =~ s/&([^-]*)-/$1 eq "" ? "&" : do { (my $b = $1) =~ tr{,}{\/}; $b .= "=" x ((4 - length($b) % 4) % 4); decode("UTF-16BE", decode_base64($b)) }/ge; $s }'

source_imap() { # lundi fin
  secret GALAE_USER GALAE_PASSWORD || return
  local since=$(LC_ALL=C date -j -f %F $1 +%d-%b-%Y) before=$(LC_ALL=C date -j -f %F $2 +%d-%b-%Y)
  local liste brut lisible uids tout=$TMP/imap.json

  # 1. Dossiers : nom brut (pour EXAMINE) et nom lisible (pour le motif et le projet).
  liste=$(imap_session liste 'LIST "" "*"') || return
  print -r -- "$liste" | grep -q '^a OK' || { warn "imap : connexion ou authentification impossible."; return 1 }
  print '[]' > $tout
  local -a paires
  paires=("${(@f)$(print -r -- "$liste" | IMAP_DOSSIERS=$IMAP_DOSSIERS perl -CSA -Mutf8 -ne "$IMAP_UTF7"'
      s/\r$//; next unless /^\* LIST \(([^)]*)\) (?:NIL|"(?:[^"\\]|\\.)*") (.+)$/; next if $1 =~ /\\Noselect/i;
      my $n = $2; $n =~ s/^"(.*)"$/$1/; $n =~ s/\\(.)/$1/g; my $l = utf7($n);
      my $motif = decode("UTF-8", $ENV{IMAP_DOSSIERS});
      my @chemins = map { lc } split /\n/, decode("UTF-8", $ENV{IMAP_CHEMINS} // "");
      my @ignorer = map { lc } split /\n/, decode("UTF-8", $ENV{IMAP_IGNORER} // "");
      my $sous = sub { my ($d, $c) = (lc shift, shift); $d eq $c || index($d, "$c/") == 0 };
      next if grep { $sous->($l, $_) } @ignorer;
      print "$n\n$l\n" if $l =~ /$motif/i || grep { $sous->($l, $_) } @chemins')}")
  for brut lisible in $paires; do
    [[ -n $brut ]] || continue

    # 2. Messages de la semaine, puis leurs en-têtes (sans corps, sans les marquer comme lus).
    uids=$(imap_session "recherche $lisible" "EXAMINE \"$brut\"" "UID SEARCH SINCE $since BEFORE $before" \
      | perl -ne 's/\r$//; print join(",", split / /, $1) if /^\* SEARCH ?(.*)$/') \
      || { warn "imap : recherche impossible dans « $lisible »."; continue }
    [[ -n $uids ]] || continue
    imap_session "entetes $lisible" "EXAMINE \"$brut\"" "UID FETCH $uids (UID INTERNALDATE BODY.PEEK[HEADER.FIELDS (FROM SUBJECT)])" \
      | perl -0777 -MEncode -ne '
          binmode STDOUT, ":utf8";
          my %mois = (Jan=>1,Feb=>2,Mar=>3,Apr=>4,May=>5,Jun=>6,Jul=>7,Aug=>8,Sep=>9,Oct=>10,Nov=>11,Dec=>12);
          while (/^\* \d+ FETCH \(([^\r\n]*?)\{(\d+)\}\r\n/mg) {
            my ($attrs, $n) = ($1, $2);
            my $h = substr($_, pos($_), $n);
            my ($d) = $attrs =~ /INTERNALDATE "([^"]+)"/ or next;
            my ($j, $m, $a, $hms, $z) = $d =~ /^\s*(\d+)-(\w+)-(\d+) (\d\d:\d\d:\d\d) ([+-]\d{4})/ or next;
            $h =~ s/\r?\n[ \t]+/ /g;
            my ($de) = $h =~ /^From:\s*(.*)$/mi; my ($objet) = $h =~ /^Subject:\s*(.*)$/mi;
            for ($de, $objet) { $_ = defined $_ ? decode("MIME-Header", $_) : ""; s/[\t\r\n]+/ /g; s/^\s+|\s+$//g }
            # « Nom <adresse> » → Nom ; « <adresse> » seule → adresse.
            my $adresse = $de =~ /<([^>]*)>/ ? $1 : $de =~ /([^\s<>"]+@[^\s<>"]+)/ ? $1 : "";
            if ($de =~ /^\s*"?([^"<]*?)"?\s*<([^>]*)>/) { $de = $1 ne "" ? $1 : $2 }
            (my $domaine = lc $adresse) =~ s/^.*@//;
            printf "%04d-%02d-%02dT%s%s:%s\t%s\t%s\t%s\n", $a, $mois{$m}, $j, $hms, substr($z, 0, 3), substr($z, 3), $de, $objet, $domaine;
          }' \
      | jq -Rn --arg dossier "$lisible" "$JQ_DATES"'[inputs | split("\t") | {
          jour: (.[0] | jour), date: .[0], source: "imap", type: "email",
          objet: (if .[2] != "" then .[2] else "(sans objet)" end), de: .[1], domaine: (.[3] // ""),
          url: null, dossier: $dossier, cle: ("imap: " + $dossier), prive: true}
        | .titre = .objet + " — " + .de]' \
      | jq -s '.[0] + .[1]' $tout - > $tout.n && mv $tout.n $tout
  done
  cat $tout
}
