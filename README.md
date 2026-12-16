# Agentic Foundry

Relational index of traits. A trait is one end-to-end feature implementation, committed together; its git commit SHA is its id. See [CONTEXT.md](CONTEXT.md) for the domain language.

## Front matter

See [traits/CONTEXT.md](traits/CONTEXT.md).

## Catalogue database

`foundry.sqlite3` is built from scratch and is not committed. The catalogue schema is created by the registration script.

Register the trait introduced by a commit:

    gem install sqlite3 && ruby register_trait.rb [SHA ...]

The script reads `traits/` in this repository's git history and looks for files with `type: Trait` front matter. Commits that only change payload files, or that registered already, are skipped.

## Layout

| Path | Contents |
|------|----------|
| `traits/` | Trait definitions and their medium-specific payloads. See [traits/CONTEXT.md](traits/CONTEXT.md). |
| `specimens/` | Specimens grown from foundry, as submodules. `rails-template` is the first. |
| `drafts/` | Draft traits, not yet registered. |
| `workflows/` | The feature and draft workflow documentation. |
