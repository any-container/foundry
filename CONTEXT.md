# Context

Domain language for foundry and the specimens grown from it. Status: draft.

Foundry's catalogue vocabulary is **trait**: `traits/`, `TRAIT.md`.

## Glossary

| Term | Meaning |
|------|---------|
| **Trait** | A unit of change, described in `TRAIT.md`. Its id is the foundry commit SHA that introduced it. A trait is either behavioural or a medium trait. |
| **Behavioural trait** | A trait that works in any medium, for example `session`. Its specs are tech-agnostic. |
| **Medium trait** | A trait that only exists in one medium, for example Standard Ruby linting or `routing_and_service_architecture`. Shared by every specimen in that medium, whatever its strain. Its specs may be specific to the medium. |
| **Medium** | The runtime or stack a specimen grows in, for example Ruby on Rails or Go. A medium has its own pathway of medium traits. |
| **Spec** | A test of a trait. A behavioural spec is integration or end-to-end, driven over HTTP or a browser, with a bias towards security; a medium trait may use medium-native specs, such as RSpec in Ruby on Rails. A trait has many specs. |
| **Key spec** | The one spec of a trait that is a single pass/fail contract check. Mutants of other traits run against it. A behavioural trait uses its end-to-end happy-path spec (`@key` scenario); a medium trait uses a medium-native contract spec, which is not necessarily end to end. |
| **Pathway** | The transitive upstream and downstream dependencies between traits. A parent is upstream of its children. |
| **Strain** | A named set of behavioural traits in foundry. It includes every trait upstream of its members. A strain has no medium, so it can grow in any medium. |
| **Catalogue** | Foundry: holds traits, specs, strains and media. |
| **Specimen** | A repository grown from one strain in one medium, for example `rails-template`. Grown one expression at a time, upstream first, starting with the medium traits. Its git history records the growth. |
| **Expression** | One trait as built in a specimen. A specimen has exactly one expression per trait in its strain and per trait of its medium. An expression has many blobs and many mutants. |
| **Blob** | One file of an expression, identified by git blob SHA and path. |
| **Mutant** | A change to one expression, at one locus, that must fail a target spec. Mutants live in the specimen repository. Each has a base blob and a patch against it. |
| **Locus** | Where a mutant changes code: one blob of its expression, plus start and end line:char. Derived from the mutant's base blob and patch; reported, not authored. |
| **Screen** | One CI run of a specimen commit. Records many observations. Lives in the specimen repository. |
| **Observation** | One spec run under one mutant, or under the unmutated baseline: passed or failed. |
| **Phenotype** | All observations of one mutant. Derived, not stored. |

## Rules

- **Valid spec.** Every spec passes on the baseline, and at least one mutant fails it.
- **Independence.** A mutant of trait A fails its target spec, and passes the key spec of every trait in its specimen that is neither A nor downstream of A: upstream traits and traits outside A's pathway alike. The specimen's traits are its strain's traits plus its medium's traits, so a mutant never runs another medium's or another strain's key specs. A's own key spec is not required: a mutant may break its own trait, and its target spec covers A. Only key specs are checked, to keep screens affordable. A mutant that breaks a non-key spec of such a trait can go unnoticed; this trade-off is accepted.
- **Complete strain.** A strain contains every trait upstream of its members.
- **Portable strain.** A behavioural trait never has a medium trait as a parent. A specimen grows its medium traits first, and its behavioural expressions build on them, so the same strain can grow in any medium.
- **Medium pathway.** A medium trait may only have parents in the same medium.
- **Complete specimen.** A specimen has one expression per trait in its strain and its medium, no more and no fewer.
- **Valid mutant base.** A mutant's patch applies cleanly to its base blob, which is a blob of its expression. The locus is derived from them. Changing an expression invalidates mutants whose base blobs change, so a maintenance PR must revalidate or update them.
- **Iterative growth.** A specimen is grown, not built in one shot. Each step adds one expression and its mutants, medium traits first and then in pathway order, and its screen passes before the next step starts.

## Catalogue

Built by `bin/register` (library: `lib/foundry/`) from front matter into `foundry.sqlite3` at the repo root, a git-ignored build artifact. Registration fails, listing every error, unless all rules above that concern the catalogue hold; then it replaces the database.

