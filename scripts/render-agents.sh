#!/usr/bin/env bash
# Render an app's AGENTS.md from the shared template + standards.
# Usage (run from the app repo, with 0-contrib checked out alongside):
#   ../0-contrib/scripts/render-agents.sh > AGENTS.md && ln -sf AGENTS.md CLAUDE.md
#
# The app keeps its own "## This repository" section in a file named below; this script appends it so a
# re-render never clobbers the per-repo part.
set -euo pipefail

contrib_dir="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
std="$contrib_dir/standards"
source_sha="$(git -C "$contrib_dir" rev-parse HEAD 2>/dev/null || echo unknown)"
contrib_url="https://github.com/forkable-co/0-contrib"
repo_section="${1:-.agents-this-repo.md}"   # per-app section, if present

sed -e "s|{{SOURCE_SHA}}|$source_sha|g" -e "s|{{CONTRIB_URL}}|$contrib_url|g" \
    "$contrib_dir/AGENTS.template.md"

for f in core rust security auth testing pull-requests agents claims naming versioning processes time-and-i18n licensing accessibility; do
  printf '\n\n'
  cat "$std/$f.md"
done

if [[ -f "$repo_section" ]]; then
  printf '\n\n---\n\n'
  cat "$repo_section"
fi

printf '\n<!-- 0-contrib:end -->\n'
