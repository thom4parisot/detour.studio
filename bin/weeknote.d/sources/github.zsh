# GitHub : PR ouvertes (recherche), événements publics, et titres des commits poussés.
# Sans jeton : 60 requêtes/heure, vite atteintes une semaine chargée.
# Avec un jeton (GITHUB_TOKEN dans les secrets, ou `gh auth login`) : 5 000.

: ${GITHUB_USER:=thom4parisot}

# Jeton facultatif : GITHUB_TOKEN dans les secrets, sinon celui de la CLI gh si elle est connectée.
github_jeton() {
  [[ -n ${GITHUB_JETON+x} ]] && return
  secrets_charger
  typeset -g GITHUB_JETON=${SECRETS[GITHUB_TOKEN]:-}
  [[ -z $GITHUB_JETON && -z ${WEEKNOTE_FIXTURES:-} ]] && (( $+commands[gh] )) \
    && GITHUB_JETON=$(gh auth token 2>/dev/null)
  [[ -n $GITHUB_JETON ]] || info "  github : sans jeton (60 requêtes/heure)."
}

github_api() { # chemin
  if [[ -n ${GITHUB_JETON:-} ]]; then
    print -r -- "header = \"Authorization: Bearer $GITHUB_JETON\"" \
      | http "https://api.github.com$1" -K - -H 'Accept: application/vnd.github+json'
  else
    http "https://api.github.com$1" -H 'Accept: application/vnd.github+json'
  fi
}

source_github() { # lundi fin
  local debut=$1 fin=$2 veille=$(jour_plus $2 -1) p r
  github_jeton
  local evts=$TMP/github-events.json prs=$TMP/github-prs.json commits=$TMP/github-commits.json
  print '[]' > $evts; print '[]' > $commits

  # 1. PR créées dans la semaine.
  github_api "/search/issues?q=author:$GITHUB_USER+type:pr+created:$debut..$veille&per_page=100" \
    | jq '.items' > $prs || return

  # 2. Événements publics (300 au plus, du plus récent au plus ancien).
  for p in 1 2 3; do
    r=$(github_api "/users/$GITHUB_USER/events/public?per_page=100&page=$p") || break
    print -r -- "$r" | jq -s '.[0] + .[1]' $evts - > $evts.n && mv $evts.n $evts
    [[ $(print -r -- "$r" | jq -r "$JQ_DATES"' [.[].created_at | jour] | min // ""') < $debut ]] && break
  done

  # 3. Titres des commits : une comparaison par branche, du début de la première poussée
  #    de la semaine à la fin de la dernière. Les SHA restent accessibles même si la
  #    branche a été supprimée depuis.
  local repo ref avant apres
  local -A defaut
  for repo ref avant apres in $(jq -r "$JQ_DATES"'
      [.[] | select(.type == "PushEvent") | select((.created_at | jour) as $j | $j >= $d and $j < $f)
        | {repo: .repo.name, ref: (.payload.ref | sub("^refs/heads/"; "")), before: .payload.before, head: .payload.head, t: .created_at}]
      | group_by([.repo, .ref])[] | sort_by(.t) | .[0].repo, .[0].ref, .[0].before, .[-1].head' \
      --arg d $debut --arg f $fin $evts); do
    if [[ $avant == 0## ]]; then # nouvelle branche : comparaison avec la branche par défaut
      if [[ -z ${defaut[$repo]:-} ]]; then
        defaut[$repo]=$(github_api "/repos/$repo" | jq -r '.default_branch // empty')
      fi
      avant=${defaut[$repo]:-$apres}
    fi
    github_api "/repos/$repo/compare/$avant...$apres" | jq '.commits' \
      | jq --arg repo $repo --arg ref $ref 'map(. + {repo: $repo, ref: $ref})' \
      | jq -s '.[0] + .[1]' $commits - > $commits.n && mv $commits.n $commits \
      || warn "github : commits poussés sur $repo ($ref) indisponibles."
  done

  # 4. Traces.
  jq -n "$JQ_DATES"'
    def trace($date; $type; $titre; $url; $cle): {jour: ($date | jour), date: $date, source: "github", type: $type, titre: $titre, url: $url, cle: $cle};
    ($prs[0] | map(trace(.created_at; "pr"; .title; .html_url; (.repository_url | sub(".*/repos/"; ""))))) +
    ($commits[0] | unique_by([.repo, (.commit.message | split("\n")[0])]) | map(select(.commit.message | test("^Merge ") | not)
      | trace(.commit.committer.date; "commit"; (.commit.message | split("\n")[0]); .html_url; .repo))) +
    ($evts[0] | map(
      if .type == "PullRequestEvent" and .payload.action == "closed" and .payload.pull_request.merged then
        trace(.created_at; "pr-fusionnee"; .payload.pull_request.title; .payload.pull_request.html_url; .repo.name)
      elif .type == "PullRequestReviewEvent" then
        trace(.created_at; "relecture"; .payload.pull_request.title; .payload.pull_request.html_url; .repo.name)
      elif .type == "IssuesEvent" and (.payload.action == "opened" or .payload.action == "closed") then
        trace(.created_at; "ticket-" + (if .payload.action == "opened" then "ouvert" else "ferme" end); .payload.issue.title; .payload.issue.html_url; .repo.name)
      elif .type == "ReleaseEvent" then
        trace(.created_at; "version"; (.payload.release.name // .payload.release.tag_name); .payload.release.html_url; .repo.name)
      elif .type == "CreateEvent" and .payload.ref_type == "repository" then
        trace(.created_at; "depot"; .repo.name; "https://github.com/" + .repo.name; .repo.name)
      else empty end) | unique_by(.type, .url))
  ' --slurpfile prs $prs --slurpfile commits $commits --slurpfile evts $evts
}
