---
name: design-feature
description: Design a feature or write a technical design document before coding. Define module boundaries, state transitions, recovery, and verification for review.
---

Start from the required outcome and the current code entry point. Trace how modules read and write data and change state. Identify reusable implementation paths. Walk through one successful operation and one failure or retry, covering compatibility and tests. Call out choices that need the user's judgment.

For a discussion or review, deliver the design in the conversation. When a document is needed, follow the [technical design guide](../../../docs/tdd/README.md) to update or create a TDD in Chinese and link it to the relevant PRDs in both directions. Cite ADRs for long-lived choices shared across features. Do not write a second English copy. Deliver the requested design first and begin coding when implementation is requested.
