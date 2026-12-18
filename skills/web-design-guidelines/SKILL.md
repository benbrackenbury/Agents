---
name: web-design-guidelines
description: Review UI code for Web Interface Guidelines compliance. Use when asked to "review my UI", "check accessibility", "audit design", "review UX", or "check my site against best practices".
metadata:
  author: vercel
  version: "1.0.0"
  argument-hint: <file-or-pattern>
---

# Web Interface Guidelines

Review files for compliance with Web Interface Guidelines.

Ask for files or patterns if missing. Run

```sh
python3 ~/.agents/skills/web-design-guidelines/scripts/guidelines.py 'src/**/*.tsx'
```

Substitute the requested files or quoted patterns. Read each returned file, apply the freshly fetched guidelines and report findings in their terse `file:line` format.
If the script cannot fetch the rules, use the web tool on https://raw.githubusercontent.com/vercel-labs/web-interface-guidelines/main/command.md.
