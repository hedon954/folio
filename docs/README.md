# Project documentation

Start with the [product requirements](prd/README.md) for the behavior you are changing. Follow the header links to its [technical designs](tdd/README.md) and related [architecture decisions](adr/README.md). Summarize user-visible changes in the root [changelog](../CHANGELOG.md).

## What to update

| Change | Documentation to maintain with the change |
| --- | --- |
| New or changed behavior or interaction rules | Describe the problem, scope, and observable acceptance criteria in the PRD. Cover implementation boundaries, failure paths, tests, and runtime checks in the TDD. Update existing designs when they still apply. |
| Module refactor or fix for behavior that diverges from an existing requirement | Update the affected TDD and regression tests. Keep the existing PRD if the requirements still hold. Mechanical edits require no new document. |
| New long-term constraint, such as a storage format, permission, distribution trust decision, or dependency | Record the context, alternatives, choice, costs, and verification in an ADR. Decisions and requirements can have many-to-many relationships. |
| Significant incident or migration | Record the trigger, impact, recovery steps, and regression evidence in the relevant TDD. Create a separate retrospective in `docs/bugs/` when warranted and link it back. |

## Numbering, acceptance, and revision

Use `prd/NNN-topic.md` for PRDs, `adr/NNNN-topic.md` for ADRs, and `tdd/topic.md` for TDDs. Keep numbering continuous across releases. Check indexes, archives, and drafts on the current branch before assigning a number. List each active document's version, status, and scope in its directory's README.

Use Markdown bullets for `Status`, `Version`, and applicable relationships in the document header. Resolve links relative to that document. Use `unreleased` or the marketing version. Revise proposals as feedback arrives. When accepting a proposal, include runnable or observable acceptance criteria. An accepted PRD links to its TDD under `Technical design`, and the TDD links back under `Requirements`. Either may cover multiple documents. An independent engineering design may cite an ADR directly.

- A revision links to its predecessor with `Revises`. The predecessor links back with `Revised by`. A new ADR uses `Supersedes` or `Partially supersedes`, and the old ADR uses `Superseded by`. Each field can link to multiple files.
- For partial supersession, identify the affected clauses and retain the constraints that still apply. For full supersession, set the old document's status to `Superseded` and update the index. Record why a proposal was `Rejected` when useful. Abandoned, uncommitted drafts can be removed.
- A PRD's `Related decisions` field and an ADR's `Based on` field can link to each other. An ADR can link to a TDD with `Implemented by`, and the TDD links back with `Based on`. Ordinary links in document bodies are references.

## Long-term maintenance and archiving

Read the current PRD and ADR baselines first, followed by documents for the three most recent released marketing versions and `unreleased` work. Use the newest-first order of the changelog. One version may contain several requirements and decisions, or only bug fixes.

Starting with the fourth release, review each PRD or ADR that leaves the active window. Fold still-valid requirements, decisions, rationale, and acceptance boundaries into the directory's `baseline.md`. Record `Status: Accepted` and `Version: Through X.Y.Z` in its header. Link the original records by number in the body. Use `git mv` to preserve the originals under `docs/archive/<version>/<original-directory>/`. Redirect active relationships to the baseline, restore reciprocal links, and update the indexes. Retired rules stay in the archive.

Keep a TDD active while its implementation needs maintenance, troubleshooting, or verification. When retiring that implementation, archive the TDD and update its linked documents. At release, replace `unreleased` with the shipped marketing version in the documents and index entries for delivered work. Leave deferred items under `unreleased`. For maintenance branches, use that branch's tags, changelog, and indexes.

## Release notes

During development, add user-visible changes to `## [Unreleased]` in `CHANGELOG.md`. Before releasing, review the work delivered since the previous tag. Move the relevant entries to `## [X.Y.Z] - YYYY-MM-DD` in newest-first order. Write in English about what users can do and what was fixed. Include compatibility, migration, privacy, and known limitations when relevant. Link each concrete change to its commit or merged pull request.

Maintain the release candidate's marketing version and build number in `Config/App.xcconfig`. Increment the build number and match the marketing version to the tag. Preview the output of `make release-notes RELEASE_TAG=vX.Y.Z`. GitHub publishes that Markdown as the release body, which the app reads for its update window.
