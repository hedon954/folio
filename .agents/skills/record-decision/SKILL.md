---
name: record-decision
description: Compare architecture options that affect long-term maintenance, record the decision and its trade-offs, or revise an existing ADR.
---

Find the relevant requirements and accepted ADRs. Identify the constraint driving the decision and compare maintenance, migration, and compatibility costs. For platform dependencies, verify the project's supported OS versions and architectures. During a discussion, present trade-offs and keep unresolved questions open.

Follow the project's numbering convention when recording a decision. New projects can start in `docs/adr/`. Write the ADR in Chinese, using the [Chinese ADR outline](references/adr.zh-CN.md). Process documents under `docs/` do not have an English copy.

Include verification commands or experiment results and identify assumptions that still need testing. Link a replacement decision to its predecessor in both directions.

Update the ADR index according to the [document lifecycle](../../../docs/README.md). Record whether a decision supersedes all or part of an earlier one. Link both records and identify the constraints that still apply.
