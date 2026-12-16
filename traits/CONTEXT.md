# Traits

One folder per trait. A trait is one end-to-end feature implementation, committed together; its git commit SHA is its id. See [../README.md](../README.md) for registration and [../CONTEXT.md](../CONTEXT.md) for the domain language, including the difference between behavioural traits and medium traits.

## Front matter

Trait files use [OKF v0.2](https://github.com/GoogleCloudPlatform/open-knowledge-format) front matter. `type: Trait` marks a trait file; `trait`, `parents` and `siblings` are OKF extension keys.

    ---
    type: Trait
    title: Routing and Service Architecture
    description: AGENTS.md routing and per-folder STANDARDS.md coding conventions.
    tags: [feature]
    trait: routing_and_service_architecture  # trait name, required
    parents: [other_trait]                   # names; must already be registered (earlier commit)
    siblings: [another_trait]                # names; must already be registered; one-way
    generated: { by: human:thom, at: 2026-11-05T00:00:00Z }
    status: stable
    ---

Only files with `type: Trait` register. Payload files under `traits/<name>/rails/` are copied into host apps and carry no trait front matter. `children` is not written by hand; it is filled in when a child registers. A parent must be registered in an earlier commit than its child.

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
- A trait that depends on another lists it in `parents` and must be registered in a later commit.
