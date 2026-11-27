#!/usr/bin/env bash
set -euo pipefail

# Cron has a tiny PATH and no XDG_RUNTIME_DIR. The GitHub key is encrypted, so
# git pull needs the user ssh-agent (ssh-github looks at $XDG_RUNTIME_DIR).
export PATH="/usr/bin:/bin:${PATH:-}"
if [[ -z "${XDG_RUNTIME_DIR:-}" && -d "/run/user/$(id -u)" ]]; then
  export XDG_RUNTIME_DIR="/run/user/$(id -u)"
fi
export GIT_TERMINAL_PROMPT=0

cron=0
for arg in "$@"; do
  case "$arg" in
    --cron) cron=1 ;;
    -h | --help)
      echo "usage: $0 [--cron]"
      exit 0
      ;;
    *)
      echo "unknown argument: $arg" >&2
      exit 2
      ;;
  esac
done

log() {
  if [[ "$cron" -eq 0 ]]; then
    echo "$*"
  fi
}

root="$(cd "$(dirname "$0")/.." && pwd)"
cd "$root"

lock_dir="${XDG_RUNTIME_DIR:-/tmp}"
if [[ ! -d "$lock_dir" ]]; then
  lock_dir="/tmp"
fi
lock="$lock_dir/agents-update.lock"
exec 9>"$lock"
if ! flock -n 9; then
  if [[ "$cron" -eq 1 ]]; then
    exit 0
  fi
  echo "another update is already running" >&2
  exit 1
fi

if [[ -n "$(git status --porcelain)" ]]; then
  if [[ "$cron" -eq 1 ]]; then
    exit 0
  fi
  echo "working tree is not clean; aborting" >&2
  git status --short >&2
  exit 1
fi

agent_sock="${XDG_RUNTIME_DIR:-}/ssh-agent.socket"
if [[ "$cron" -eq 1 && ! -S "$agent_sock" ]]; then
  exit 0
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
  log "copied skills -> $dest"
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
      if [[ "$cron" -eq 0 ]]; then
        echo "skip $name at $dest (existing symlink)" >&2
      fi
      continue
    fi
    rsync -a --delete "$src" "$dest/$name/"
  done
  log "merged skills -> $dest"
}

copy_skills "$HOME/.cursor/skills"

# Antigravity discovers global skills from ~/.gemini/config/skills.
if [[ -d "$HOME/.gemini/config" || -d "$HOME/.config/antigravity" || -d "$HOME/.gemini/antigravity-cli" ]]; then
  merge_skills "$HOME/.gemini/config/skills"
fi
