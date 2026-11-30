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

# Regroupements : fils de mails, et activité nombreuse d'un même dépôt.
def normalise: ascii_downcase | gsub("[^a-z0-9]"; "");
def fil: gsub("^\\s*((re|fwd?|tr|aw|rép|réf)\\s*(\\[\\d+\\])?\\s*:\\s*)+"; ""; "i");
def generique: IN("gmail.com", "yahoo.fr", "yahoo.com", "hotmail.com", "hotmail.fr", "outlook.com", "outlook.fr",
  "live.fr", "orange.fr", "free.fr", "laposte.net", "icloud.com", "me.com", "protonmail.com", "proton.me", "wanadoo.fr", "sfr.fr");
def nom: gsub("\""; "") | sub("\\s*\\(via [^)]*\\).*$"; "") | sub("\\s*<[^>]*>$"; "");
def expediteur: (.de | nom) + (if (.domaine // "") != "" and (.de | test("@|\\(via ") | not) and (.domaine | generique | not)
  then " (\(.domaine))" else "" end);
def pluriel: {"commit": "commits", "ticket-ferme": "tickets fermés", "ticket-ouvert": "tickets ouverts",
  "pr": "PR ouvertes", "pr-fusionnee": "PR fusionnées", "relecture": "relectures", "version": "versions",
  "mr-ouvert": "MR ouvertes", "mr-fusionnee": "MR fusionnées", "mr-ferme": "MR fermées"}[.] // .;
def depot: .source == "github" or (.source | startswith("gitlab:"));
def elements:
  (map(select(.source == "imap")) | group_by(.objet | fil | normalise) | map(
    (.[0].objet | fil) as $f
    | if length == 1 then {t: .[0].date, l: "✉️ \($f) — \(.[0] | expediteur)"}
      else {t: .[0].date, l: "✉️ \($f) — \(length) messages (\(map(expediteur) | unique | .[:3] | join(", "))\(if (map(expediteur) | unique | length) > 3 then "…" else "" end))"}
      end)),
  (map(select(depot)) | group_by([.source, .cle, .type]) | map(
    if length > 3 then {t: .[0].date, l: "\(.[0] | icone) \(.[0].cle) : \(length) \(.[0].type | pluriel) — \(map(.titre) | unique | .[:3] | map("« \(.) »") | join(", "))…"}
    else .[] | {t: .date, l: ligne} end)),
  (map(select(.source != "imap" and (depot | not))) | unique_by([.source, .type, (.titre | normalise)]) | map({t: (.date // ""), l: ligne}));
def lignes: [elements[]] | sort_by(.t) | .[].l;
def categorie: if .source == "imap" then "mails" elif .source == "caldav" then "agenda" elif depot then "dépôts" else "autres" end;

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
            else ($t | group_by(.projet)[] | "- **\(.[0].projet)**", (lignes | "  - \(.)"))
            end)
    ),
    "",
    "## Pistes par projet",
    "",
    ($s.traces | map(select(.projet != "Hyper/liens"))
      | group_by(.projet)[]
      | "- **\(.[0].projet)** : \(group_by(categorie) | map("\(length) \(.[0] | categorie)") | join(", ")) — \(map(.jour) | unique | map(libelle) | join(", "))"),
    "",
    "## Questions de remémoration",
    "",
    ($semaine[] as $j | select(($parjour[$j] // []) | length == 0) | "- \($j | libelle) : aucune trace. Qu'as-tu fait ce jour-là ?"),
    ($semaine[5:][] as $j | select(($parjour[$j] // []) | map(select(.type == "commit")) | length > 0) | "- \($j | libelle) : du travail le week-end. Par choix ou par nécessité ?"),
    ($s.traces[] | select(.type == "ecoute" and .n >= 20) | "- \(.jour | libelle) : « \(.titre) » écouté \(.n) fois. En boucle pendant quoi ?"),
    ($s.traces | map(select(.coeur)) | unique_by(.titre | normalise)[] | "- Coup de cœur : « \(.titre) ». Qu'est-ce qui t'a touché ?"),
    ($s.traces | map(select(.projet != "Hyper/liens")) | group_by(.projet)[] | select(length >= 15) | "- \(.[0].projet) : \(length) traces. Qu'est-ce qui a avancé, au fond ?"),
    "- Qu'est-ce qui n'a laissé aucune trace numérique : rencontres, discussions, lieux ?",
    "- Une émotion marquante de la semaine ?"
  ]
| .[]
