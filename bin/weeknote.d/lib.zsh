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

# http URL [options curl…] : corps de la réponse sur stdout ; échec sur une erreur HTTP,
# sauf avec HTTP_TOLERANT=1 (pour lire le message d'erreur JSON d'une API).
# Avec WEEKNOTE_FIXTURES, lit $WEEKNOTE_FIXTURES/http/<clé> au lieu d'appeler le réseau ;
# HTTP_VARIANTE distingue deux requêtes différentes sur une même URL (REPORT CalDAV…).
http() {
  local url=$1; shift
  if [[ -n ${WEEKNOTE_FIXTURES:-} ]]; then
    local f=$WEEKNOTE_FIXTURES/http/$(http_cle "$url")${HTTP_VARIANTE:+.$HTTP_VARIANTE}
    [[ -f $f ]] || { warn "réponse simulée absente : ${f:t}"; return 22 }
    cat "$f"
    return
  fi
  local -a opts=(-sSL --max-time 30 -A 'weeknote (detour.studio)')
  [[ -n ${HTTP_TOLERANT:-} ]] || opts+=(-f)
  curl $opts "$@" "$url"
}

# Nom de fichier d'une réponse simulée : l'URL sans le schéma, caractères spéciaux remplacés.
http_cle() {
  local k=${1#*://}
  print -r -- "${k//[^A-Za-z0-9._-]/_}"
}

# --- Secrets ----------------------------------------------------------------
# Fichier dotenv chiffré par sops, versionné dans le dépôt ; clé age dans le Trousseau.
# Il contient ce que l'on saisit soi-même et s'édite à la main (voir le README) :
# le script ne demande rien et n'y écrit jamais.

: ${WEEKNOTE_SECRETS:=$RACINE/weeknote.secrets.env}
: ${WEEKNOTE_TROUSSEAU:=weeknote}
export SOPS_AGE_KEY_CMD="security find-generic-password -s $WEEKNOTE_TROUSSEAU -a age -w"
typeset -gA SECRETS
SECRETS_CHARGES=0

secrets_charger() {
  (( SECRETS_CHARGES )) && return
  SECRETS_CHARGES=1
  local f=$WEEKNOTE_SECRETS clair l
  if [[ -n ${WEEKNOTE_FIXTURES:-} ]]; then
    f=$WEEKNOTE_FIXTURES/secrets.env
    [[ -f $f ]] && clair=$(<$f)
  elif [[ -f $f ]]; then
    clair=$(sops decrypt --input-type dotenv --output-type dotenv "$f") \
      || die "Déchiffrement de $f impossible (clé age absente du Trousseau ?)."
  fi
  for l in ${(f)clair}; do
    [[ $l == \#* || $l != *=* ]] && continue
    SECRETS[${l%%=*}]=${l#*=}
  done
}

# secret NOM… : vérifie que les secrets sont renseignés ; sinon, dit lesquels ajouter.
secret() {
  secrets_charger
  local n
  local -a manquants
  for n in "$@"; do [[ -n ${SECRETS[$n]:-} ]] || manquants+=($n); done
  (( $#manquants )) || return 0
  warn "secret(s) à ajouter dans ${WEEKNOTE_SECRETS:t} : ${(j:, :)manquants} (voir le README)."
  return 1
}

# --- Comptes -----------------------------------------------------------------
# Un connecteur (imap, caldav) ne connaît aucun compte : ils sont déclarés dans la
# configuration Hugo, sous [params.weeknote.<connecteur>.<compte>], et `weeknote` crée
# une source par compte (« imap:galae »). Pendant la collecte d'un compte, COMPTE
# porte son nom et COMPTE_REGLAGES ses réglages (JSON).

# comptes_charger : lit [params.weeknote] dans WEEKNOTE_COMPTES (JSON, {} si absent).
comptes_charger() {
  WEEKNOTE_COMPTES='{}'
  (( $+commands[hugo] )) || { warn "hugo absent : comptes de [params.weeknote] non lus."; return }
  WEEKNOTE_COMPTES=$(cd $RACINE && hugo config --format json 2>/dev/null | jq -c '.params.weeknote // {}') \
    || { WEEKNOTE_COMPTES='{}'; warn "configuration Hugo illisible : comptes de [params.weeknote] non lus." }
}

# comptes CONNECTEUR : noms des comptes déclarés pour ce connecteur.
comptes() { print -r -- "$WEEKNOTE_COMPTES" | jq -r --arg c $1 '.[$c] // {} | keys[]' }

# reglage CLÉ : valeur d'un réglage du compte courant (vide si absent ; une liste, une ligne par valeur).
reglage() { print -r -- "$COMPTE_REGLAGES" | jq -r --arg k $1 '.[$k] // empty | if type == "array" then .[] else . end' }

# reglages_requis CLÉ… : vérifie que le compte courant les déclare ; sinon, dit lesquels ajouter.
reglages_requis() {
  local k
  local -a manquants
  for k in "$@"; do [[ -n $(reglage $k) ]] || manquants+=($k); done
  (( $#manquants )) || return 0
  warn "$COMPTE : réglage(s) à compléter dans la configuration Hugo : ${(j:, :)manquants}."
  return 1
}

# identifiants : vérifie les secrets nommés par les réglages utilisateur et mot_de_passe ;
# définit ID_UTILISATEUR et ID_MOT_DE_PASSE, échappés pour une chaîne entre guillemets.
identifiants() {
  reglages_requis utilisateur mot_de_passe || return
  local nu=$(reglage utilisateur) np=$(reglage mot_de_passe)
  secret $nu $np || return
  ID_UTILISATEUR=${SECRETS[$nu]//\\/\\\\}; ID_UTILISATEUR=${ID_UTILISATEUR//\"/\\\"}
  ID_MOT_DE_PASSE=${SECRETS[$np]//\\/\\\\}; ID_MOT_DE_PASSE=${ID_MOT_DE_PASSE//\"/\\\"}
}

# --- Jetons obtenus ----------------------------------------------------------
# Ce que le script obtient lui-même (session last.fm, refresh token YouTube) reste sur
# la machine, dans le Trousseau (service $WEEKNOTE_TROUSSEAU, compte = nom du jeton) :
# jamais dans le fichier versionné. Valeurs passées à `security` par stdin.

# jeton NOM : charge $SECRETS[NOM] depuis le Trousseau ; échoue s'il est absent.
jeton() {
  secrets_charger
  [[ -n ${SECRETS[$1]:-} ]] && return
  [[ -n ${WEEKNOTE_FIXTURES:-} ]] && return 1
  local v
  v=$(security find-generic-password -s $WEEKNOTE_TROUSSEAU -a $1 -w 2>/dev/null) || return 1
  SECRETS[$1]=$v
}

# jeton_enregistrer NOM VALEUR
jeton_enregistrer() {
  SECRETS[$1]=$2
  [[ -n ${WEEKNOTE_FIXTURES:-} ]] && return
  local v=${2//\\/\\\\}; v=${v//\"/\\\"}
  print -r -- "add-generic-password -U -s $WEEKNOTE_TROUSSEAU -a $1 -l \"weeknote $1\" -w \"$v\"" \
    | security -i >/dev/null || { warn "enregistrement de $1 dans le Trousseau impossible."; return 1 }
  info "  $1 enregistré dans le Trousseau."
}

# jeton_oublier NOM : retire un jeton expiré ou refusé (il sera réobtenu).
jeton_oublier() {
  unset "SECRETS[$1]"
  [[ -n ${WEEKNOTE_FIXTURES:-} ]] && return
  security delete-generic-password -s $WEEKNOTE_TROUSSEAU -a $1 >/dev/null 2>&1
  return 0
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

# Rattachement d'une trace à un projet (définitions jq ; $projets vient de fiches.pl).
#   Hyper/liens : SensCritique, Firefox, YouTube, last.fm ;
#   dépôts : chemin hôte/propriétaire/dépôt déclaré par une fiche ;
#   IMAP : dossier déclaré ou sous-dossier (le chemin le plus long l'emporte),
#          sinon un mot de la fiche dans l'objet ;
#   agenda : un mot de la fiche dans le titre de l'événement ;
#   sinon : détour.studio.
JQ_PROJETS='
def bas: ascii_downcase;
def sous_chemin($c): (bas) as $d | ($c | bas) as $c | $d == $c or ($d | startswith($c + "/"));
def depot: if .source == "github" then "github.com/" + (.cle | bas)
  elif (.source | startswith("gitlab:")) then (.source | ltrimstr("gitlab:")) + "/" + (.cle | bas)
  else null end;
def ignoree: .source == "imap" and (.dossier as $d | any($projets[].imap_ignorer[]; . as $c | $d | sous_chemin($c)));
def projet: . as $t
  | (if (.source | IN("senscritique", "firefox", "youtube", "lastfm")) then {section: "Hyper/liens", keyword: null}
     elif .source == "imap" then ([$projets[] | . as $p | .imap[] | . as $c | select($t.dossier | sous_chemin($c)) | {p: $p, n: ($c | length)}] | max_by(.n) | .p)
       // first($projets[] | select(any(.mots[]; . as $m | $t.objet | bas | contains($m | bas))))
     elif .source == "caldav" then first($projets[] | select(any(.mots[]; . as $m | $t.titre | bas | contains($m | bas))))
     else depot as $d | if $d then first($projets[] | select(.depots | index([$d]))) else null end
     end) // {section: "détour.studio", keyword: null};
'
