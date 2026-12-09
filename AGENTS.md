This is a pure Swift macOS project. Run `make` to list commands. When starting a new product, run `make init` to set its identity and version in `Config/App.xcconfig`. XcodeGen generates the project from `project.yml`.

Use `make upgrade` to install the app locally and `make run` to run this checkout. Run `make verify` for full verification and `make release` to build the distribution image. Repository skills live in `.agents/skills/`.

Before changing behavior, design, or long-term constraints, read the [document lifecycle](docs/README.md) and the relevant active indexes. Add user-visible changes to the Unreleased section of the changelog.

Write commit messages in English. Documents under `docs/` that describe the development process — PRDs, TDDs, ADRs, indexes, and the lifecycle — are Chinese only. Do not add an English twin or an in-document English translation. Keep `README.md` and `README.zh-CN.md`, and keep user-facing localization resources in both languages. The published release notes stay the single `CHANGELOG.md` body the update window reads.
