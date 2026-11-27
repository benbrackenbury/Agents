#!/usr/bin/env bash
set -euo pipefail

root="$(cd "$(dirname "$0")/.." && pwd)"
cd "$root"

if [[ -n "$(git status --porcelain)" ]]; then
  echo "working tree is not clean; aborting" >&2
  git status --short >&2
  exit 1
fi

git pull --ff-only

# Full replace: dest should match skills/ exactly.
copy_skills() {
  local dest="$1"

  if [[ -L "$dest" ]]; then
    rm "$dest"
  fi
  mkdir -p "$dest"
  rsync -a --delete skills/ "$dest/"
  echo "copied skills -> $dest"
}

# Merge: update each skill from this repo, leave other dest skills alone
# (e.g. Omarchy defaults in Antigravity).
merge_skills() {
  local dest="$1"
  local src name

  mkdir -p "$dest"
  for src in skills/*/; do
    name="$(basename "$src")"
    if [[ -L "$dest/$name" ]]; then
      echo "skip $name at $dest (existing symlink)" >&2
      continue
    fi
    rsync -a --delete "$src" "$dest/$name/"
  done
  echo "merged skills -> $dest"
}

copy_skills "$HOME/.cursor/skills"

# Antigravity discovers global skills from ~/.gemini/config/skills.
if [[ -d "$HOME/.gemini/config" || -d "$HOME/.config/antigravity" || -d "$HOME/.gemini/antigravity-cli" ]]; then
  merge_skills "$HOME/.gemini/config/skills"
fi
