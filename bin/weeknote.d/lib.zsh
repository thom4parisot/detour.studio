# Fonctions communes à `weeknote` et à ses sources.
# Chargé par `bin/weeknote` ; ne s'exécute pas seul.

export TZ=Europe/Paris

# Messages sur stderr (stdout est réservé au JSON des sources).
info() { print -r -- "$*" >&2 }
warn() { print -r -- "⚠️  $*" >&2 }
die() { print -r -- "❌ $*" >&2; exit 1 }

# --- Dates ------------------------------------------------------------------

# Date AAAA-MM-JJ décalée de n jours (calcul en UTC pour éviter les changements d'heure).
jour_plus() { date -j -u -v${2}d -f %F "$1" +%F }

# semaine AAAA-MM-JJ : définit LUNDI, FIN (lundi suivant, exclu), NUMERO, ISO_ANNEE, ISO_SEMAINE.
semaine() {
  local d=$1 u
  [[ $d == <1900-2999>-<01-12>-<01-31> ]] || die "Date invalide : $d (attendu : AAAA-MM-JJ)"
  u=$(date -j -u -f %F "$d" +%u 2>/dev/null) || die "Date invalide : $d"
  LUNDI=$(jour_plus "$d" -$(( u - 1 )))
  FIN=$(jour_plus "$LUNDI" +7)
  NUMERO=$(( ( $(date -j -u -f %F "$LUNDI" +%s) - $(date -j -u -f %F 2019-12-30 +%s) ) / 604800 + 1 ))
  ISO_ANNEE=$(date -j -u -f %F "$LUNDI" +%G)
  ISO_SEMAINE=$(date -j -u -f %F "$LUNDI" +%V)
}

# --- HTTP -------------------------------------------------------------------

# http URL [options curl…] : corps de la réponse sur stdout.
# Avec WEEKNOTE_FIXTURES, lit $WEEKNOTE_FIXTURES/http/<clé> au lieu d'appeler le réseau.
http() {
  local url=$1; shift
  if [[ -n ${WEEKNOTE_FIXTURES:-} ]]; then
    local f=$WEEKNOTE_FIXTURES/http/$(http_cle "$url")
    [[ -f $f ]] || { warn "réponse simulée absente : ${f:t}"; return 22 }
    cat "$f"
    return
  fi
  curl -sSfL --max-time 30 -A 'weeknote (detour.studio)' "$@" "$url"
}

