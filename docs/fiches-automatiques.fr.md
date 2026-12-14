# Fiches de l'Armurerie : mise à jour automatique tous les trois jours

Tous les trois jours, GitHub relève les joueurs de Forever par l'API officielle de Blizzard, emballe leurs fiches avec le code de la dernière version publiée de Grudge Ledger, et envoie le tout sur CurseForge. Les joueurs n'ont qu'à appuyer sur « Mettre à jour » dans l'application CurseForge. Aucun PC n'a besoin d'être allumé.

Le travail est fait par `.github/workflows/sheets.yml`. Les bases de joueurs restent dans le cache privé de GitHub Actions et n'entrent jamais dans le dépôt.

## À faire une seule fois

### 1. Une deuxième clé Blizzard, réservée au serveur

1. Ouvrir <https://develop.battle.net/access/clients> et se connecter.
2. « Create Client ». Nom : `GrudgeLedger serveur`. Pour « Redirect URLs », mettre `https://localhost`. Cocher le refus des données personnelles si la case est proposée.
3. Garder la page ouverte : elle montre le **Client ID** et le **Client Secret**.

Cette clé est séparée de celle de ton PC. Si un jour elle fuit, on la supprime sur cette page sans toucher à l'autre.

### 2. Un jeton CurseForge

1. Sur CurseForge, compte auteur, rubrique **API Tokens**.
2. Créer un jeton nommé `GrudgeLedger GitHub`. Le copier.

### 3. Deux informations du projet CurseForge

- **Project ID** : sur la page du projet Grudge Ledger, encadré « About Project ».
- **Version du jeu** : le nom exact que tu choisis pour le client Forever quand tu envoies un fichier à la main (par exemple `1.16.1`).

### 4. Tout ranger dans GitHub

Dépôt `Aizakira/GrudgeLedger` → **Settings** → **Secrets and variables** → **Actions**.

Onglet **Secrets**, « New repository secret », trois fois :

| Nom | Valeur |
|---|---|
| `BLIZZARD_CLIENT_ID` | le Client ID de l'étape 1 |
| `BLIZZARD_CLIENT_SECRET` | le Client Secret de l'étape 1 |
| `CURSEFORGE_TOKEN` | le jeton de l'étape 2 |

Onglet **Variables**, « New repository variable », deux fois :

| Nom | Valeur |
|---|---|
| `CURSEFORGE_PROJECT` | le Project ID |
| `CURSEFORGE_GAME_VERSION` | le nom de la version du jeu |

Une fois enregistrés, les secrets ne sont plus lisibles par personne, ni par toi, ni par Claude. GitHub les donne seulement à la tâche, au moment où elle tourne.

### 5. Fusionner la PR de la tâche automatique

GitHub ne lance une tâche planifiée que depuis `main`. La PR « Fiches automatiques » doit être fusionnée.

### 6. Premier essai

**Actions** → « Public sheets every three days » → **Run workflow**, avec « Send the result to CurseForge » décoché. Le relevé dure une vingtaine d'heures, une région après l'autre. S'il finit en vert, relancer avec la case cochée, ou attendre le passage suivant, qui publiera tout seul.

## Comment ça marche ensuite

- **Code publié** : la tâche prend le code de l'étiquette de version la plus récente (`v0.69.0`, `v0.70.0`...). Publier une nouvelle version de l'addon, c'est poser son étiquette ; le passage suivant l'emploie.
- **Note de version** : la note que CurseForge affiche reprend `docs/release-notes/<version>.en.txt` (en anglais), puis la ligne sur les fiches. Le robot la lit à l'étiquette, ou à défaut dans le dernier commit d'une branche qui l'a (note écrite après l'étiquette). Sans ce fichier, seule la ligne sur les fiches part, comme pour la 0.69.0 du 14/12/2026 : chaque nouvelle version doit donc avoir sa note.
- **Garde-fou** : si le nombre de fiches baisse de plus d'un dixième, ou d'un quart dans une région, rien n'est publié et GitHub t'envoie un courriel d'échec. C'est le signe d'une clé refusée ou d'un cache perdu.
- **Demandes de retrait** : les numéros des joueurs qui demandent à ne pas figurer vont dans un secret `RETIRES`, un par ligne.
- **Inactivité** : GitHub met en pause les tâches planifiées d'un dépôt sans activité pendant 60 jours ; la tâche se réactive elle-même à chaque passage.
- **En jeu** : au-delà de 10 jours, le joueur est invité une fois par jour à mettre l'addon à jour ; au-delà de 30 jours, les fiches ne sont plus montrées (règle de Blizzard) et le jeu dit pourquoi.

## Sur le PC du propriétaire

`outils-locaux/rafraichir_fiches.py --carnet` reste possible, mais le PC et GitHub ont chacun leur base : ce que le carnet apporte n'enrichit que celle du PC. La boule de neige du serveur retrouve ces joueurs d'elle-même avec le temps. Le premier passage de GitHub part de la base du PC (une copie privée, effacée après usage), pour ne pas repartir de zéro.
