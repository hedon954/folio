This is a pure Swift macOS project. Run `make` to list commands. When starting a new product, run `make init` to set its identity and version in `Config/App.xcconfig`. XcodeGen generates the project from `project.yml`.

Use `make upgrade` to install the app locally and `make run` to run this checkout. Run `make verify` for full verification and `make release` to build the distribution image. Repository skills live in `.agents/skills/`.

Before changing behavior, design, or long-term constraints, read the [document lifecycle](docs/README.md) and the relevant active indexes. Add user-visible changes to the Unreleased section of the changelog.

Write commit messages and general project documentation in English. For PRDs and ADRs, use the requested document language. When drafting a new one, default to the language of the user's request. Keep translated READMEs, skill outlines, and user-facing localization resources alongside their English sources.
