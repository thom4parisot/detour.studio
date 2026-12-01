#!/bin/zsh
# Tests hors ligne de `weeknote` : réponses HTTP simulées, base Firefox fabriquée.
# Usage : zsh tests/weeknote/run.zsh
emulate -R zsh
setopt pipe_fail

ICI=${0:A:h}
RACINE=${ICI:h:h}
TMP=$(mktemp -d "${TMPDIR:-/tmp}/weeknote-test.XXXXXX")
trap 'rm -rf "$TMP"' EXIT
echecs=0
ok() { print -r -- "ok    $1" }
ko() { print -r -- "ÉCHEC $1"; (( echecs++ )) }

# Base Firefox minimale : vivre la vie / '2026' / d47 (+ un favori d'une autre semaine).
mkdir -p $TMP/firefox
sqlite3 $TMP/firefox/places.sqlite <<'SQL'
CREATE TABLE moz_places (id INTEGER PRIMARY KEY, url TEXT, title TEXT);
CREATE TABLE moz_bookmarks (id INTEGER PRIMARY KEY, type INTEGER, fk INTEGER, parent INTEGER, title TEXT, dateAdded INTEGER, guid TEXT);
INSERT INTO moz_bookmarks VALUES (1, 2, NULL, 0, '', 0, 'root________'), (3, 2, NULL, 1, 'toolbar', 0, 'toolbar_____'),
  (4, 2, NULL, 1, 'tags', 0, 'tags________'), (10, 2, NULL, 3, 'vivre la vie', 0, 'a'), (11, 2, NULL, 10, '''2026''', 0, 'b'),
  (12, 2, NULL, 11, 'd47', 0, 'c'), (13, 2, NULL, 11, 'd46', 0, 'd'), (20, 2, NULL, 4, 'css', 0, 'e'), (21, 2, NULL, 4, 'masonry', 0, 'f');
INSERT INTO moz_places VALUES (100, 'https://example.org/grid', 'Titre de page'), (101, 'https://example.org/ancien', 'Ancien');
-- 2026-11-19 12:00 UTC et 2026-11-10 12:00 UTC, en microsecondes.
INSERT INTO moz_bookmarks VALUES (30, 1, 100, 12, 'CSS Grid Lanes', 1795089600000000, 'g'), (31, 1, 100, 20, NULL, 0, 'h'),
  (32, 1, 100, 21, NULL, 0, 'i'), (33, 1, 101, 13, 'Ancien', 1794312000000000, 'j');
SQL

# Site Hugo minimal : l'archétype du dépôt, une note groupée déjà écrite.
mkdir -p $TMP/content/weeknotes
cp -R $RACINE/archetypes $TMP/
# Comptes des connecteurs : deux comptes IMAP, dont un qui ignore un dossier ; un compte
# sans secrets (sauté, signalé) ; deux instances GitLab, dont une sans réponse simulée.
cat > $TMP/hugo.toml <<'TOML'
baseURL = "https://example.org/"
title = "test"
[params.weeknote.imap.galae]
hote = "mail.galae.net"
utilisateur = "GALAE_USER"
mot_de_passe = "GALAE_PASSWORD"
dossiers = '^détour\.studio(/|$)'
[params.weeknote.imap.solstice]
hote = "imap.example.coop"
utilisateur = "SOLSTICE_USER"
mot_de_passe = "SOLSTICE_PASSWORD"
ignorer = ["Trash"]
[params.weeknote.imap.oublie]
hote = "imap.example.net"
utilisateur = "OUBLIE_USER"
mot_de_passe = "OUBLIE_PASSWORD"
[params.weeknote.caldav.galae]
url = "https://mail.galae.net/SOGo/dav/"
agenda = "détour.studio"
utilisateur = "GALAE_USER"
mot_de_passe = "GALAE_PASSWORD"
[params.weeknote.gitlab."gitlab.com"]
hote = "gitlab.com"
pseudo = "thom4parisot"
[params.weeknote.gitlab."framagit.org"]
hote = "framagit.org"
pseudo = "thom4parisot"
TOML
print -r -- 'Note groupée déjà écrite.' > $TMP/content/weeknotes/361-362.md

