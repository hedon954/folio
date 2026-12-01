---
name: record-decision
description: Compare architecture options that affect long-term maintenance, record the decision and its trade-offs, or revise an existing ADR.
---

Find the relevant requirements and accepted ADRs. Identify the constraint driving the decision and compare maintenance, migration, and compatibility costs. For platform dependencies, verify the project's supported OS versions and architectures. During a discussion, present trade-offs and keep unresolved questions open.

Follow the project's numbering convention when recording a decision. New projects can start in `docs/adr/`. Use the [Chinese ADR outline](references/adr.zh-CN.md) for a Chinese document and the [English ADR outline](references/adr.md) for an English one. Follow the user's requested document language. If they leave it open, keep the language of an existing ADR or match their request when starting a new one.

Include verification commands or experiment results and identify assumptions that still need testing. Link a replacement decision to its predecessor in both directions.

Update the ADR index according to the [document lifecycle](../../../docs/README.md). Record whether a decision supersedes all or part of an earlier one. Link both records and identify the constraints that still apply.
