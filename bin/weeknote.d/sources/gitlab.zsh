# GitLab et Framagit : événements de l'utilisateur, puis titres des commits des projets publics.
# Sans jeton : seules les activités publiques remontent.

: ${GITLAB_USER:=thom4parisot}
: ${GITLAB_INSTANCES:=gitlab.com framagit.org}

source_gitlab() { # lundi fin
  local debut=$1 fin=$2 h tout=$TMP/gitlab.json
  print '[]' > $tout
  for h in ${=GITLAB_INSTANCES}; do
    gitlab_instance $h $debut $fin > $TMP/gitlab-$h.json \
      && jq -s '.[0] + .[1]' $tout $TMP/gitlab-$h.json > $tout.n && mv $tout.n $tout \
      || warn "gitlab : $h indisponible."
  done
  cat $tout
}

gitlab_instance() { # hôte lundi fin
  local h=$1 debut=$2 fin=$3 api="https://$1/api/v4" u id nom p r evts=$TMP/gitlab-$1-events.json
  u=$(http "$api/users?username=$GITLAB_USER") || return
  id=$(print -r -- "$u" | jq -r '.[0].id // empty')
  nom=$(print -r -- "$u" | jq -r '.[0].name // empty')
  [[ -n $id ]] || { warn "gitlab : $GITLAB_USER inconnu sur $h."; return 1 }

  # 1. Événements (after et before sont exclusifs).
  print '[]' > $evts
  for p in {1..10}; do
    r=$(http "$api/users/$id/events?after=$(jour_plus $debut -1)&before=$fin&per_page=100&page=$p") || return
    print -r -- "$r" | jq -s '.[0] + .[1]' $evts - > $evts.n && mv $evts.n $evts
    (( $(print -r -- "$r" | jq length) < 100 )) && break
  done

  # 2. Projets concernés : chemin et URL.
  local projets=$TMP/gitlab-$h-projets.json pid
  print '{}' > $projets
  for pid in $(jq -r '[.[].project_id | select(. != null)] | unique[]' $evts); do
    http "$api/projects/$pid" | jq --arg id $pid '{($id): {chemin: .path_with_namespace, url: .web_url}}' \
      | jq -s '.[0] + .[1]' $projets - > $projets.n && mv $projets.n $projets \
      || warn "gitlab : projet $pid de $h inaccessible."
  done

  # 3. Commits de l'utilisateur dans les projets où il a poussé.
  local commits=$TMP/gitlab-$h-commits.json
  print '[]' > $commits
  for pid in $(jq -r '[.[] | select(.action_name == "pushed to" or .action_name == "pushed new") | .project_id] | unique[]' $evts); do
    http "$api/projects/$pid/repository/commits?since=${debut}T00:00:00Z&until=${fin}T00:00:00Z&all=true&per_page=100" \
      | jq --arg id $pid --arg nom "$nom" 'map(select(.author_name == $nom) + {project_id: ($id | tonumber)})' \
      | jq -s '.[0] + .[1]' $commits - > $commits.n && mv $commits.n $commits \
      || warn "gitlab : commits du projet $pid de $h indisponibles."
  done

  jq -n --arg h $h "$JQ_DATES"'
    def p($id): $projets[0][$id | tostring] // {chemin: ("projet " + ($id | tostring)), url: null};
    def trace($date; $type; $titre; $url; $id): {jour: ($date | jour), date: $date, source: ("gitlab:" + $h), type: $type, titre: $titre, url: $url, cle: p($id).chemin};
    ($commits[0] | unique_by(.id) | map(select(.title | test("^Merge ") | not)
      | trace(.created_at; "commit"; .title; .web_url; .project_id))) +
    # Poussées sans commit retrouvé (projet privé, auteur différent…) : titre du dernier commit.
    ([$commits[0][].project_id] as $vus | $evts[0] | map(select((.action_name | startswith("pushed")) and (.project_id as $i | $vus | index($i) | not)))
      | map(trace(.created_at; "commit"; (.push_data.commit_title // .push_data.ref); p(.project_id).url; .project_id))) +
    ($evts[0] | map(select(.target_type == "Issue" or .target_type == "MergeRequest")
      | select(.action_name == "opened" or .action_name == "closed" or .action_name == "accepted")
      | trace(.created_at;
          (if .target_type == "Issue" then "ticket-" else "mr-" end) + ({"opened": "ouvert", "closed": "ferme", "accepted": "fusionnee"}[.action_name]);
          .target_title;
          (p(.project_id).url as $u | if $u then $u + (if .target_type == "Issue" then "/-/issues/" else "/-/merge_requests/" end) + (.target_iid | tostring) else null end);
          .project_id)))
  ' --slurpfile commits $commits --slurpfile evts $evts --slurpfile projets $projets
}
