# detour.studio

Un outil de travail partagé, convivial et pragmatique.


## Démarrer

```bash
hugo serve
```

Le site est ensuite accessible sur [`localhost:1313`](http://localhost:1313/).


## Créer une nouvelle note

```bash
hugo new weeknotes/$(( (($(date -j +%s) - $(date -j -f "%Y-%m-%d %H:%M:%S" "2020-01-01 08:00:00" +%s)) / 86400 / 7) +1 )).md
```

**Remarque** : le numéro de la semaine est calculée à partir de la date du jour. Si le lundi, on écrit une note pour la semaine précédente, penser à décrémenter le nombre, ou utiliser la commande suivante :

```bash
hugo new weeknotes/$(( (($(date -j -f "%Y-%m-%d %H:%M:%S" "2024-02-14 18:00:00" +%s) - $(date -j -f "%Y-%m-%d %H:%M:%S" "2020-01-01 08:00:00" +%s)) / 86400 / 7) +1 )).md
# Content "/(…)/detour.studio/content/weeknotes/111.md" created
```

## Préparer une note : `weeknote`

`bin/weeknote` collecte les traces d'une semaine et écrit dans `_collecte/` (ignoré par git) :

- `<n°>.json` : les traces publiques ;
- `<n°>.md` : une frise privée jour par jour, des pistes par projet et des questions de remémoration.

```bash
bin/weeknote 2026-11-27             # semaine contenant cette date (par défaut : aujourd'hui)
bin/weeknote --seulement github     # une seule source
bin/weeknote --sans firefox         # toutes les sources sauf une
bin/weeknote sources                # sources disponibles
```

À lancer depuis un vrai terminal (Terminal.app, iTerm) : macOS bloque la lecture du profil Firefox ailleurs.

Dépendances : `zsh`, `curl`, `jq`, `perl` et `sqlite3`, plus `sops` (et `age` à l'initialisation) pour les secrets.

Sources :

- **GitHub** : PR, tickets, relectures et titres des commits poussés. Sans jeton, l'API limite à 60 requêtes/heure : `gh auth login` (ou un `GITHUB_TOKEN` dans les secrets) lève la limite.
- **GitLab et Framagit** : événements et commits publics.
- **SensCritique** : journal public.
- **last.fm** : écoutes regroupées par jour et par album, titres aimés. Traces privées : seulement dans la frise. Au premier lancement, la clé et le secret d'API sont demandés, puis une autorisation dans le navigateur.
- **Firefox** : favoris du dossier `vivre la vie/<année ISO>/d<semaine ISO>`, avec leurs étiquettes.

Les correspondances entre dépôts, dossiers et projets de la note sont dans `bin/weeknote.d/projets`.

### Secrets

Les jetons sont dans `~/.config/weeknote/secrets.env`, un fichier dotenv chiffré par `sops`. La clé `age` est dans le Trousseau macOS (service `weeknote`). Un secret absent est demandé (saisie masquée) puis enregistré.

```bash
brew install sops age
bin/weeknote init         # une seule fois : clé dans le Trousseau, fichier chiffré
bin/weeknote secrets      # noms des secrets enregistrés (jamais les valeurs)
bin/weeknote oublier LASTFM_KEY   # retire un secret, il sera redemandé
```

### Tests

```bash
zsh tests/weeknote/run.zsh
```

Hors ligne : les réponses HTTP simulées sont dans `tests/weeknote/fixtures/http/`, nommées d'après l'URL.

## Déployer une mise à jour

```bash
sh deploy.sh
```
