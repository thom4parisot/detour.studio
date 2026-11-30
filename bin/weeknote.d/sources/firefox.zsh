# Firefox : favoris du dossier « vivre la vie/<année ISO>/d<semaine ISO> », avec leurs étiquettes.
# macOS protège le profil : lancer weeknote depuis un terminal autorisé (Terminal.app, iTerm).
# La base est copiée dans un dossier temporaire pour lire aussi les ajouts récents (fichier -wal).

: ${FIREFOX_RACINE:=$HOME/Library/Application Support/Firefox}
: ${FIREFOX_DOSSIER:=vivre la vie}

firefox_profil() {
  [[ -n ${FIREFOX_PROFIL:-} ]] && { print -r -- $FIREFOX_PROFIL; return }
  local p
  [[ -r "$FIREFOX_RACINE/profiles.ini" ]] || {
    warn "firefox : profil illisible. macOS le protège : lance weeknote depuis Terminal.app ou iTerm (pas depuis le terminal de l'app Claude)."
    return 1
  }
  p=$(awk -F= '/^\[Install/ { i = 1; next } /^\[/ { i = 0 } i && $1 == "Default" { print $2; exit }' \
    "$FIREFOX_RACINE/profiles.ini") || return
  [[ -n $p ]] || { warn "firefox : profil par défaut introuvable dans profiles.ini."; return 1 }
  print -r -- "$FIREFOX_RACINE/$p"
}

source_firefox() { # lundi fin
  local profil copie annee=$ISO_ANNEE sem=$ISO_SEMAINE
  profil=$(firefox_profil) || return
  [[ -r $profil/places.sqlite ]] || { warn "firefox : $profil/places.sqlite illisible (droits macOS ?)."; return 1 }
  copie=$TMP/firefox; mkdir -p $copie
  cp "$profil"/places.sqlite(N) "$profil"/places.sqlite-wal(N) $copie/ || return
  sqlite3 -json $copie/places.sqlite "
    WITH dossier AS (
      SELECT s.id FROM moz_bookmarks s
      JOIN moz_bookmarks a ON s.parent = a.id
      JOIN moz_bookmarks r ON a.parent = r.id
      WHERE r.title = '${FIREFOX_DOSSIER//\'/\'\'}' AND trim(a.title, '''') = '$annee'
        AND s.title IN ('d$sem', 'd${sem#0}')
    ),
    tags AS (SELECT id, title FROM moz_bookmarks WHERE parent = (SELECT id FROM moz_bookmarks WHERE guid = 'tags________'))
    SELECT b.dateAdded / 1000000 AS ts, coalesce(b.title, p.title) AS titre, p.url,
      (SELECT group_concat(tags.title, ',') FROM moz_bookmarks e JOIN tags ON e.parent = tags.id WHERE e.fk = p.id) AS etiquettes
    FROM moz_bookmarks b JOIN dossier ON b.parent = dossier.id JOIN moz_places p ON b.fk = p.id
    WHERE b.type = 1 ORDER BY b.dateAdded;" \
  | jq -s --arg lundi $1 --arg dimanche $(jour_plus $2 -1) '(.[0] // []) | map({
      jour: (.ts | strflocaltime("%Y-%m-%d")), date: (.ts | todate), source: "firefox", type: "favori",
      titre, url, etiquettes: ((.etiquettes // "") | split(",") | map(select(. != ""))), cle: "firefox"
    })
    # Un favori rangé dans le dossier de la semaine compte pour la semaine, même ajouté avant ou après.
    | map(if .jour < $lundi then .jour = $lundi elif .jour > $dimanche then .jour = $dimanche else . end)'
}
