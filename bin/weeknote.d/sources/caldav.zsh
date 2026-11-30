# CalDAV : événements et tâches d'un agenda (SOGo chez Galae).
# Pour une tâche terminée, la date qui compte est COMPLETED. SOGo ne déplie pas les
# récurrences : un événement récurrent est placé sur son jour de la semaine, signalé.
# Secrets : GALAE_USER, GALAE_PASSWORD. Identifiants passés à curl par stdin.
# Traces privées : elles vont dans la frise, jamais dans le JSON lu par l'archétype.

: ${CALDAV_URL:=https://mail.galae.net/SOGo/dav/}
: ${CALDAV_AGENDA:=détour.studio}

caldav() { # méthode url profondeur corps
  local u=${SECRETS[GALAE_USER]//\\/\\\\} p=${SECRETS[GALAE_PASSWORD]//\\/\\\\}
  u=${u//\"/\\\"}; p=${p//\"/\\\"}
  print -r -- "user = \"$u:$p\"" | http "$2" -K - -X "$1" -H "Depth: $3" \
    -H 'Content-Type: application/xml; charset=utf-8' --data "$4" \
    || { warn "caldav : $1 ${2#*://*/} (profondeur $3) a échoué."; return 1 }
}

xpath() { xmllint --xpath "$1" - 2>/dev/null }

# Contenu iCalendar (VEVENT ou VTODO) → une ligne par composant, champs séparés par des tabulations :
# type, DTSTART, DUE, COMPLETED, SUMMARY, LOCATION, STATUS, récurrent (0/1).
caldav_ics() {
  sed -e 's/&#13;//g' -e 's/&lt;/</g' -e 's/&gt;/>/g' -e 's/&quot;/"/g' -e "s/&apos;/'/g" -e 's/&amp;/\&/g' \
  | awk '
    function vide() { ds = ""; due = ""; c = ""; s = ""; loc = ""; st = ""; rr = 0 }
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
      else if (k == "RRULE") rr = 1
    }
    { sub(/\r$/, "") }
    /^[ \t]/ { ligne = ligne substr($0, 2); next }
    { if (NR > 1) proc(ligne); ligne = $0 }
    END { proc(ligne) }'
}

caldav_requete() { # composant début fin (AAAAMMJJ)
  print -r -- "<c:calendar-query xmlns:d=\"DAV:\" xmlns:c=\"urn:ietf:params:xml:ns:caldav\"><d:prop><c:calendar-data/></d:prop><c:filter><c:comp-filter name=\"VCALENDAR\"><c:comp-filter name=\"$1\"><c:time-range start=\"${2}T000000Z\" end=\"${3}T000000Z\"/></c:comp-filter></c:comp-filter></c:filter></c:calendar-query>"
}

source_caldav() { # lundi fin
  secret GALAE_USER GALAE_PASSWORD || return
  local hote=${CALDAV_URL%%/SOGo*} principal home cals n i r href nom agenda=""
  # Marge d'un jour de chaque côté (fuseaux horaires) ; le tri par jour se fait ensuite.
  local de=${$(jour_plus $1 -1)//-/} a=${$(jour_plus $2 +1)//-/}

  # 1. Découverte : principal, dossier des agendas, puis l'agenda voulu.
  principal=$(caldav PROPFIND $CALDAV_URL 0 '<d:propfind xmlns:d="DAV:"><d:prop><d:current-user-principal/></d:prop></d:propfind>' \
    | xpath 'string(//*[local-name()="current-user-principal"]/*[local-name()="href"])')
  [[ -n $principal ]] || { warn "caldav : authentification ou découverte impossible."; return 1 }
  home=$(caldav PROPFIND $hote$principal 0 '<d:propfind xmlns:d="DAV:" xmlns:c="urn:ietf:params:xml:ns:caldav"><d:prop><c:calendar-home-set/></d:prop></d:propfind>' \
    | xpath 'string(//*[local-name()="calendar-home-set"]/*[local-name()="href"])')
  cals=$(caldav PROPFIND $hote$home 1 '<d:propfind xmlns:d="DAV:"><d:prop><d:displayname/><d:resourcetype/></d:prop></d:propfind>')
  n=$(print -r -- "$cals" | xpath 'count(//*[local-name()="response"])')
  for i in {1..${n:-0}}; do
    r="(//*[local-name()=\"response\"])[$i]"
    nom=$(print -r -- "$cals" | xpath "string($r//*[local-name()=\"displayname\"])")
    [[ $nom == $CALDAV_AGENDA ]] || continue
    # SOGo liste aussi un export « <agenda>.ics » du même nom : on ne garde que l'agenda.
    [[ $(print -r -- "$cals" | xpath "count($r//*[local-name()=\"resourcetype\"]/*[local-name()=\"calendar\"])") == 0 ]] && continue
    agenda=$(print -r -- "$cals" | xpath "string($r/*[local-name()=\"href\"])")
    break
  done
  [[ -n $agenda ]] || { warn "caldav : agenda « $CALDAV_AGENDA » introuvable."; return 1 }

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
    [inputs | split("\t") | {comp: .[0], debut: .[1], echeance: .[2], fini: .[3], titre: (.[4] | ical), lieu: (.[5] | ical), statut: .[6], recurrent: (.[7] == "1")}
     | select(.statut != "CANCELLED")
     | if .comp == "VTODO" then
         (if .fini != "" then {d: .fini, type: "tache-terminee"} elif .echeance != "" then {d: .echeance, type: "echeance"} else {d: .debut, type: "tache"} end) as $x
         | select($x.d != "")
         | {jour: ($x.d | jour), heure: null, type: $x.type, titre, lieu: null}
       else
         select(.debut != "")
         | {jour: (if .recurrent
                   then ($lundi + "T00:00:00Z" | fromdateiso8601) + ((.debut | jour_semaine) - 1) * 86400 | strftime("%Y-%m-%d")
                   else .debut | jour end),
            heure: (.debut | heure), type: (if .recurrent then "evenement-recurrent" else "evenement" end), titre, lieu}
       end
     | {jour, date: (.jour + "T" + (.heure // "00:00")), source: "caldav", type,
        titre: ((if .heure then .heure + " " else "" end) + .titre + (if (.lieu // "") != "" then " @ " + .lieu else "" end)),
        url: null, cle: ("caldav: " + .titre), prive: true}]'
}
