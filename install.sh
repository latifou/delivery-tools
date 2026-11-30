#!/usr/bin/env bash
# Installe les skills du dépôt (gsc-error-fixer, deps-vuln-fixer) pour tous vos projets Claude Code (~/.claude/skills).
# Usage : ./install.sh                    -> installation globale de tous les skills
#         ./install.sh /chemin/projet     -> installation dans un seul projet
#         ./install.sh "" deps-vuln-fixer -> installation globale d'un seul skill
set -euo pipefail
ROOT="$(cd "$(dirname "$0")" && pwd)/.claude/skills"
BASE="${1:-$HOME}"
[ -z "$BASE" ] && BASE="$HOME"
if [ $# -ge 2 ]; then SKILLS=("$2"); else SKILLS=(); for d in "$ROOT"/*/; do SKILLS+=("$(basename "$d")"); done; fi
for name in "${SKILLS[@]}"; do
  SRC="$ROOT/$name"
  [ -f "$SRC/SKILL.md" ] || { echo "Skill introuvable : $name" >&2; exit 1; }
  DEST="$BASE/.claude/skills/$name"
  mkdir -p "$DEST"
  cp -R "$SRC/." "$DEST/"
  echo "Skill $name installé dans $DEST"
done
