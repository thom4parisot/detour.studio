# YouTube : vidéos aimées dans la semaine (playlist « LL »), avec la date du like.
# OAuth « device flow » en lecture seule (youtube.readonly).
# Secrets : YOUTUBE_CLIENT_ID, YOUTUBE_CLIENT_SECRET (client Google « TV et périphériques
# à saisie limitée ») ; YOUTUBE_REFRESH_TOKEN est obtenu par le script et gardé dans le Trousseau.
# Traces privées : elles vont dans la frise, jamais dans le JSON lu par l'archétype.

YOUTUBE_OAUTH=https://oauth2.googleapis.com

# youtube_post URL paramètres… : POST de formulaire, paramètres passés par stdin (-K -).
youtube_post() {
  local url=$1 k v; shift
  for k v in "$@"; do print -r -- "data-urlencode = \"$k=${v//\"/\\\"}\""; done \
    | HTTP_TOLERANT=1 http "$url" -K -
}

# Autorisation (une seule fois) : code à saisir sur google.com/device, puis attente.
youtube_autoriser() {
  local r dev intervalle jeton err
  r=$(youtube_post $YOUTUBE_OAUTH/device/code \
    client_id "$SECRETS[YOUTUBE_CLIENT_ID]" scope https://www.googleapis.com/auth/youtube.readonly) || return
  dev=$(print -r -- "$r" | jq -r '.device_code // empty')
  [[ -n $dev ]] || { warn "youtube : $(print -r -- "$r" | jq -r '"\(.error) \(.error_description // "")"')"; return 1 }
  intervalle=$(print -r -- "$r" | jq -r '.interval // 5')
  info "  Autorise weeknote sur $(print -r -- "$r" | jq -r .verification_url) avec le code : $(print -r -- "$r" | jq -r .user_code)"
  while :; do
    sleep $intervalle
    r=$(youtube_post $YOUTUBE_OAUTH/token client_id "$SECRETS[YOUTUBE_CLIENT_ID]" \
      client_secret "$SECRETS[YOUTUBE_CLIENT_SECRET]" device_code $dev \
      grant_type urn:ietf:params:oauth:grant-type:device_code 2>/dev/null)
    jeton=$(print -r -- "$r" | jq -r '.refresh_token // empty')
    [[ -n $jeton ]] && break
    err=$(print -r -- "$r" | jq -r '.error // "inconnue"')
    case $err in
      authorization_pending) ;;
      slow_down) (( intervalle += 5 )) ;;
      *) warn "youtube : autorisation refusée ($err)."; return 1 ;;
    esac
  done
  jeton_enregistrer YOUTUBE_REFRESH_TOKEN "$jeton"
}

# Jeton d'accès (une heure) à partir du refresh token ; il reste en mémoire.
youtube_acces() {
  local r
  r=$(youtube_post $YOUTUBE_OAUTH/token client_id "$SECRETS[YOUTUBE_CLIENT_ID]" \
    client_secret "$SECRETS[YOUTUBE_CLIENT_SECRET]" refresh_token "$SECRETS[YOUTUBE_REFRESH_TOKEN]" \
    grant_type refresh_token 2>/dev/null)
  YOUTUBE_ACCES=$(print -r -- "$r" | jq -r '.access_token // empty' 2>/dev/null)
  [[ -n $YOUTUBE_ACCES ]] && return
  warn "youtube : refresh token refusé ($(print -r -- "$r" | jq -r '.error // "?"' 2>/dev/null))."
  return 1
}

source_youtube() { # lundi fin
  secret YOUTUBE_CLIENT_ID YOUTUBE_CLIENT_SECRET || return
  # Refresh token absent, expiré ou révoqué : nouvelle autorisation.
  if ! { jeton YOUTUBE_REFRESH_TOKEN && youtube_acces }; then
    jeton_oublier YOUTUBE_REFRESH_TOKEN
    youtube_autoriser && youtube_acces || return
  fi
  local debut=$1 fin=$2 page="" r likes=$TMP/youtube-likes.json
  print '[]' > $likes

  # Playlist des likes, du plus récent au plus ancien, jusqu'au début de la semaine.
  while :; do
    r=$(print -r -- "header = \"Authorization: Bearer $YOUTUBE_ACCES\"" \
      | http "https://www.googleapis.com/youtube/v3/playlistItems?part=snippet&playlistId=LL&maxResults=50${page:+&pageToken=$page}" -K -) || return
    print -r -- "$r" | jq '.items // []' | jq -s '.[0] + .[1]' $likes - > $likes.n && mv $likes.n $likes
    page=$(print -r -- "$r" | jq -r '.nextPageToken // empty')
    [[ -z $page || $(print -r -- "$r" | jq -r "$JQ_DATES"' [.items[].snippet.publishedAt | jour] | min // ""') < $debut ]] && break
  done

  jq "$JQ_DATES"'map(.snippet | {
      jour: (.publishedAt | jour), date: .publishedAt, source: "youtube", type: "video-aimee",
      titre: (.title + (if .videoOwnerChannelTitle then " (" + .videoOwnerChannelTitle + ")" else "" end)),
      url: ("https://youtu.be/" + .resourceId.videoId), cle: "youtube", prive: true
    })' $likes
}
