# Setup

Clone this repo (ssh not https) into `~/.agents`

## Update

From an existing clone with a clean working tree:

```sh
./scripts/update.sh
```

Pulls the latest, re-rsyncs `skills/` into `~/.cursor/skills/`, and merges
the same skills into Antigravity at `~/.gemini/config/skills/` when
Antigravity is installed.

### Cron

The GitHub SSH key is encrypted, so a scheduled run only works while you
are logged in and the session ssh-agent has the key. `--cron` is quiet,
skips a dirty tree, and no-ops if the agent socket is missing (no mail
from a failed pull overnight).

```cron
15 9 * * * $HOME/.agents/scripts/update.sh --cron
```

## Skills

### Cursor

Rsync `skills/` into `~/.cursor/skills/`:

```sh
rsync -a --delete skills/ ~/.cursor/skills/
```

`./scripts/update.sh` does this after a pull. If `~/.cursor/skills` is a
symlink, remove it first so rsync writes a real directory.

### Antigravity

Global skills load from `~/.gemini/config/skills/`. Merge `skills/` into
that directory so each skill from this repo is copied without deleting
other skills already there (Omarchy defaults, etc.):

```sh
mkdir -p ~/.gemini/config/skills
for src in skills/*/; do
  rsync -a --delete "$src" ~/.gemini/config/skills/"$(basename "$src")"/
done
```

`./scripts/update.sh` does this after a pull when `~/.gemini/config`,
`~/.config/antigravity`, or `~/.gemini/antigravity-cli` exists. Existing
symlinks in the dest (such as Omarchy skills) are left alone.

### Other agents

Symlink the `skills` directory for other agents, e.g. `~/.grok/skills`,
`~/.config/opencode/skills`, `~/.claude/skills`.

If this repo has already been set up on the machine, ignore the symlinks
that have already been created, skip ones that aren't needed
(eg if I don't have Claude installed don't bother with the claude symlink).

## Computers

If the hostname of this machine isn't one of the hosnames listed in
`COMPUTERS.md`, create a local file as described in the computers file and fill
out a row with the system info of this machine as best as you can.