# Nom de fichier d'une réponse simulée : l'URL sans le schéma, caractères spéciaux remplacés.
http_cle() {
  local k=${1#*://}
  print -r -- "${k//[^A-Za-z0-9._-]/_}"
}

# --- Secrets ----------------------------------------------------------------
# Fichier dotenv chiffré par sops ; clé age dans le Trousseau macOS.

: ${WEEKNOTE_SECRETS:=$HOME/.config/weeknote/secrets.env}
: ${WEEKNOTE_TROUSSEAU:=weeknote}
typeset -gA SECRETS
SECRETS_CHARGES=0

secrets_charger() {
  (( SECRETS_CHARGES )) && return
  SECRETS_CHARGES=1
  if [[ -n ${WEEKNOTE_FIXTURES:-} ]]; then
    local f=$WEEKNOTE_FIXTURES/secrets.env l
    [[ -f $f ]] && for l in ${(f)"$(<$f)"}; do
      [[ $l == \#* || $l != *=* ]] && continue
      SECRETS[${l%%=*}]=${l#*=}
    done
    return
  fi
  [[ -f $WEEKNOTE_SECRETS ]] || return 0
  export SOPS_AGE_KEY_CMD="security find-generic-password -s $WEEKNOTE_TROUSSEAU -a age -w"
  local clair l
  clair=$(sops decrypt --input-type dotenv --output-type dotenv "$WEEKNOTE_SECRETS") \
    || die "Déchiffrement de $WEEKNOTE_SECRETS impossible."
  for l in ${(f)clair}; do
    [[ $l == \#* || $l != *=* ]] && continue
    SECRETS[${l%%=*}]=${l#*=}
  done
}

# secret NOM "Invite" : garantit $SECRETS[NOM] ; le demande (saisie masquée) et l'enregistre
# s'il est absent. À appeler hors de $(…) : un sous-shell perdrait la valeur saisie.
secret() {
  secrets_charger
  [[ -n ${SECRETS[$1]:-} ]] && return
  [[ -n ${WEEKNOTE_FIXTURES:-} ]] && { warn "secret simulé absent : $1"; return 1 }
  { : </dev/tty } 2>/dev/null || { warn "secret $1 absent, et pas de terminal pour le demander."; return 1 }
  local v
  # (le « read "v?invite" » de zsh n'affiche l'invite qu'en shell interactif)
  print -rn -- "${2:-$1} : " >/dev/tty
  read -rs v </dev/tty; print >/dev/tty
  [[ -n $v ]] || { warn "secret $1 vide."; return 1 }
  secret_enregistrer "$1" "$v"
}

# secret_enregistrer NOM VALEUR : met à jour le fichier chiffré (valeur passée par stdin).
secret_enregistrer() {
  SECRETS[$1]=$2
  [[ -n ${WEEKNOTE_FIXTURES:-} ]] && return
  [[ -f $WEEKNOTE_SECRETS ]] || secrets_init
  export SOPS_AGE_KEY_CMD="security find-generic-password -s $WEEKNOTE_TROUSSEAU -a age -w"
  print -rn -- "$2" | jq -Rs . | sops set --value-stdin "$WEEKNOTE_SECRETS" "[\"$1\"]" \
    || die "Enregistrement de $1 impossible."
}

# Création de la clé age (Trousseau) et du fichier de secrets chiffré.
secrets_init() {
  command -v sops >/dev/null || die "sops absent : brew install sops"
  if ! security find-generic-password -s $WEEKNOTE_TROUSSEAU -a age >/dev/null 2>&1; then
    command -v age-keygen >/dev/null || die "age-keygen absent : brew install age"
    local cle
    cle=$(age-keygen 2>/dev/null | grep '^AGE-SECRET-KEY')
    print -r -- "add-generic-password -s $WEEKNOTE_TROUSSEAU -a age -l weeknote -w \"$cle\"" | security -i \
      || die "Enregistrement de la clé dans le Trousseau impossible."
    info "Clé age enregistrée dans le Trousseau (service « $WEEKNOTE_TROUSSEAU »)."
  fi
  if [[ -f $WEEKNOTE_SECRETS ]]; then
    info "$WEEKNOTE_SECRETS existe déjà."
    return
  fi
  local pub
  pub=$(security find-generic-password -s $WEEKNOTE_TROUSSEAU -a age -w | age-keygen -y 2>/dev/null) \
    || die "Lecture de la clé publique impossible (age-keygen requis à l'initialisation)."
  mkdir -p "${WEEKNOTE_SECRETS:h}"
  print -r -- 'WEEKNOTE=1' \
    | sops encrypt --age "$pub" --input-type dotenv --output-type dotenv \
        --filename-override "$WEEKNOTE_SECRETS" > "$WEEKNOTE_SECRETS" \
    || die "Création de $WEEKNOTE_SECRETS impossible."
  info "Fichier de secrets créé : $WEEKNOTE_SECRETS"
}

# secrets_oublier NOM… : retire des secrets du fichier chiffré (ils seront redemandés).
secrets_oublier() {
  (( $# )) || die "Usage : weeknote oublier NOM… (voir « weeknote secrets »)"
  [[ -f $WEEKNOTE_SECRETS ]] || die "$WEEKNOTE_SECRETS absent."
  export SOPS_AGE_KEY_CMD="security find-generic-password -s $WEEKNOTE_TROUSSEAU -a age -w"
  local n
  for n in "$@"; do
    sops unset --idempotent "$WEEKNOTE_SECRETS" "[\"$n\"]" && info "$n oublié." || warn "$n : impossible de l'oublier."
  done
}

# Liste des noms de secrets connus (jamais les valeurs).
secrets_lister() {
  secrets_charger
  print -rl -- ${(ok)SECRETS}
}

# --- JSON -------------------------------------------------------------------

# Définitions jq communes : `epoch` lit une date ISO 8601 (Z ou décalage, fractions
# de seconde tolérées) ; `jour` en donne le jour local AAAA-MM-JJ.
JQ_DATES='
def epoch:
  capture("^(?<d>[0-9]{4}-[0-9]{2}-[0-9]{2}T[0-9]{2}:[0-9]{2}:[0-9]{2})(\\.[0-9]+)?(?<z>Z|[+-][0-9]{2}:?[0-9]{2})?$") as $c
  | ($c.d + "Z" | fromdateiso8601)
    - (if ($c.z // "Z") == "Z" then 0
       else ($c.z | (.[1:3] | tonumber) * 3600 + (.[-2:] | tonumber) * 60) * (if $c.z[0:1] == "-" then -1 else 1 end)
       end);
def jour: epoch | strflocaltime("%Y-%m-%d");
'
