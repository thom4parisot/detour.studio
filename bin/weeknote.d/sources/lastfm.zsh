# last.fm : écoutes de la semaine (regroupées par jour et par album) et titres aimés.
# L'historique est privé : appels signés avec une session (autorisée une fois dans le navigateur).
# Secrets : LASTFM_KEY, LASTFM_SECRET (https://www.last.fm/api/account/create) ;
# LASTFM_SESSION est obtenue par le script et gardée dans le Trousseau.
# Traces privées : elles vont dans la frise, jamais dans le JSON lu par l'archétype.

: ${LASTFM_USER:=thom4parisot}
LASTFM_API=https://ws.audioscrobbler.com/2.0/

# lastfm_appel paramètres… : appel signé. Les paramètres publics vont dans l'URL (et nomment
# les réponses simulées) ; la clé, la session et la signature passent par stdin (-K -).
lastfm_appel() {
  local -A P
  local k v s="" q=""
  for k v in "$@"; do P[$k]=$v; done
  P[api_key]=$SECRETS[LASTFM_KEY]
  [[ -n ${SECRETS[LASTFM_SESSION]:-} && $P[method] != auth.* ]] && P[sk]=$SECRETS[LASTFM_SESSION]
  # Signature : paramètres triés, « clévaleur » concaténés, suivis du secret, en md5 (via stdin).
  for k in ${(ok)P}; do s+="$k$P[$k]"; done
  local sig=$(print -rn -- "$s$SECRETS[LASTFM_SECRET]" | md5 -q)
  for k in ${(ok)P}; do [[ $k == (api_key|sk) ]] || q+="&$k=$P[$k]"; done
  local r
  r=$({
    print -r -- "data-urlencode = \"api_key=$P[api_key]\""
    [[ -n ${P[sk]:-} ]] && print -r -- "data-urlencode = \"sk=$P[sk]\""
    print -r -- "data-urlencode = \"api_sig=$sig\""
  } | HTTP_TOLERANT=1 http "$LASTFM_API?format=json$q" -G -K -) || return
  if print -r -- "$r" | jq -e '.error' >/dev/null 2>&1; then
    print -r -- "$r" | jq -r .error > $TMP/lastfm-erreur
    warn "lastfm : $(print -r -- "$r" | jq -r '"erreur \(.error) : \(.message)"')"
    return 1
  fi
  print -r -- "$r"
}

# Session : autorisée une fois dans le navigateur, puis gardée dans le Trousseau.
lastfm_session() {
  jeton LASTFM_SESSION && return
  local jeton r
  jeton=$(lastfm_appel method auth.getToken | jq -r '.token // empty')
  [[ -n $jeton ]] || { warn "lastfm : jeton d'autorisation indisponible."; return 1 }
  local url="https://www.last.fm/api/auth/?api_key=$SECRETS[LASTFM_KEY]&token=$jeton"
  info "  Autorise weeknote sur last.fm : $url"
  open "$url" 2>/dev/null
  print -rn -- "  Appuie sur Entrée une fois l'autorisation donnée… " >/dev/tty
  read -r </dev/tty
  r=$(lastfm_appel method auth.getSession token $jeton | jq -r '.session.key // empty')
  [[ -n $r ]] || { warn "lastfm : session refusée (autorisation non donnée ?)."; return 1 }
  jeton_enregistrer LASTFM_SESSION "$r"
}

source_lastfm() { # lundi fin
  secret LASTFM_KEY LASTFM_SECRET || return
  lastfm_session || return
  local de=$(date -j -f '%F %T' "$1 00:00:00" +%s) a=$(date -j -f '%F %T' "$2 00:00:00" +%s) p=1 total r
  local ecoutes=$TMP/lastfm-ecoutes.json aimes=$TMP/lastfm-aimes.json
  print '[]' > $ecoutes; print '[]' > $aimes

  # 1. Écoutes (200 par page). Session refusée (erreur 9) : on la réobtient une fois.
  while :; do
    r=$(lastfm_appel method user.getrecenttracks user $LASTFM_USER from $de to $a limit 200 page $p) || {
      if [[ $p == 1 && $(<$TMP/lastfm-erreur 2>/dev/null) == 9 && -z ${lastfm_reessai:-} ]]; then
        local lastfm_reessai=1
        jeton_oublier LASTFM_SESSION
        lastfm_session && continue
      fi
      return 1
    }
    print -r -- "$r" | jq '[.recenttracks.track | if type == "array" then .[] else . end | select(.date)]' \
      | jq -s '.[0] + .[1]' $ecoutes - > $ecoutes.n && mv $ecoutes.n $ecoutes
    total=$(print -r -- "$r" | jq -r '.recenttracks["@attr"].totalPages // 1 | tonumber')
    (( p >= total )) && break
    (( p++ ))
  done

  # 2. Titres aimés, du plus récent au plus ancien, jusqu'au début de la semaine.
  for p in 1 2 3; do
    r=$(lastfm_appel method user.getlovedtracks user $LASTFM_USER limit 50 page $p) || break
    print -r -- "$r" | jq '[.lovedtracks.track | if type == "array" then .[] else . end]' \
      | jq -s '.[0] + .[1]' $aimes - > $aimes.n && mv $aimes.n $aimes
    (( $(print -r -- "$r" | jq -r '[.lovedtracks.track[]?.date.uts | tonumber] | min // 0') < de )) && break
  done

  jq -n --argjson de $de --argjson a $a '
    def jour: tonumber | strflocaltime("%Y-%m-%d");
    def url($artiste; $album): "https://www.last.fm/music/" + ($artiste | @uri) + (if $album != "" then "/" + ($album | @uri) else "" end);
    ($ecoutes[0]
      | map({jour: (.date.uts | jour), artiste: .artist["#text"], album: .album["#text"]})
      | group_by([.jour, .artiste, .album])
      | map(.[0] + {n: length})
      | map({jour, source: "lastfm", type: "ecoute", titre: (.artiste + (if .album != "" then " — " + .album else "" end)),
             url: url(.artiste; .album), n, cle: "lastfm", prive: true})) +
    ($aimes[0]
      | map(select((.date.uts | tonumber) as $t | $t >= $de and $t < $a))
      | map({jour: (.date.uts | jour), source: "lastfm", type: "titre-aime", titre: (.artist.name + " — " + .name),
             url, coeur: true, cle: "lastfm", prive: true}))
  ' --slurpfile ecoutes $ecoutes --slurpfile aimes $aimes
}
