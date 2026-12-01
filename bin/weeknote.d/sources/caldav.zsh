# CalDAV : événements et tâches d'un agenda (testé avec SOGo).
# Pour une tâche terminée, la date qui compte est COMPLETED. SOGo ne déplie pas les
# récurrences : un événement récurrent est placé sur son jour de la semaine, signalé.
# Connecteur sans compte : un compte par section [params.weeknote.caldav.<compte>] de la
# configuration Hugo, avec ces réglages :
#   url           point d'entrée CalDAV (découverte du principal)
#   agenda        nom affiché de l'agenda à lire
#   utilisateur   nom de la variable de weeknote.secrets.env qui porte l'identifiant
#   mot_de_passe  nom de la variable qui porte le mot de passe (passé à curl par stdin)
# Traces privées : elles vont dans la frise, jamais dans le JSON lu par l'archétype.

caldav() { # méthode url profondeur corps
  print -r -- "user = \"$ID_UTILISATEUR:$ID_MOT_DE_PASSE\"" | http "$2" -K - -X "$1" -H "Depth: $3" \
    -H 'Content-Type: application/xml; charset=utf-8' --data "$4" \
    || { warn "caldav:$COMPTE : $1 ${2#*://*/} (profondeur $3) a échoué."; return 1 }
}

xpath() { xmllint --xpath "$1" - 2>/dev/null }

# Contenu iCalendar (VEVENT ou VTODO) → une ligne par composant, champs séparés par des tabulations :
# type, DTSTART, DUE, COMPLETED, SUMMARY, LOCATION, STATUS, RRULE (vide si non récurrent).
caldav_ics() {
  sed -e 's/&#13;//g' -e 's/&lt;/</g' -e 's/&gt;/>/g' -e 's/&quot;/"/g' -e "s/&apos;/'/g" -e 's/&amp;/\&/g' \
  | awk '
    function vide() { ds = ""; due = ""; c = ""; s = ""; loc = ""; st = ""; rr = "" }
    function proc(l,   p, k, v) {
      if (l ~ /^BEGIN:VALARM/) { al = 1; return }
      if (l ~ /^END:VALARM/) { al = 0; return }
      if (l ~ /^BEGIN:(VEVENT|VTODO)$/) { comp = substr(l, 7); inn = 1; vide(); return }
      if (l ~ /^END:(VEVENT|VTODO)$/) {
        if (inn) { gsub(/\t/, " ", s); gsub(/\t/, " ", loc); print comp "\t" ds "\t" due "\t" c "\t" s "\t" loc "\t" st "\t" rr }
        inn = 0; return
      }
      if (!inn || al) return
      p = index(l, ":"); if (!p) return
      k = substr(l, 1, p - 1); v = substr(l, p + 1); sub(/;.*/, "", k)
      if (k == "DTSTART") ds = v; else if (k == "DUE") due = v; else if (k == "COMPLETED") c = v
      else if (k == "SUMMARY") s = v; else if (k == "LOCATION") loc = v; else if (k == "STATUS") st = v
      else if (k == "RRULE") rr = v
    }
    { sub(/\r$/, "") }
    /^[ \t]/ { ligne = ligne substr($0, 2); next }
    { if (NR > 1) proc(ligne); ligne = $0 }
    END { proc(ligne) }'
}

caldav_requete() { # composant début fin (AAAAMMJJ)
  print -r -- "<c:calendar-query xmlns:d=\"DAV:\" xmlns:c=\"urn:ietf:params:xml:ns:caldav\"><d:prop><c:calendar-data/></d:prop><c:filter><c:comp-filter name=\"VCALENDAR\"><c:comp-filter name=\"$1\"><c:time-range start=\"${2}T000000Z\" end=\"${3}T000000Z\"/></c:comp-filter></c:comp-filter></c:filter></c:calendar-query>"
}