export WEEKNOTE_FIXTURES=$ICI/fixtures WEEKNOTE_RACINE=$TMP FIREFOX_PROFIL=$TMP/firefox WEEKNOTE_FICHES=$ICI/fixtures/works
$RACINE/bin/weeknote 2026-11-20 > $TMP/stdout 2> $TMP/stderr || { ko "weeknote a échoué"; cat $TMP/stderr }

J=$TMP/_collecte/360.json M=$TMP/_collecte/360.md
[[ -f $J && -f $M ]] && ok "sorties _collecte/360.{json,md}" || { ko "sorties absentes"; exit 1 }

# 1. Numéro et semaine.
[[ $(jq -r '"\(.numero) \(.iso) \(.debut) \(.fin)"' $J) == '360 2026-W47 2026-11-16 2026-11-23' ]] \
  && ok "numéro et dates" || ko "numéro et dates : $(jq -c '[.numero, .iso, .debut, .fin]' $J)"

# 2. Traces attendues (jour, source, type, projet, keyword, titre).
jq -r '.traces[] | [.jour, .source, .type, .projet, (.keyword // "-"), .titre] | @tsv' $J > $TMP/obtenu.tsv
if diff -u $ICI/attendu.tsv $TMP/obtenu.tsv > $TMP/diff; then ok "traces et correspondances"
else ko "traces et correspondances"; cat $TMP/diff; fi

# 3. Une source par compte ; un compte en échec (framagit simulé absent) n'arrête pas les autres.
sources=$($RACINE/bin/weeknote sources 2>/dev/null | tr '\n' ' ')
[[ $sources == 'caldav:galae firefox github gitlab:framagit.org gitlab:gitlab.com imap:galae imap:oublie imap:solstice lastfm senscritique youtube ' ]] \
  && ok "comptes : une source par compte déclaré" || ko "comptes : une source par compte déclaré ($sources)"
grep -q 'gitlab:framagit.org : échec' $TMP/stderr && ok "échec d'une instance signalé" || ko "échec d'une instance non signalé"
grep -q 'OUBLIE_USER, OUBLIE_PASSWORD' $TMP/stderr && [[ $(jq -c .echecs $J) == '["gitlab:framagit.org","imap:oublie"]' ]] \
  && ok "comptes : compte sans secrets nommé et sauté" || ko "comptes : compte sans secrets nommé et sauté ($(jq -c .echecs $J))"

# 4. Frise.
grep -qx '## Solstice' $M && grep -qx '### mar. 17' $M \
  && [[ $(grep -n '^## ' $M | sed -n '2,5p' | cut -d' ' -f2- | tr '\n' '|') == 'détour.studio|La Zone|Solstice|Stylo|' ]] \
  && ok "frise : par projet (ordre de la note), puis par jour" || ko "frise : par projet (ordre de la note), puis par jour"
grep -qF -- '- <span aria-label="J'"'"'ai beaucoup aimé">❤️❤️</span> [Un film aimé](https://www.senscritique.com/film/un_film_aime/1) — _🎬 jeu. 19_' $M \
  && ok "frise : Hyper/liens prêts à coller, coup de cœur" || ko "frise : Hyper/liens prêts à coller, coup de cœur"
grep -qF '[CSS Grid Lanes](https://example.org/grid) — _🔖 jeu. 19, css, masonry_' $M && ok "frise : étiquettes Firefox" || ko "frise : étiquettes Firefox"
grep -qF 'dim. 22 : du travail le week-end' $M && ok "frise : question week-end" || ko "frise : question week-end"
grep -qF 'mer. 18 : aucune trace' $M && ko "frise : mer. 18 a des traces" || ok "frise : jour vide détecté seulement si vide"

# 5. last.fm : écoutes et titres aimés dans la frise, jamais dans le JSON public.
grep -qF '[Agnes Obel — The Meaning of Flowers](https://www.last.fm/music/Agnes%20Obel/The%20Meaning%20of%20Flowers) — _🎵 mar. 17, ×22_' $M \
  && ok "last.fm : écoutes regroupées par album" || ko "last.fm : écoutes regroupées par album"
grep -qF 'écouté 22 fois' $M && ok "last.fm : question album en boucle" || ko "last.fm : question album en boucle"
grep -qF '❤️❤️</span> [Piers Faccini — Dunya (Bachar Mar-Khalifé Remix)](https://www.last.fm/music/Piers+Faccini/_/Dunya) — _🎵 mar. 17_' $M \
  && ok "last.fm : titre aimé" || ko "last.fm : titre aimé"
