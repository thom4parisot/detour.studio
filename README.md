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
- `<n°>.md` : la matière de la semaine, privée, **dans l'ordre des sections de la note** : un bref résumé, puis chaque projet jour par jour (agenda, fils de mails, dépôts avec tous les titres), les Hyper/liens prêts à coller (écoutes cumulées sur la semaine, au moins trois) et des questions de remémoration.

Puis, si la note n'existe pas encore (y compris sous forme groupée, ex. `359-360.md`), il la crée avec `hugo new content weeknotes/<n°>.md`. L'archétype `archetypes/weeknotes.md` lit `_collecte/<n°>.json` : keywords et une section `: x` par projet actif (toutes sources confondues, seuls les noms sont repris), candidats Hyper/liens publics (SensCritique, Firefox). Aucun contenu de mail, d'agenda, d'écoute ou de like n'y figure. Une note existante n'est jamais modifiée.

```bash
bin/weeknote 2026-11-27             # semaine contenant cette date (par défaut : aujourd'hui)
bin/weeknote --seulement github     # une seule source
bin/weeknote --seulement imap       # tous les comptes d'un connecteur
bin/weeknote --sans imap:solstice   # tout sauf un compte
bin/weeknote --sans firefox         # toutes les sources sauf une
bin/weeknote sources                # sources disponibles
```

À lancer depuis un vrai terminal (Terminal.app, iTerm) : macOS bloque la lecture du profil Firefox ailleurs.

Dépendances : `zsh`, `curl`, `jq`, `perl`, `sqlite3`, `openssl` et `hugo` (lecture des comptes), plus `sops` et `age` pour les secrets.

Sources :

- **GitHub** : PR, tickets, relectures et titres des commits poussés. Sans jeton, l'API limite à 60 requêtes/heure : `gh auth login` (ou un `GITHUB_TOKEN` dans les secrets) lève la limite.
- **GitLab** (un compte par instance : gitlab.com, framagit.org) : événements et commits publics.
- **SensCritique** : journal public.
- **last.fm** : écoutes regroupées par jour et par album, titres aimés. Traces privées : seulement dans la frise. Au premier lancement, le script demande une autorisation dans le navigateur.
- **YouTube** : vidéos aimées dans la semaine. Traces privées : seulement dans la frise. Au premier lancement, le script affiche un code à saisir sur google.com/device.
- **CalDAV** (par compte) : événements et tâches d'un agenda (une tâche terminée compte à sa date de fin). Les événements récurrents sont placés sur leur jour de la semaine. Traces privées : seulement dans la frise.
- **IMAP** (par compte) : date, expéditeur et objet des emails de la semaine, dans les dossiers déclarés par les fiches projet et ceux du réglage `dossiers` du compte (voir « Projets »). Lecture seule (`EXAMINE`, `BODY.PEEK`) : rien n'est marqué comme lu, aucun corps n'est lu. Traces privées : seulement dans la frise.
- **Firefox** : favoris du dossier `vivre la vie/<année ISO>/d<semaine ISO>`, avec leurs étiquettes.

### Comptes

Les connecteurs IMAP, CalDAV et GitLab ne connaissent aucun compte en dur. Les comptes sont déclarés dans `config.toml`, sous `[params.weeknote.<connecteur>.<compte>]`, et chacun devient une source : `imap:galae`, `imap:solstice`, `caldav:galae`, `gitlab:gitlab.com`, `gitlab:framagit.org`. Un compte en échec n'empêche pas les autres de tourner. Le script lit ces réglages avec `hugo config`.

```toml
[params.weeknote.imap.solstice]
hote = "imap.example.coop"
utilisateur = "SOLSTICE_USER"        # nom de la variable dans weeknote.secrets.env
mot_de_passe = "SOLSTICE_PASSWORD"   # idem
dossiers = '^détour\.studio(/|$)'    # facultatif : dossiers lus en plus de ceux des fiches
ignorer = ["Trash", "Junk"]          # facultatif : dossiers jamais lus

[params.weeknote.caldav.galae]
url = "https://mail.galae.net/SOGo/dav/"
agenda = "détour.studio"             # nom affiché de l'agenda
utilisateur = "GALAE_USER"
mot_de_passe = "GALAE_PASSWORD"

[params.weeknote.gitlab."framagit.org"]
hote = "framagit.org"
pseudo = "thom4parisot"              # public, pas un secret
```

Aucun secret n'est écrit dans `config.toml` : `utilisateur` et `mot_de_passe` donnent seulement le nom des variables à chercher dans `weeknote.secrets.env`. Plusieurs comptes peuvent partager les mêmes variables (Galae pour IMAP et CalDAV). Ajouter un compte, c'est ajouter une section ici et ses secrets avec `sops edit`.

### Projets

Les traces sont rangées par projet d'après les fiches de `content/works/` qui ont un bloc `weeknotes:` dans leur front matter :

```yaml
keywords:
- Solstice SI            # le premier keyword est repris dans la note
resources:
  - src: https://gitlab.com/solstice.coop/www/   # dépôts GitHub, GitLab, Framagit repris d'ici
weeknotes:
  section: Solstice      # titre dans « Ce qui s'est passé »
  keyword: Solstice SI   # facultatif : sinon, le premier keyword
  depots: [framagit.org/groupe/projet]   # facultatif : dépôts en plus des resources
  imap: [galae/solstice, solstice]       # dossiers mail « <compte>/<dossier> », sous-dossiers compris ; « solstice » seul = tout le compte
  imap_ignorer: [galae/solstice/devis]   # dossiers à ne jamais lire
  mots: [Solstice, DLA]  # cherchés dans les titres d'agenda et les objets de mail
```