source_caldav() { # lundi fin (compte courant : COMPTE, COMPTE_REGLAGES)
  reglages_requis url agenda && identifiants || return
  local url=$(reglage url) nom_agenda=$(reglage agenda)
  local hote=${${url#*://}%%/*}; hote=${url%%://*}://$hote
  local principal home cals n i r href nom agenda=""
  # Marge d'un jour de chaque côté (fuseaux horaires) ; le tri par jour se fait ensuite.
  local de=${$(jour_plus $1 -1)//-/} a=${$(jour_plus $2 +1)//-/}

  # 1. Découverte : principal, dossier des agendas, puis l'agenda voulu.
  principal=$(caldav PROPFIND $url 0 '<d:propfind xmlns:d="DAV:"><d:prop><d:current-user-principal/></d:prop></d:propfind>' \
    | xpath 'string(//*[local-name()="current-user-principal"]/*[local-name()="href"])')
  [[ -n $principal ]] || { warn "caldav:$COMPTE : authentification ou découverte impossible."; return 1 }
  home=$(caldav PROPFIND $hote$principal 0 '<d:propfind xmlns:d="DAV:" xmlns:c="urn:ietf:params:xml:ns:caldav"><d:prop><c:calendar-home-set/></d:prop></d:propfind>' \
    | xpath 'string(//*[local-name()="calendar-home-set"]/*[local-name()="href"])')
  cals=$(caldav PROPFIND $hote$home 1 '<d:propfind xmlns:d="DAV:"><d:prop><d:displayname/><d:resourcetype/></d:prop></d:propfind>')
  n=$(print -r -- "$cals" | xpath 'count(//*[local-name()="response"])')
  for i in {1..${n:-0}}; do
    r="(//*[local-name()=\"response\"])[$i]"
    nom=$(print -r -- "$cals" | xpath "string($r//*[local-name()=\"displayname\"])")
    [[ $nom == $nom_agenda ]] || continue
    # SOGo liste aussi un export « <agenda>.ics » du même nom : on ne garde que l'agenda.
    [[ $(print -r -- "$cals" | xpath "count($r//*[local-name()=\"resourcetype\"]/*[local-name()=\"calendar\"])") == 0 ]] && continue
    agenda=$(print -r -- "$cals" | xpath "string($r/*[local-name()=\"href\"])")
    break
  done
  [[ -n $agenda ]] || { warn "caldav:$COMPTE : agenda « $nom_agenda » introuvable."; return 1 }

  # 2. Événements et tâches.
  local t
  for t in VEVENT VTODO; do
    HTTP_VARIANTE=$t caldav REPORT $hote$agenda 1 "$(caldav_requete $t $de $a)" \
      | xpath '//*[local-name()="calendar-data"]/text()' | caldav_ics
  done | jq -Rn --arg lundi $1 '
    def ical: gsub("\\\\(?<c>[,;\\\\])"; "\(.c)") | gsub("\\\\[nN]"; " ");
    def utc: test("Z$");
    def jour: if utc then strptime("%Y%m%dT%H%M%SZ") | mktime | strflocaltime("%Y-%m-%d") else "\(.[0:4])-\(.[4:6])-\(.[6:8])" end;
    def heure: if length < 15 then null elif utc then strptime("%Y%m%dT%H%M%SZ") | mktime | strflocaltime("%H:%M") else "\(.[9:11]):\(.[11:13])" end;
    def jour_semaine: "\(.[0:4])-\(.[4:6])-\(.[6:8])T00:00:00Z" | fromdateiso8601 | strftime("%u") | tonumber;
    def ymd_epoch: "\(.[0:4])-\(.[4:6])-\(.[6:8])T00:00:00Z" | fromdateiso8601;
    # Une série récurrente a-t-elle une occurrence dans la semaine ? Approximation : UNTIL, FREQ,
    # INTERVAL (hebdomadaire), jour du mois (mensuel) ou date (annuel). BYDAY multiples, COUNT et
    # exceptions ne sont pas gérés.
    def regle_active($debut; $lundi):
      (split(";") | map(split("=") | {(.[0]): .[1]}) | add) as $r
      | ($lundi + "T00:00:00Z" | fromdateiso8601) as $l
      | ($debut | ymd_epoch) as $d
      | ($d - (($debut | jour_semaine) - 1) * 86400) as $lundi_debut
      | (($r.INTERVAL // "1") | tonumber) as $n
      | if $r.UNTIL and (($r.UNTIL | ymd_epoch) < $l) then false
        elif $d >= $l + 7 * 86400 then false
        elif $r.FREQ == "WEEKLY" then ((($l - $lundi_debut) / 604800 | round) % $n) == 0
        elif $r.FREQ == "MONTHLY" then [range(0; 7) | $l + . * 86400 | strftime("%d")] | index([($debut[6:8])]) != null
        elif $r.FREQ == "YEARLY" then [range(0; 7) | $l + . * 86400 | strftime("%m%d")] | index([($debut[4:8])]) != null
        else true end;
    [inputs | split("\t") | {comp: .[0], debut: .[1], echeance: .[2], fini: .[3], titre: (.[4] | ical), lieu: (.[5] | ical), statut: .[6], rrule: (.[7] // "")}
     | select(.statut != "CANCELLED")
     | .recurrent = (.rrule != "")
     | select((.recurrent | not) or (. as $e | $e.rrule | regle_active($e.debut; $lundi)))
     | if .comp == "VTODO" then
         (if .fini != "" then {d: .fini, type: "tache-terminee"} elif .echeance != "" then {d: .echeance, type: "echeance"} else {d: .debut, type: "tache"} end) as $x
         | select($x.d != "")
         | {jour: ($x.d | jour), heure: null, type: $x.type, titre, lieu: null}
       else
         select(.debut != "")
         | .debut as $debut
         | (.rrule | split(";") | map(split("=") | {(.[0]): .[1]}) | add // {}) as $r
         | ($lundi + "T00:00:00Z" | fromdateiso8601) as $l
         | {jour: (if .recurrent | not then .debut | jour
                   elif $r.FREQ == "MONTHLY" then first(range(0; 7) | $l + . * 86400 | select(strftime("%d") == $debut[6:8])) | strftime("%Y-%m-%d")
                   elif $r.FREQ == "YEARLY" then first(range(0; 7) | $l + . * 86400 | select(strftime("%m%d") == $debut[4:8])) | strftime("%Y-%m-%d")
                   elif $r.FREQ == "DAILY" then $lundi
                   else $l + ((.debut | jour_semaine) - 1) * 86400 | strftime("%Y-%m-%d") end),
            heure: (.debut | heure), type: (if .recurrent then "evenement-recurrent" else "evenement" end), titre, lieu}
       end
     | {jour, date: (.jour + "T" + (.heure // "00:00")), source: "caldav", type,
        titre: ((if .heure then .heure + " " else "" end) + .titre + (if (.lieu // "") != "" then " @ " + .lieu else "" end)),
        url: null, cle: ("caldav: " + .titre), prive: true}]'
}