grep -q 'Ancien\|En cours' $M && ko "last.fm : traces hors semaine ou en cours présentes" || ok "last.fm : hors semaine et lecture en cours ignorées"
grep -qi 'agnes\|faccini\|lastfm' $J && ko "FUITE : last.fm dans le JSON public" || ok "aucune trace privée dans le JSON public"

# 6. Signature last.fm : md5 des paramètres triés suivis du secret ; clé et session hors de l'URL.
sig=$(zsh -c '
  source '$RACINE'/bin/weeknote.d/lib.zsh; source '$RACINE'/bin/weeknote.d/sources/lastfm.zsh
  SECRETS=(LASTFM_KEY cle LASTFM_SECRET secret LASTFM_SESSION sess)
  http() { print -r -- "URL $1"; cat }
  lastfm_appel method user.getrecenttracks user u page 1')
attendu=$(print -rn -- 'api_keyclemethoduser.getrecenttrackspage1sksessuseru''secret' | md5 -q)
[[ $sig == *"api_sig=$attendu"* ]] && ok "last.fm : signature" || ko "last.fm : signature ($sig)"
[[ ${${(f)sig}[1]} != *(cle|sess)* ]] && ok "last.fm : clé et session hors de l'URL" || ko "last.fm : clé ou session dans l'URL"

# 7. YouTube : likes de la semaine dans la frise, jamais dans le JSON public ; pagination arrêtée.
grep -qF '[Une vidéo aimée (Une chaîne)](https://youtu.be/abc123) — _▶️ sam. 21_' $M \
  && ok "youtube : vidéo aimée" || ko "youtube : vidéo aimée"
grep -q "Vidéo d'avant" $M && ko "youtube : like hors semaine présent" || ok "youtube : like hors semaine ignoré"
grep -q 'P2' $TMP/stderr && ko "youtube : page suivante demandée à tort" || ok "youtube : pagination arrêtée au début de la semaine"
grep -qi 'youtu' $J && ko "FUITE : YouTube dans le JSON public" || ok "youtube : absent du JSON public"

projet_de() { # texte : projet (titre « ## … ») sous lequel la frise range ce texte
  awk -v t="$1" '/^## / { p = substr($0, 4) } index($0, t) { print p; exit }' $M
}

# 8. CalDAV : événements et tâches au bon jour, à l'heure locale, jamais dans le JSON public.
dans_le_jour() { # jour texte : le texte apparaît-il dans la section de ce jour de la frise ?
  awk -v j="### $1" -v t="$2" '/^### / { dedans = ($0 == j) } dedans && index($0, t) { trouve = 1 } END { exit !trouve }' $M
}
dans_le_jour 'mar. 17' '📅 15:30 Visio DLA Solstice @ Jitsi' && ok "caldav : heure locale (TZID) et lieu" || ko "caldav : heure locale (TZID) et lieu"
dans_le_jour 'mer. 18' "📅 09:15 Point Stylo, avec l'équipe R&D" && ok "caldav : UTC converti, ligne repliée, échappements" || ko "caldav : UTC converti, ligne repliée, échappements"
dans_le_jour 'lun. 16' '📅 09:00 Hebdo du lundi _(evenement-recurrent)_' && ok "caldav : récurrent placé sur son jour" || ko "caldav : récurrent placé sur son jour"
dans_le_jour 'jeu. 19' '📅 Paramétrer le simulateur _(tache-terminee)_' && ok "caldav : tâche datée par COMPLETED" || ko "caldav : tâche datée par COMPLETED"
dans_le_jour 'sam. 21' '📅 Terminer la contrib WebComponent _(echeance)_' && ok "caldav : échéance" || ko "caldav : échéance"
dans_le_jour 'ven. 20' '📅 Journée chez Solstice' && ok "caldav : journée entière" || ko "caldav : journée entière"
dans_le_jour 'mar. 17' 'Rétro une semaine sur deux (cette semaine)' && ok "caldav : INTERVAL=2, semaine paire" || ko "caldav : INTERVAL=2, semaine paire"
dans_le_jour 'jeu. 19' 'Mensuel le 19' && ok "caldav : mensuel placé à son jour du mois" || ko "caldav : mensuel placé à son jour du mois"
grep -q 'hors semaine\|Série terminée' $M && ko "caldav : récurrence inactive affichée" || ok "caldav : UNTIL, INTERVAL et mensuel hors semaine écartés"
grep -q 'annulée\|Rappel' $M && ko "caldav : annulé ou alarme présents" || ok "caldav : annulés et alarmes ignorés"
[[ $(projet_de 'Visio DLA') == Solstice ]] \
  && ok "caldav : rattaché au projet d'après le titre" || ko "caldav : rattaché au projet d'après le titre"
grep -qi 'DLA\|Paramétrer le simulateur\|Jitsi\|Hebdo du lundi' $J && ko "FUITE : agenda dans le JSON public" || ok "caldav : absent du JSON public"

# 9. IMAP : en-têtes décodés, dossiers filtrés (UTF-7), projet d'après le dossier, jamais dans le JSON public.
dans_le_jour 'mar. 17' '✉️ Fiche de mission Product Owner (Stylo) — Marcello V.' \
  && ok "imap : objet MIME replié et expéditeur" || ko "imap : objet MIME replié et expéditeur"
dans_le_jour 'jeu. 19' '✉️ Ordre du jour CA — Amélie' && ok "imap : ISO-8859-1 et dossier UTF-7" || ko "imap : ISO-8859-1 et dossier UTF-7"
[[ $(projet_de 'Ordre du jour CA') == Solstice ]] \
  && ok "imap : rattaché au projet d'après le dossier" || ko "imap : rattaché au projet d'après le dossier"
dans_le_jour 'mer. 18' '✉️ Facture — 2 messages (Comptable (lacaserne.example), factures@example.org)' \
  && ok "imap : fil regroupé, adresse seule, domaine de l'expéditeur" || ko "imap : fil regroupé, adresse seule, domaine de l'expéditeur"
grep -q 'noreply' $M && ko "imap : message du lundi suivant (heure locale) présent" || ok "imap : fenêtre en heure locale"
grep -qi 'Product Owner\|Ordre du jour' $J && ko "FUITE : emails dans le JSON public" || ok "imap : absent du JSON public"
dans_le_jour 'mer. 18' "✉️ Recette de l'outil de planning — Camille" && [[ $(projet_de "Recette de l'outil") == Solstice ]] \
  && ok "imap : second compte, rattaché par le compte entier" || ko "imap : second compte, rattaché par le compte entier"
grep -q 'Trash' $TMP/stderr && ko "imap : dossier ignoré du compte quand même lu" || ok "imap : réglage ignorer du compte respecté"
grep -qi 'Recette' $J && ko "FUITE : emails du second compte dans le JSON public" || ok "imap : second compte absent du JSON public"
grep -v '^ *#' $RACINE/bin/weeknote.d/sources/imap.zsh | grep -q 'BODY\[' && ko "imap : BODY[] marquerait les messages comme lus" || ok "imap : BODY.PEEK uniquement"
grep -v '^ *#' $RACINE/bin/weeknote.d/sources/imap.zsh | grep -q 'SELECT' && ko "imap : SELECT au lieu d'EXAMINE" || ok "imap : EXAMINE (lecture seule)"

# 10. Projets déclarés dans les fiches (bloc « weeknotes: »).
[[ $(projet_de 'Bilan financier collectif') == 'La Zone' ]] \
  && ok "fiches : sous-dossier IMAP rattaché au projet le plus précis" || ko "fiches : sous-dossier IMAP rattaché au projet le plus précis"
[[ $(projet_de 'Fiche de mission') == Stylo ]] \
  && ok "fiches : dossier non déclaré, mot de la fiche dans l'objet → projet" || ko "fiches : dossier non déclaré, mot de la fiche dans l'objet → projet"
[[ $(projet_de 'Facture — 2 messages') == détour.studio ]] \
  && ok "fiches : dossier non déclaré, sans mot → détour.studio" || ko "fiches : dossier non déclaré, sans mot → détour.studio"
grep -q 'devis' $TMP/stderr && ko "fiches : dossier ignoré quand même lu" || ok "fiches : imap_ignorer respecté"
[[ $(jq -r '.traces[] | select(.titre == "Manifest v3") | .projet' $J) == détour.studio ]] \
  && ok "fiches : dépôt d'une fiche sans bloc → détour.studio" || ko "fiches : dépôt d'une fiche sans bloc → détour.studio"

# 11. Regroupement des dépôts : plus de trois commits d'un dépôt dans la journée → une ligne.
dans_le_jour 'mer. 18' '🦊 solstice.coop/www : 5 commits' && ok "frise : commits regroupés par dépôt" || ko "frise : commits regroupés par dépôt"
grep -qF '    - [Commit groupé 4](https://gitlab.com/solstice.coop/www/-/commit/c4)' $M \
  && ok "frise : tous les titres sous la ligne de synthèse" || ko "frise : tous les titres sous la ligne de synthèse"
grep -qE '^- \*\*Solstice\*\* : .*mails.*' $M && ok "frise : pistes par projet comptent toutes les sources" || ko "frise : pistes par projet comptent toutes les sources"

# 12. Note pré-remplie par l'archétype, sans aucune donnée privée.
N=$TMP/content/weeknotes/360.md
if [[ -f $N ]]; then
  ok "note créée"
  sed -n '/^keywords:/,/^---/p' $N | grep -qx -- '- Stylo' && sed -n '/^keywords:/,/^---/p' $N | grep -qx -- '- solstice.coop' \
    && ok "note : keywords des projets" || ko "note : keywords des projets"
  [[ $(sed -n '/^## Ce qui/,/^!\[\]/p' $N | grep -v '^$' | sed '1d;$d' | tr '\n' '|') == 'détour.studio|: x|La Zone|: x|Solstice|: x|Stylo|: x|' ]] \
    && ok "note : une section par projet actif (y compris mails et agenda), sans ligne pré-remplie" \
    || ko "note : une section par projet actif (y compris mails et agenda), sans ligne pré-remplie"
  grep -qF '❤️❤️</span> [Un film aimé](https://www.senscritique.com/film/un_film_aime/1)' $N \
    && grep -qF '❤️</span> [CSS Grid Lanes](https://example.org/grid)' $N \
    && ok "note : candidats Hyper/liens" || ko "note : candidats Hyper/liens"
  grep -qiE 'DLA|Jitsi|Hebdo du lundi|simulateur\)|Agnes|Faccini|youtu|Product Owner|Ordre du jour|Bilan financier|Facture' $N \
    && ko "FUITE : donnée privée dans la note" || ok "note : aucune donnée privée"
else
  ko "note non créée"; cat $TMP/stderr
fi
avant=$(md5 -q $N)
$RACINE/bin/weeknote 2026-11-20 --seulement firefox > /dev/null 2> $TMP/stderr2
[[ $(md5 -q $N) == $avant ]] && grep -q 'existe déjà' $TMP/stderr2 && ok "note existante jamais modifiée" || ko "note existante modifiée"
$RACINE/bin/weeknote 2026-11-27 --seulement firefox > /dev/null 2> $TMP/stderr3
[[ ! -f $TMP/content/weeknotes/361.md ]] && grep -q '361-362.md existe déjà' $TMP/stderr3 \
  && ok "note groupée reconnue" || ko "note groupée non reconnue"

# 13. --seulement : un connecteur désigne tous ses comptes ; un compte seul ; une source inconnue.
$RACINE/bin/weeknote 2026-11-27 --seulement imap > /dev/null 2> $TMP/stderr4
grep -q '→ imap:galae' $TMP/stderr4 && grep -q '→ imap:solstice' $TMP/stderr4 && ! grep -q '→ caldav' $TMP/stderr4 \
  && ok "--seulement imap : tous les comptes IMAP" || ko "--seulement imap : tous les comptes IMAP"
$RACINE/bin/weeknote 2026-11-27 --seulement imap:solstice > /dev/null 2> $TMP/stderr5
grep -q '→ imap:solstice' $TMP/stderr5 && ! grep -q '→ imap:galae' $TMP/stderr5 \
  && ok "--seulement imap:solstice : ce compte seul" || ko "--seulement imap:solstice : ce compte seul"
$RACINE/bin/weeknote 2026-11-27 --seulement imap:inconnu >/dev/null 2>&1 && ko "compte inconnu accepté" || ok "compte inconnu refusé"

# 14. Date invalide.
$RACINE/bin/weeknote 2026-13-01 >/dev/null 2>&1 && ko "date invalide acceptée" || ok "date invalide refusée"

print
(( echecs )) && { print "$echecs test(s) en échec."; exit 1 }
print "Tous les tests passent."