Un mail rangé dans un dossier déclaré va au projet de ce dossier ; sinon, un mot de la fiche dans son objet le rattache (« [associes] AG de Solstice » → Solstice). Le reste va dans « détour.studio » ; SensCritique, Firefox, YouTube et last.fm vont dans « Hyper/liens ». Pour un dossier mail, le chemin déclaré le plus précis l'emporte. Les dossiers lus sont ceux que déclarent les fiches, plus ceux qui correspondent au réglage `dossiers` de leur compte (pour galae : `^détour\.studio(/|$)`), sauf ceux du réglage `ignorer`.

### Secrets

Les jetons sont dans `weeknote.secrets.env`, à la racine du dépôt. C'est un fichier dotenv chiffré par [sops](https://getsops.io/) : les noms restent lisibles, les valeurs sont chiffrées, et le fichier se versionne. La clé privée [age](https://age-encryption.org/) qui le déchiffre est dans le Trousseau macOS (service `weeknote`), jamais dans le dépôt.

Ce fichier contient uniquement ce que l'on saisit soi-même : le script ne demande rien et n'y écrit jamais. S'il manque un secret, il le nomme et ignore la source concernée.

Les jetons que le script obtient lui-même après une autorisation (session last.fm, refresh token YouTube) restent sur la machine, dans le Trousseau (service `weeknote`, un compte par jeton). Ils ne sont pas versionnés. S'ils expirent ou sont révoqués, le script relance l'autorisation et les remplace. Pour en retirer un à la main :

```bash
security delete-generic-password -s weeknote -a YOUTUBE_REFRESH_TOKEN
```

#### Mise en place (une fois par machine)

```bash
brew install sops age

# Clé privée dans le Trousseau (elle ne passe ni par le disque ni par la liste des processus)
printf 'add-generic-password -s weeknote -a age -l weeknote -w "%s"\n' "$(age-keygen 2>/dev/null | grep AGE-SECRET-KEY)" | security -i

# Clé publique, à reporter dans .sops.yaml
security find-generic-password -s weeknote -a age -w | age-keygen -y
```

`.sops.yaml`, à la racine du dépôt :

```yaml
creation_rules:
  - path_regex: weeknote\.secrets\.env$
    age: age1…   # la clé publique affichée ci-dessus
```

Sur une autre machine, il suffit de recopier la même clé privée dans le Trousseau. Elle s'affiche avec `security find-generic-password -s weeknote -a age -w`.

#### Modifier les secrets

```bash
export SOPS_AGE_KEY_CMD="security find-generic-password -s weeknote -a age -w"   # à mettre dans ~/.zshrc
sops edit weeknote.secrets.env
```

Le fichier s'ouvre en clair dans `$EDITOR` et il est rechiffré à la fermeture. Avec VS Code : `EDITOR="code --wait"`. Pendant l'édition, `sops` garde une copie en clair dans un fichier temporaire, qu'il supprime ensuite. On n'édite pas `weeknote.secrets.env` directement : sa signature ne correspondrait plus.

Pour retirer un secret, supprimer sa ligne. Il sera signalé comme manquant au prochain lancement.

| Nom | Source | Où l'obtenir |
|---|---|---|
| `LASTFM_KEY`, `LASTFM_SECRET` | last.fm | [Créer une application d'API](https://www.last.fm/api/account/create) |
| `LASTFM_SESSION` | last.fm | Trousseau, obtenue par le script après l'autorisation dans le navigateur |
| `YOUTUBE_CLIENT_ID`, `YOUTUBE_CLIENT_SECRET` | YouTube | Voir ci-dessous |
| `YOUTUBE_REFRESH_TOKEN` | YouTube | Trousseau, obtenu par le script après l'autorisation sur google.com/device |
| `GALAE_USER`, `GALAE_PASSWORD` | `imap:galae`, `caldav:galae` | Identifiants de la messagerie Galae |
| `SOLSTICE_USER`, `SOLSTICE_PASSWORD` | `imap:solstice` | Identifiants de la boîte si@solstice.coop |
| `GITHUB_TOKEN` | GitHub (facultatif) | Inutile si `gh auth login` est fait |

#### Client OAuth YouTube

Dans la [console Google Cloud](https://console.cloud.google.com/) :

1. Créer un projet et y activer l'API **YouTube Data API v3**.
2. Configurer l'écran de consentement OAuth (type « Externe ») et s'ajouter comme utilisateur de test.
3. Créer un identifiant **ID client OAuth** de type **TV et périphériques à saisie limitée**. Son ID et son secret vont dans `YOUTUBE_CLIENT_ID` et `YOUTUBE_CLIENT_SECRET`.

Tant que l'application reste « En test », Google invalide le refresh token au bout de 7 jours : le script redemande alors l'autorisation. Pour éviter ça, passer l'application « En production » (Audience → Publier l'application) : pour un usage personnel, Google affiche seulement un avertissement « application non validée » lors de l'autorisation. Sans logo, pas besoin de validation. Les liens de la page Branding doivent utiliser le domaine en ASCII (`https://xn--dtour-bsa.studio/…`, aussi dans les domaines autorisés) : avec `détour.studio`, la publication échoue sur une erreur générique.

#### En cas de fuite de la clé privée

L'historique git garde toutes les versions chiffrées du fichier : une clé compromise les rend lisibles. Il faut alors **changer chaque jeton** auprès du service concerné, puis créer une nouvelle clé et rechiffrer le fichier (`sops updatekeys`, puis `sops rotate -i weeknote.secrets.env`).

### Tests

```bash
zsh tests/weeknote/run.zsh
```

Hors ligne : les réponses HTTP simulées sont dans `tests/weeknote/fixtures/http/`, nommées d'après l'URL.

## Déployer une mise à jour

```bash
sh deploy.sh
```
