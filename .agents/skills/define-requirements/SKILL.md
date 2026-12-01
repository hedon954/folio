---
name: define-requirements
description: Clarify product requirements, scope, and observable acceptance criteria, or write and revise a PRD when requested.
---

Read existing PRDs first. Identify the user, their current workflow, and the outcome that should change. For a discussion, present the findings in the conversation. When asked for a document, follow the project's numbering and directory conventions. New projects can start in `docs/prd/`.

Use the [Chinese PRD outline](references/prd.zh-CN.md) for a Chinese document and the [English PRD outline](references/prd.md) for an English one. Follow the user's requested document language. If they leave it open, keep the language of an existing PRD or match their request when starting a new one.

Cover the normal flow, empty states, recovery after failure, and data that must survive a restart. For each acceptance criterion, specify an action and an observable result. List open product questions separately and link existing constraints.

Update the PRD index according to the [document lifecycle](../../../docs/README.md). When adopting or revising a requirement, link it to its TDD in both directions. State the scope of any partial revision.