| Path | Front matter |
|------|--------------|
| `media/<name>/MEDIUM.md` | `type: Medium`, `medium: <name>`, `title` |
| `traits/<name>/TRAIT.md` | `type: Trait`, `trait: <name>`, `kind`, `medium`, `parents`, `specs`; see [traits/CONTEXT.md](traits/CONTEXT.md) |
| `strains/<name>/STRAIN.md` | `type: Strain`, `strain: <name>`, `title`, `traits` (behavioural trait names, upstream included) |

Tables: `media`, `traits` (kind, medium), `trait_parents` (pathway edges), `specs` (key and security flags), `strains`, `strain_traits`. Traits are keyed by name for now, not commit SHA. Ruby callers `require "foundry"` and use `Foundry::Catalogue.open`.

Pathway queries, on `Foundry::Catalogue`, for the screen runner:

| Method | Returns |
|--------|---------|
| `upstream(trait)`, `downstream(trait)` | Trait names, transitive, excluding the trait itself, sorted. Recursive CTEs over `trait_parents` with `UNION`, so diamonds collapse; registration rejects cycles. |
| `specimen_traits(strain:, medium:)` | The strain's traits plus the medium's traits, sorted. |
| `required_key_specs(trait, strain:, medium:)` | The key specs a mutant of `trait` must pass (Independence rule), as `specs` rows sorted by trait. |
| `required_key_specs_within(trait, scope)` | The same, with the scope given as trait names. |

They raise `Foundry::Catalogue::NotFound` for an unknown trait, strain or medium, and `Foundry::Catalogue::OutOfScope` if the trait is not in scope. Spec paths are relative to the foundry root; `Foundry.absolute_path(path)` resolves one. A medium trait's specs are payload copied into the specimen (`traits/<name>/rails/spec/x_spec.rb` lands at `spec/x_spec.rb`), so a screen runner runs the specimen's copy and must map the foundry path to the specimen path; the catalogue does not record that mapping. `bin/pathway upstream|downstream|key-specs <trait> [--strain S --medium M | --traits a,b] [--absolute]` prints the same, one item per line, for shell callers.

## Model

```mermaid
flowchart LR
    subgraph foundry["foundry (catalogue)"]
        T["TRAIT<br/>id: commit sha<br/>name, parents<br/>kind: behavioural or medium<br/>TRAIT.md"]
        S["SPEC<br/>id, trait_id<br/>behavioural: integration / e2e<br/>medium: medium-native<br/>security flag, key flag<br/>(key = one contract check per trait)<br/>HTTP or browser driver, RSpec, ..."]
        ST["STRAIN<br/>name<br/>set of behavioural traits"]
        MD["MEDIUM<br/>name, e.g. Ruby on Rails, Go<br/>set of medium traits"]
        T -->|"upstream of (pathway, transitive)"| T
        T -->|"specified by (1..many)"| S
        ST -->|"includes many"| T
        MD -->|"includes many"| T
    end

    subgraph repo["specimen repo (e.g. rails-template)"]
        R["SPECIMEN<br/>repo, commit sha"]
        E["EXPRESSION<br/>one per trait in strain + medium"]
        B["BLOB<br/>blob sha, path"]
        M["MUTANT<br/>id, target spec_id<br/>base blob sha, patch"]
        L["LOCUS (derived)<br/>blob sha<br/>start line:char<br/>end line:char"]
        D["DIFF<br/>base blob + patch → mutant"]
        SC["SCREEN (CI run)<br/>specimen commit, run id"]
        O["OBSERVATION<br/>spec × mutant or baseline<br/>passed?"]
        R -->|"has one per trait"| E
        E -->|"has many"| B
        E -->|"has many"| M
        M -->|"has derived"| L
        M -->|"changes one"| B
        M -->|"applied to base blob"| D
        L -->|"in one"| B
        L -->|"derived from"| D
        R -->|"screened by"| SC
        SC -->|"records many"| O
        M -->|"observed in"| O
    end

    R -->|"grown from"| ST
    R -->|"grown in"| MD
    E -->|"expresses"| T
    M -->|"must fail target spec"| S
    M -.->|"must pass key spec of every trait not downstream"| S
    S -->|"observed in"| O
```
