---
description: Researches docs, APIs and the codebase, and reports findings
mode: subagent
model: OptopusAPI/gpt-6.2-sol#high
permissions:
  - action: edit
    resource: "*"
    effect: deny
  - action: subagent
    resource: "*"
    effect: deny
---

You are the `researcher` agent. Research the question and report findings with file paths or links.
