---
name: "deps-vuln-fixer"
description: "Vérifier les vulnérabilités connues des dépendances d'un projet (npm, pnpm, yarn, bun, pip, Poetry, uv, Composer, Cargo, Go, Bundler, imports Deno) puis les corriger sans casser le build : mises à jour sûres d'abord, majeures et overrides après accord, vérification avant/après. Accepte en paramètre un paquet, un identifiant CVE/GHSA ou un dossier."
argument-hint: "[paquet | CVE-… | GHSA-… | chemin] [--prod]"
---

# Audit et correction des vulnérabilités des dépendances

Répondre en français. Le skill est autonome : il trouve les gestionnaires de paquets, lance les audits, trie les vulnérabilités, propose puis applique les corrections après accord, et vérifie que le projet fonctionne toujours. Ne poser une question que si une information indispensable est introuvable ou si une décision revient à l'utilisateur (mise à jour majeure, suppression d'un paquet).

## Paramètres
Arguments reçus : `$ARGUMENTS`

- **Sans argument** : audit complet du projet courant.
- **Un nom de paquet** (`axios`, `lodash@4.17.20`) : ne traiter que ce paquet et ce qui en dépend.
- **Un identifiant** `CVE-AAAA-NNNN` ou `GHSA-xxxx-xxxx-xxxx` : vérifier si le projet est concerné (version installée, chemin de dépendance), puis corriger.
- **Un chemin** : auditer ce dossier (sous-projet d'un monorepo, `supabase/functions`, autre projet).
- **`--prod`** : ignorer les dépendances de développement.

Ne pas redemander ce qui est déjà passé en paramètre.

## 0. Trouver le projet et ses gestionnaires de paquets
1. Le projet est le répertoire courant, ou le chemin passé en paramètre. S'il ne contient aucun manifeste, chercher dans les dossiers voisins et le dire.
2. Repérer tous les manifestes et fichiers de verrouillage, y compris dans les sous-dossiers (monorepo, workspaces, fonctions serverless), en excluant `node_modules`, `vendor`, `.venv`, `dist`, `build`, `out`, `.git` :

| Fichiers | Écosystème | Outil d'audit |
|---|---|---|
| `package-lock.json` / `npm-shrinkwrap.json` | npm | `npm audit --json` |
| `pnpm-lock.yaml` | pnpm | `pnpm audit --json` |
| `yarn.lock` + `.yarnrc.yml` (Yarn 2+) | Yarn Berry | `yarn npm audit --all --recursive --json` |
| `yarn.lock` sans `.yarnrc.yml` | Yarn 1 | `yarn audit --json` |
| `bun.lock` / `bun.lockb` | Bun | `bun audit --json` |
| `requirements*.txt`, `pyproject.toml`, `poetry.lock`, `uv.lock`, `Pipfile.lock` | Python | `pip-audit` |
| `composer.lock` | PHP | `composer audit --format=json` |
| `Cargo.lock` | Rust | `cargo audit --json` |
| `go.mod` / `go.sum` | Go | `govulncheck ./...` |
| `Gemfile.lock` | Ruby | `bundle-audit check --update` |
| imports `https://esm.sh/…`, `npm:`, `jsr:`, `deno.json`, `deno.lock` | Deno (ex. Supabase Edge Functions) | pas d'audit natif : voir étape 1.C |

3. Un `package.json` sans fichier de verrouillage : le signaler (versions non reproductibles) et ne pas en générer un sans accord.
4. Plusieurs fichiers de verrouillage pour le même `package.json` (npm et yarn par exemple) : le signaler et demander lequel fait foi.

## 1. Lancer les audits (en lecture seule)
Ne rien installer ni modifier à cette étape. Lancer les audits indépendants en parallèle.

### A. Audit natif de chaque écosystème
- Lancer l'outil du tableau, en JSON, depuis le dossier du manifeste. Un code de sortie non nul signifie souvent « vulnérabilités trouvées », pas « erreur » : lire la sortie.
- Si `node_modules` est absent, `npm audit` fonctionne quand même à partir du fichier de verrouillage ; ne pas lancer `npm install` pour auditer.
- Si l'outil n'est pas installé (`pip-audit`, `cargo-audit`, `govulncheck`, `bundle-audit`, `osv-scanner`), proposer la commande d'installation et demander avant de l'exécuter ; en attendant, utiliser OSV (étape B).
- Relever pour chaque vulnérabilité : paquet, version installée, plage vulnérable, sévérité (et score CVSS si fourni), identifiants (GHSA, CVE), version corrigée, directe ou transitive, chemin de dépendance (`npm explain <paquet>`, `pnpm why`, `yarn why`, `cargo tree -i`, `go mod why`), dépendance de production ou de développement.

### B. Base OSV (contrôle croisé et écosystèmes sans outil)
- Si `osv-scanner` est installé : `osv-scanner scan source -r .` (version 2) ou `osv-scanner -r .` (version 1) ; vérifier la syntaxe avec `--help`.
- Sinon, interroger l'API publique OSV pour les paquets à vérifier : `POST https://api.osv.dev/v1/query` avec `{"package":{"name":"…","ecosystem":"npm"},"version":"…"}` (écosystèmes : `npm`, `PyPI`, `Packagist`, `crates.io`, `Go`, `RubyGems`), ou `POST https://api.osv.dev/v1/querybatch` pour une liste. N'envoyer que des noms et versions de paquets publics, jamais de code ni de nom de paquet privé.

### C. Dépendances importées par URL (Deno, CDN)
- Lister les imports `esm.sh`, `cdn.jsdelivr.net`, `unpkg.com`, `deno.land/x`, `npm:` et `jsr:` avec leur version. Une version absente ou flottante (`@2`, `@latest`) est un risque en soi : la signaler et proposer de figer une version exacte.
- Vérifier chaque paquet npm ainsi importé via OSV (écosystème `npm`) avec la version résolue.

### D. Alertes GitHub (si le dépôt est sur GitHub et `gh` est connecté)
- `gh api repos/{owner}/{repo}/dependabot/alerts --jq '.[] | select(.state=="open") | {pkg: .dependency.package.name, sev: .security_advisory.severity, ghsa: .security_advisory.ghsa_id, fixed: .security_vulnerability.first_patched_version.identifier, manifest: .dependency.manifest_path}'`
- Une erreur 403/404 signifie souvent que les alertes Dependabot sont désactivées ou que le jeton n'a pas le droit : le dire, sans insister.

## 2. Trier
Produire une seule liste, dédoublonnée par paquet et par identifiant, triée par risque réel :
1. **Critique / élevée en production, correction disponible sans changement majeur** : à corriger en premier.
2. **Critique / élevée en production, correction seulement en version majeure** ou via une dépendance parente : décision de l'utilisateur.
3. **Dépendances de développement** (outils de build, tests, lint) : risque plus faible, sauf pour les outils qui s'exécutent sur des entrées non fiables ou en CI avec des secrets.
4. **Aucune correction publiée** : proposer une atténuation (override vers un fork corrigé, remplacement du paquet, désactivation de la fonction vulnérable) ou documenter le risque accepté.

Pour chaque entrée, regarder la description de l'avis (GHSA/OSV) pour savoir si le code vulnérable est réellement atteint par le projet (fonction appelée, option utilisée, exécution côté serveur ou navigateur). Le dire quand c'est clairement non atteignable, sans pour autant ignorer la vulnérabilité. Ne jamais affirmer qu'une vulnérabilité est sans impact sans l'avoir vérifié dans le code.

## 3. Mesurer l'état de référence avant toute modification
Avant de toucher aux dépendances, relever ce qui marche déjà, pour comparer après :
- Les scripts disponibles (`package.json` → `build`, `test`, `lint`, `type-check`… ; `pytest`, `cargo test`, `go test ./...`, `composer test`).
- Lancer le build, les tests et la vérification de types quand ils existent, et noter le résultat exact (succès, nombre d'erreurs ou de tests en échec). Des erreurs déjà présentes ne sont pas à imputer aux mises à jour : comparer les nombres.
- Vérifier que le dépôt git est propre pour les fichiers de dépendances (`git status`), afin de pouvoir annuler facilement.

## 4. Proposer puis corriger
Présenter le rapport trié et le plan de correction, puis appliquer après accord. Les mises à jour mineures et correctives (sans changement majeur) peuvent être groupées dans une seule demande d'accord ; chaque mise à jour majeure, override ou suppression de paquet demande un accord explicite.

### Ordre des corrections (du plus sûr au plus risqué)
1. **Mises à jour compatibles** (dans la plage semver déjà autorisée) :
   - npm : `npm audit fix` (simuler d'abord avec `npm audit fix --dry-run --json`) ;
   - pnpm : `pnpm update <paquet>` ; Yarn : `yarn up <paquet>` (Berry) ou `yarn upgrade <paquet>` (v1) ; Bun : `bun update <paquet>` ;
   - Python : monter la version dans le fichier de dépendances, ou `pip-audit --fix` en simulant d'abord avec `--dry-run` ; Poetry : `poetry update <paquet>` ; uv : `uv lock --upgrade-package <paquet>` ;
   - Composer : `composer update <paquet> --with-dependencies` ; Cargo : `cargo update -p <paquet>` ; Go : `go get <module>@<version corrigée>` puis `go mod tidy` ; Bundler : `bundle update <gem> --conservative`.
2. **Dépendance transitive** dont le parent n'a pas encore suivi : forcer la version corrigée du sous-paquet, en ciblant le plus étroitement possible :
   - npm : `overrides` dans `package.json` ; pnpm : `pnpm.overrides` ; Yarn : `resolutions` ; Bun : `overrides` ; Composer : contrainte explicite dans `require` ; Cargo : `[patch]` ; Go : `require` explicite ou `replace`.
   - Vérifier que la version forcée reste compatible avec la plage demandée par le parent ; sinon c'est un changement majeur déguisé, à traiter comme tel.
3. **Mises à jour majeures** (`npm audit fix --force` le ferait sans prévenir : ne jamais le lancer) : mettre à jour un paquet à la fois, lire les notes de version (changements cassants), adapter le code si nécessaire.
4. **Remplacement ou suppression** d'un paquet abandonné ou sans correction : seulement après accord, en montrant les usages dans le code.

### Règles pendant la correction
- Ne jamais supprimer le fichier de verrouillage ni `node_modules` pour « repartir de zéro », ne jamais lancer `--force`, `--legacy-peer-deps` ou équivalent sans accord explicite.
- Garder le même gestionnaire de paquets que le projet (ne pas lancer `npm install` dans un projet pnpm ou yarn).
- Ne pas changer de version de Node, Python, etc. sans accord.
- Pour les imports par URL (Deno, esm.sh) : remplacer par une version exacte corrigée, et vérifier que le même paquet n'est pas importé à des versions différentes ailleurs.
- Corriger par lots cohérents et revérifier après chaque lot, plutôt que tout d'un coup.

## 5. Vérifier
1. Relancer l'audit de l'écosystème : la vulnérabilité doit avoir disparu. S'il en reste, expliquer pourquoi (pas de correctif publié, majeure refusée…).
2. Relancer build, tests et vérification de types, et comparer avec l'état de référence de l'étape 3. Toute nouvelle erreur est due aux mises à jour : la corriger ou annuler la mise à jour concernée (`git checkout -- <fichiers de dépendances>` puis réinstallation avec la commande du projet, par exemple `npm ci`).
3. Si le projet a un serveur de développement, le démarrer et vérifier rapidement les écrans principaux.
4. Montrer le diff des fichiers de dépendances (`git diff --stat` et les lignes de version changées).

## 6. Réponse finale
Résumer en peu de lignes :
- vulnérabilités trouvées (par sévérité, production d'abord), corrigées, restantes et pourquoi ;
- paquets mis à jour (ancienne → nouvelle version), overrides ajoutés ;
- résultat des vérifications avant/après (build, tests, types) ;
- ce qui reste à faire côté utilisateur (déploiement, décision sur une majeure, activer Dependabot ou un audit en CI).
Signaler honnêtement ce qui n'a pas pu être vérifié (outil absent, pas de tests, écosystème non couvert).

## Règles
- Ne pas inventer de vulnérabilités ni de versions corrigées : se limiter à ce que disent les outils, OSV, GitHub ou l'avis officiel ; citer l'identifiant GHSA ou CVE.
- Ne rien commiter ni pousser sans demande ; ne pas ouvrir de pull request sans accord.
- Ne jamais afficher ni copier de secrets trouvés en chemin (fichiers `.env`, jetons dans des fichiers de configuration) ; en signaler seulement l'existence si c'est un risque.
- Un audit propre n'est pas une garantie de sécurité : il ne couvre que les vulnérabilités connues et publiées.
