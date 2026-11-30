# gsc-error-fixer

Skills Claude Code :

- **gsc-error-fixer** : audite automatiquement un site et son code local pour trouver, puis corriger, les erreurs Google Search Console (indexation, 404, redirections, robots.txt, canonical, données structurées, Core Web Vitals).
- **deps-vuln-fixer** : vérifie les vulnérabilités connues des dépendances (npm, pnpm, yarn, bun, Python, Composer, Cargo, Go, Ruby, imports Deno) et les corrige sans casser le build.

## Installation

Globale (tous vos projets, tous les skills) :

    git clone https://github.com/latifou/gsc-error-fixer
    cd gsc-error-fixer && ./install.sh

Dans un seul projet :

    ./install.sh /chemin/vers/mon-projet

Un seul skill :

    ./install.sh "" deps-vuln-fixer

## Utilisation de deps-vuln-fixer

Dans le dossier du projet, lancez `claude`, puis par exemple :

    /deps-vuln-fixer                  audit complet
    /deps-vuln-fixer --prod           dépendances de production seulement
    /deps-vuln-fixer axios            un seul paquet
    /deps-vuln-fixer GHSA-xxxx-xxxx-xxxx   suis-je concerné par cet avis ?

Le skill propose les corrections et attend votre accord avant toute mise à jour majeure ou override, puis compare build, tests et types avant et après.

## Utilisation de gsc-error-fixer

Dans le dossier du site, lancez `claude`, puis tapez par exemple :

    Audite mon site et corrige les erreurs Search Console

Le skill déduit le domaine depuis le code, teste le site en production, lit Search Console si vous êtes connecté dans Chrome (Claude in Chrome), puis propose les corrections.
