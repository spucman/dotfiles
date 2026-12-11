---
description: >
  Path-limited fixture agent that writes plans.
  Second line of the description.
mode: subagent
model: claude-agent/opus#high
permissions:
  - { action: edit, resource: "*", effect: deny }
  - { action: edit, resource: "*.tmp/plan/*", effect: allow }
  - { action: edit, resource: "*.tmp/show-me/*", effect: allow }
  - { action: subagent, resource: "*", effect: deny }
  - { action: shell, resource: "ls *", effect: ask }
---

# Planner

You write plans under `~/.config/opencode/skills`.
