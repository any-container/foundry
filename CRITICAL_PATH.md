# Critical Path

Status: draft. Terms are defined in [CONTEXT.md](CONTEXT.md).

Goal: a multi-stage growth CI, executed in Ruby, that grows a specimen one expression at a time and screens every step with specs and mutants.

## Stages

Growth is built in two stages. The first trait in each stage is the pilot that builds and documents its part of the pipeline.

1. **Medium stage.** Migrate `routing_and_service_architecture` (Ruby on Rails), currently `traits/routing_and_service_architecture/`, into the first medium trait. That work builds the catalogue schema, specimen manifest, mutant format, screen runner and growth check, and documents each one.
2. **Behavioural stage.** Add `session` as the first behavioural trait. That work adds Cucumber specs, the specimen contract and the spec runner.

The walking skeleton is done when `rails-template` grows both expressions in two screened steps, each with at least two mutants.

## Steps

Steps in order. Each depends on the ones before it unless marked as parallel.

### Medium stage: `routing_and_service_architecture`

| # | Step | Repo | Done when | Status |
|---|------|------|-----------|--------|
| 1 | **Answer [#12](https://github.com/any-container/foundry/issues/12) for this trait.** What its mutants and key spec are. Its existing `spec/architecture/standards_spec.rb` (RSpec, medium-specific) is the starting point; a mutant might remove a `STANDARDS.md` or break an `AGENTS.md` symlink. | foundry | #12 has an answer, at least for this trait. | Done, [#14](https://github.com/any-container/foundry/pull/14) |
| 2a | **Ruby tests and CI.** Add a Gemfile, an RSpec suite and a CI workflow that runs it on every PR, whatever its base branch. | foundry | A PR shows a passing RSpec check. | Approved, [#15](https://github.com/any-container/foundry/pull/15) |
| 2b | **Catalogue schema.** Build the catalogue database, `foundry.sqlite3`, with trait kind (behavioural or medium), media and strains, and a registration script that reads them from front matter. Register Ruby on Rails as the first medium and this trait as its first medium trait. | foundry | Registration registers all three; strain completeness and portability are checked at registration; tests pass in foundry's PR CI. | Approved, [#16](https://github.com/any-container/foundry/pull/16) |
| 3 | **Pathway queries.** `upstream(trait)`, `downstream(trait)`, and the key specs a mutant of a trait must pass. | foundry | Callable from the screen runner. | In progress, [#17](https://github.com/any-container/foundry/pull/17) |
| 4 | **Specimen manifest.** The specimen declares its strain, its medium, the foundry commit it is pinned to, and for each expression its trait and blobs. | specimen | `rails-template` has a manifest with this trait's expression. | Todo |
| 5 | **Mutant format.** One file per mutant under the expression: id, target spec, base blob SHA and path, and a patch. The locus (start and end line:char) is derived from the base blob and patch and reported, not authored. | specimen | Format documented; a tool checks that each patch applies cleanly to its base blob and derives its locus; this trait has at least two mutants. | Todo |
| 6a | **Screen runner, local.** Runs the baseline, then each mutant: apply its patch to its base blob (deriving and reporting its locus), run its target spec (must fail) and the key specs of every trait not downstream (must pass), revert. Writes the observations. | foundry | Screens `rails-template` locally. | Todo |
| 6b | **Screen runner in CI.** Run the screen runner in CI. | foundry | Screens `rails-template` in CI. | Todo |
| 7a | **Growth check.** On a specimen PR: a growth PR adds exactly one new expression, in pathway order, with mutants; a maintenance PR adds none and may change existing expressions or other files. Both run the whole screen. | specimen | A CI check on `rails-template`. Growing this trait as step one passes it, and a maintenance PR passes without adding an expression. | Todo |
| 7b | **Require the growth check.** Make it a required check in `rails-template` branch protection. Human step: needs admin access. | specimen | Merging is blocked when the growth check fails. | Todo |
| 8 | **Document the medium stage.** How to add a medium, a medium trait and its mutants. | foundry | A second medium trait could be added from the docs alone. | Todo |

### Behavioural stage: `session`

| # | Step | Repo | Done when | Status |
|---|------|------|-----------|--------|
| 9 | **Spec format.** Cucumber `.feature` files in `specs/<trait>/`, tagged `@key` (one per trait) and `@security`. Shared step definitions in Ruby, in foundry. Parallel with 1–8. | foundry | `specs/CONTEXT.md` describes it; one example feature exists. | Todo |
| 10 | **Specimen contract.** How the spec runner reaches a specimen: a boot command, a base URL, a health check, a reset between runs. | foundry | Documented; `rails-template` implements it. | Todo |
| 11 | **Spec runner.** Runs chosen features against a base URL with Cucumber, Capybara (browser) and an HTTP client, and writes one observation per scenario as JSON. The screen runner uses it, booting the specimen per mutant. | foundry | Runs the example feature against `rails-template` locally and in CI. | Todo |
| 12a | **`session` features.** Write the `session` Cucumber features, including its `@key` scenario. | foundry | Features exist and run against `rails-template` with the spec runner. | Todo |
| 12b | **Grow `session`.** Grow its expression and mutants in `rails-template`. | specimen | Screen passes. The walking skeleton is done. | Todo |

Not on the critical path, later:

- Mutant discovery, for example with the [`mutant`](https://github.com/mbj/mutant) gem, proposing candidate mutants for an agent or human to curate.
- Move the drafts workflow from features to traits.
- A second medium (for example Go), to prove the specs are tech-agnostic.
- Screen cost control: caching, parallel boots, screening only changed expressions.

## Spec technology

**Decision: Cucumber** for behavioural trait specs, with Ruby step definitions using Capybara and an HTTP client. Feature files double as readable documentation of the trait, and `@key` and `@security` tags carry the spec metadata. Medium traits may use medium-specific specs, such as RSpec in Ruby on Rails (see [#12](https://github.com/any-container/foundry/issues/12)). Hurl or Schemathesis can be added later as extra security specs.

## Pipelines

Four diagrams:

1. [Repositories](#repositories): how foundry and a specimen point at each other.
2. [Catalogue registration](#catalogue-registration-foundry): how traits, specs, strains and media enter foundry.
3. [Growth step](#growth-step-specimen-pr): the check on every specimen PR.
4. [Screen](#screen): baseline, then each mutant against its target spec and key specs.

### Repositories

Foundry already holds `rails-template` as a submodule, so the specimen pins a foundry commit in its manifest instead of a second submodule, avoiding a cycle.

```mermaid
flowchart LR
    F["foundry<br/>traits, specs, strains, media<br/>spec + screen runners"]
    S["specimen<br/>e.g. rails-template<br/>manifest, expressions, mutants"]
    S -->|"manifest pins foundry commit"| F
    F -->|"submodule tracks main"| S
```

### Catalogue registration (foundry)

```mermaid
flowchart LR
    PR["PR to foundry<br/>adds trait, spec, strain or medium"] --> R["register<br/>read front matter"]
    R --> V{"valid?<br/>parents exist<br/>one key spec<br/>strain complete + portable"}
    V -->|yes| DB[("foundry.sqlite3")]
    V -->|no| X["fail PR"]
```

### Growth step (specimen PR)

```mermaid
flowchart TB
    PR["PR to specimen"] --> N{"new expressions?"}
    N -->|"one: growth"| G{"in pathway order?<br/>parents already grown?<br/>has mutants?"}
    N -->|"none: maintenance"| V{"manifest still complete?"}
    N -->|"more than one"| X["fail"]
    G -->|no| X
    G -->|yes| SC["screen the whole specimen"]
    V -->|no| X
    V -->|yes| SC
    SC --> OK{"all observations<br/>match the rules?"}
    OK -->|yes| M["mergeable"]
    OK -->|no| X
```

### Screen

```mermaid
flowchart TB
    B["boot specimen<br/>(baseline)"] --> A["run all specs"]
    A --> A1{"all pass?"}
    A1 -->|no| X["fail"]
    A1 -->|yes| L["for each mutant"]
    L --> P["derive locus, apply patch to base blob, boot"]
    P --> T["run target spec<br/>must fail"]
    T --> K["run key specs of traits<br/>not downstream<br/>must pass"]
    K --> RV["revert"]
    RV --> L
    L -->|done| O["write observations"]
```
