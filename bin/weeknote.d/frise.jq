# Frise privée de la semaine (_collecte/<n°>.md), à partir du JSON complet.
# Entrée : {numero, iso, debut, fin, echecs, traces: [...]}

def jours: ["lun.", "mar.", "mer.", "jeu.", "ven.", "sam.", "dim."];
def jour_semaine: strptime("%Y-%m-%d") | mktime | strftime("%u") | tonumber;
def libelle: "\(jours[jour_semaine - 1]) \(.[8:10] | tonumber)";
def icone: {
  "github": "🐙", "gitlab:gitlab.com": "🦊", "gitlab:framagit.org": "🦊",
  "senscritique": "🎬", "firefox": "🔖", "lastfm": "🎵", "youtube": "▶️",
  "caldav": "📅", "imap": "✉️"
}[.source] // "•";
def lien: if .url then "[\(.titre)](\(.url))" else .titre end;
def ligne: "\(icone) \(lien)"
  + (if .type and (.type | IN("commit", "favori", "ecoute", "evenement", "email") | not) then " _(\(.type))_" else "" end)
  + (if .n then " ×\(.n)" else "" end)
  + (if .coeur then " ❤️" else "" end)
  + (if (.etiquettes // []) | length > 0 then " `\(.etiquettes | join("` `"))`" else "" end);

. as $s
| [range(0; 7) as $i | ($s.debut + "T00:00:00Z" | fromdateiso8601 + $i * 86400 | strftime("%Y-%m-%d"))] as $semaine
| ($s.traces | group_by(.jour) | map({key: .[0].jour, value: .}) | from_entries) as $parjour
| [
    "# Weeknote #\($s.numero) — \($s.iso), du \($s.debut) au \($semaine[6])",
    "",
    "Matière brute privée : ne pas publier. Les emails et l'agenda n'apparaissent qu'ici.",
    (if ($s.echecs | length) > 0 then "", "⚠️ Sources en échec : \($s.echecs | join(", "))" else empty end),
    "",
    "## Frise",
    (
      $semaine[] as $j
      | "",
        "### \($j | libelle)",
        (($parjour[$j] // []) as $t
          | if ($t | length) == 0 then "_Rien._"
            else ($t | group_by(.projet)[] | "- **\(.[0].projet)**", (.[] | "  - \(ligne)"))
            end)
    ),
    "",
    "## Pistes par projet",
    "",
    ($s.traces | map(select(.source | IN("senscritique", "firefox", "youtube", "lastfm", "imap", "caldav") | not))
      | group_by(.projet)[]
      | "- **\(.[0].projet)** : \(length) trace(s), \(map(.jour) | unique | map(libelle) | join(", "))"),
    "",
    "## Questions de remémoration",
    "",
    ($semaine[] as $j | select(($parjour[$j] // []) | length == 0) | "- \($j | libelle) : aucune trace. Qu'as-tu fait ce jour-là ?"),
    ($semaine[5:][] as $j | select(($parjour[$j] // []) | map(select(.type == "commit")) | length > 0) | "- \($j | libelle) : du travail le week-end. Par choix ou par nécessité ?"),
    ($s.traces[] | select(.type == "ecoute" and .n >= 20) | "- \(.jour | libelle) : « \(.titre) » écouté \(.n) fois. En boucle pendant quoi ?"),
    ($s.traces[] | select(.coeur) | "- Coup de cœur : « \(.titre) ». Qu'est-ce qui t'a touché ?"),
    ($s.traces | group_by(.projet)[] | select(length >= 15) | "- \(.[0].projet) : \(length) traces. Qu'est-ce qui a avancé, au fond ?"),
    "- Qu'est-ce qui n'a laissé aucune trace numérique : rencontres, discussions, lieux ?",
    "- Une émotion marquante de la semaine ?"
  ]
| .[]
