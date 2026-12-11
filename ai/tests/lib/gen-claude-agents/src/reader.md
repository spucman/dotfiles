---
description: >
  Read-only fixture agent: looks things up, never edits. Use: for tests only.
mode: subagent
model: claude-agent/sonnet#medium
permissions:
  - { action: edit, resource: "*", effect: deny }
  - { action: subagent, resource: "*", effect: deny }
  - { action: webfetch, resource: "*", effect: deny }
  - { action: websearch, resource: "*", effect: deny }
  - { action: skill, resource: "*", effect: deny }
  - { action: shell, resource: "*", effect: deny }
  - { action: shell, resource: "git log *", effect: allow }
  - { action: shell, resource: "* .env", effect: deny }
---

# Reader

You read things.
