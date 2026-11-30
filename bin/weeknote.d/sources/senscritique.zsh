# SensCritique : journal public (films, livres, séries, BD vus ou lus).
# Les données sont dans le JSON __NEXT_DATA__ de la page : pas besoin de JavaScript.
# Seules les 20 dernières entrées sont lues, ce qui suffit pour une semaine récente.

: ${SENSCRITIQUE_USER:=thom4}

source_senscritique() { # lundi fin
  http "https://www.senscritique.com/$SENSCRITIQUE_USER/journal" -A 'Mozilla/5.0' \
    | perl -0ne 'print $1 if /<script id="__NEXT_DATA__"[^>]*>(.*?)<\/script>/s' \
    | jq "$JQ_DATES"'
      .props.pageProps.__APOLLO_STATE__ as $s
      | [$s | to_entries[] | select(.key | startswith("ProductUserInfos:")) | .value
         | select(.dateDone) | . as $i | $s["Product:\(.productId)"] as $p
         | {
             jour: (.dateDone | jour), date: .dateDone, source: "senscritique",
             type: ($p.url | split("/")[1]),
             titre: $p.title, url: ("https://www.senscritique.com" + $p.url),
             annee: $p.yearOfProduction, coeur: .isRecommended, note: .rating, cle: "senscritique"
           }]'
}
