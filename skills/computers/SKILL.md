---
name: computers
description: >-
  Loads the inventory of the user's machines from COMPUTERS.md before acting
  on any computer, host, server, or device they mention. Use when they say
  Mac mini, MacBook, MacBook Pro, dev server, server, hostname, Tailscale,
  SSH into, always-on, test on my Mac, develop on my server, run this on
  another machine, which computer, or otherwise refer to their hardware.
---

# Computers

Before answering or acting, run `python3 ~/.agents/skills/computers/scripts/computers.py current`.
The helper reads ~/.agents/COMPUTERS.md and switches to COMPUTERS.local.md when the current hostname is absent.
Read the rules in the selected file. Use `list` for inventory questions and `resolve "Name or hostname"` before targeting a machine.
Use only the selected inventory for SSH, specs and availability. Stop on unknown or ambiguous targets.
