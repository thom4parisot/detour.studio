# IMAP : emails de la semaine (date, expéditeur, objet) dans certains dossiers.
# Lecture seule garantie : dossiers ouverts avec EXAMINE, en-têtes lus avec BODY.PEEK
# (rien n'est marqué comme lu), jamais de corps de message.
# On parle IMAP directement via openssl : curl perd les blocs littéraux des réponses FETCH,
# et sa récupération par URL utilise BODY[], qui marque les messages comme lus.
# Connecteur sans compte : un compte par section [params.weeknote.imap.<compte>] de la
# configuration Hugo, avec ces réglages :
#   hote          serveur IMAP (port 993, TLS)
#   utilisateur   nom de la variable de weeknote.secrets.env qui porte l'identifiant
#   mot_de_passe  nom de la variable qui porte le mot de passe (envoyé par stdin, jamais en argument)
#   dossiers      facultatif : motif des dossiers lus en plus de ceux que déclarent les fiches
#   ignorer       facultatif : dossiers jamais lus (sous-dossiers compris)
# Les dossiers sont nommés « <compte>/<dossier> » : c'est ainsi que les fiches les déclarent
# (imap, imap_ignorer), et « <compte> » seul désigne tout le compte.
# Traces privées : elles vont dans la frise, jamais dans le JSON lu par l'archétype.

# imap_session NOM COMMANDES… : connexion, LOGIN, commandes, LOGOUT ; réponse brute sur stdout.
# NOM désigne la réponse simulée en mode test ($WEEKNOTE_FIXTURES/imap/<compte>/NOM).
imap_session() {
  local nom=$1; shift
  if [[ -n ${WEEKNOTE_FIXTURES:-} ]]; then
    local f=$WEEKNOTE_FIXTURES/imap/$COMPTE/$(http_cle "$nom")
    [[ -f $f ]] || { warn "réponse simulée absente : imap/$COMPTE/${f:t}"; return 22 }
    cat $f; return
  fi
  local hote=$(reglage hote) i=0 c
  {
    print -rn -- "a LOGIN \"$ID_UTILISATEUR\" \"$ID_MOT_DE_PASSE\""$'\r\n'
    for c in "$@"; do print -rn -- "c$(( ++i )) $c"$'\r\n'; done
    print -rn -- $'z LOGOUT\r\n'
  } | openssl s_client -quiet -connect $hote:993 -servername $hote \
        -verify_return_error -verify_hostname $hote 2>/dev/null
}

# Décodage UTF-7 modifié (noms de dossiers IMAP).
IMAP_UTF7='use Encode; use MIME::Base64;
  sub utf7 { my $s = shift; $s =~ s/&([^-]*)-/$1 eq "" ? "&" : do { (my $b = $1) =~ tr{,}{\/}; $b .= "=" x ((4 - length($b) % 4) % 4); decode("UTF-16BE", decode_base64($b)) }/ge; $s }'

source_imap() { # lundi fin (compte courant : COMPTE, COMPTE_REGLAGES)
  reglages_requis hote && identifiants || return
  local since=$(LC_ALL=C date -j -f %F $1 +%d-%b-%Y) before=$(LC_ALL=C date -j -f %F $2 +%d-%b-%Y)
  local liste brut lisible uids tout=$TMP/imap-$COMPTE.json

  # 1. Dossiers : nom brut (pour EXAMINE) et nom lisible (pour le motif et le projet).
  liste=$(imap_session liste 'LIST "" "*"') || return
  print -r -- "$liste" | grep -q '^a OK' || { warn "imap:$COMPTE : connexion ou authentification impossible."; return 1 }
  print '[]' > $tout
  local -a paires
  # Les chemins des fiches et ceux du réglage « ignorer » sont comparés à « <compte>/<dossier> ».
  paires=("${(@f)$(print -r -- "$liste" | COMPTE=$COMPTE IMAP_DOSSIERS=$(reglage dossiers) \
      IMAP_IGNORER_COMPTE=$(reglage ignorer) perl -CSA -Mutf8 -ne "$IMAP_UTF7"'
      s/\r$//; next unless /^\* LIST \(([^)]*)\) (?:NIL|"(?:[^"\\]|\\.)*") (.+)$/; next if $1 =~ /\\Noselect/i;
      my $n = $2; $n =~ s/^"(.*)"$/$1/; $n =~ s/\\(.)/$1/g; my $l = utf7($n);
      my $compte = decode("UTF-8", $ENV{COMPTE}); my $chemin = "$compte/$l";
      my $motif = decode("UTF-8", $ENV{IMAP_DOSSIERS} // "");
      my @chemins = map { lc } split /\n/, decode("UTF-8", $ENV{IMAP_CHEMINS} // "");
      my @ignorer = ((map { lc } split /\n/, decode("UTF-8", $ENV{IMAP_IGNORER} // "")),
                     (map { lc "$compte/$_" } split /\n/, decode("UTF-8", $ENV{IMAP_IGNORER_COMPTE} // "")));
      my $sous = sub { my ($d, $c) = (lc shift, shift); $d eq $c || index($d, "$c/") == 0 };
      next if grep { $sous->($chemin, $_) } @ignorer;
      print "$n\n$chemin\n" if ($motif ne "" && $l =~ /$motif/i) || grep { $sous->($chemin, $_) } @chemins')}")
  for brut lisible in $paires; do
    [[ -n $brut ]] || continue

    # 2. Messages de la semaine, puis leurs en-têtes (sans corps, sans les marquer comme lus).
    uids=$(imap_session "recherche ${lisible#$COMPTE/}" "EXAMINE \"$brut\"" "UID SEARCH SINCE $since BEFORE $before" \
      | perl -ne 's/\r$//; print join(",", split / /, $1) if /^\* SEARCH ?(.*)$/') \
      || { warn "imap:$COMPTE : recherche impossible dans « $lisible »."; continue }
    [[ -n $uids ]] || continue
    imap_session "entetes ${lisible#$COMPTE/}" "EXAMINE \"$brut\"" "UID FETCH $uids (UID INTERNALDATE BODY.PEEK[HEADER.FIELDS (FROM SUBJECT)])" \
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
      | jq -Rn --arg dossier "$lisible" --arg compte $COMPTE "$JQ_DATES"'[inputs | split("\t") | {
          jour: (.[0] | jour), date: .[0], source: "imap", compte: $compte, type: "email",
          objet: (if .[2] != "" then .[2] else "(sans objet)" end), de: .[1], domaine: (.[3] // ""),
          url: null, dossier: $dossier, cle: ("imap: " + $dossier), prive: true}
        | .titre = .objet + " — " + .de]' \
      | jq -s '.[0] + .[1]' $tout - > $tout.n && mv $tout.n $tout
  done
  cat $tout
}
