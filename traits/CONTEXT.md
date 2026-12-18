# Traits

One folder per trait. A trait is one end-to-end feature implementation, committed together; its git commit SHA is its id. See [../CONTEXT.md](../CONTEXT.md) for the domain language, including the difference between behavioural traits and medium traits.

## Front matter

Trait files use [OKF v0.2](https://github.com/GoogleCloudPlatform/open-knowledge-format) front matter. `type: Trait` marks a trait file; `trait`, `kind`, `medium`, `parents`, `specs` and `siblings` are OKF extension keys. `bin/register` reads them into the catalogue (see [../CONTEXT.md](../CONTEXT.md#catalogue)).

    ---
    type: Trait
    title: Routing and Service Architecture
    description: AGENTS.md routing and per-folder STANDARDS.md coding conventions.
    tags: [feature]
    trait: routing_and_service_architecture  # trait name, required; equals the folder name
    kind: medium                             # behavioural or medium, required
    medium: ruby_on_rails                    # medium traits only: a folder under media/
    parents: [other_trait]                   # names of registered traits; default []
    specs:                                   # paths relative to this folder; exactly one key: true
      - { path: rails/spec/architecture/standards_spec.rb, key: true }
      - { path: rails/spec/other_spec.rb, security: true }
    siblings: [another_trait]                # names; one-way; not registered yet
    generated: { by: human:thom, at: 2026-11-05T00:00:00Z }
    status: stable
    ---

Only files with `type: Trait` register. Payload files under `traits/<name>/rails/` are copied into host apps and carry no trait front matter. `children` is not written by hand; the catalogue derives it from `parents`. Registration checks that parents exist, not commit order.

## Structure

    traits/
      CONTEXT.md                 this file
      <trait_name>/
        TRAIT.md                 stack-independent description, with OKF front matter (`type: Trait`)
        template.rb              Rails app template that injects the payload
        <stack>/                 one folder per implementation, for example `rails/`
          TRAIT.md               stack-specific details; no front matter; not copied into host apps
          ...                    payload, laid out as it will appear in the host app

| Path | Contents |
|------|----------|
| `<trait_name>/` | Snake case, equal to `trait:` in the front matter. |
| `<trait_name>/TRAIT.md` | Registers the trait. Concepts, configuration, interface, and a table of implementations. |
| `<trait_name>/template.rb` | Run from the host app root with `bin/rails app:template LOCATION=.../traits/<trait_name>/template.rb`. Points `source_paths` at the stack folder, copies the payload, and excludes `TRAIT.md`. |
| `<trait_name>/<stack>/TRAIT.md` | Requirements, what injection does, and testing for that stack. |
| `<trait_name>/<stack>/**` | Payload files, copied as is into the host app. |

## Rules

- Only files with `type: Trait` front matter register. Payload files carry none.
- Injection is additive and idempotent. It never deletes host code, and leaves existing host files untouched or prompts on conflict.
- A trait that depends on another lists it in `parents`. Behavioural traits never have medium-trait parents; medium traits only have parents in their own medium (see the rules in [../CONTEXT.md](../CONTEXT.md#rules)).
- Every trait declares its specs, exactly one with `key: true`.
