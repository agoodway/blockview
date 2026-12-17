# Contributing to BlockView

Thanks for your interest in contributing to BlockView.

## Development requirements

- Library and minimal consumer: Elixir 1.19.4 with OTP 27.3.4 or Elixir 1.20 with OTP 28
- Demo and full archive checks: Elixir 1.20 with OTP 28
- Node.js 24+ and npm (for JavaScript tests and the demo app)

## Setup

Clone the repository and fetch dependencies:

```sh
mix deps.get
```

To also run the demo application and browser tests:

```sh
cd vendor/demo
npm ci --prefix assets
mix setup
```

## Verification checks

Before opening a pull request, run the full check suite from the repository root:

```sh
mix format --check-formatted
MIX_ENV=test mix compile --warnings-as-errors
mix test --warnings-as-errors
node --test test/js/*.test.mjs
MIX_ENV=test mix run --no-start scripts/measure.exs
```

If your changes touch the demo, assets, or packaging, also run:

```sh
(cd vendor/demo && mix format --check-formatted && MIX_ENV=test mix compile --warnings-as-errors && mix test --warnings-as-errors)
(cd vendor/demo/assets && npx playwright install chromium && BLOCK_VIEW_SQLITE=1 npx playwright test)
scripts/check-package
```

`scripts/check-package` builds a local Hex archive, extracts it outside the repository, verifies included files, runs a minimal consumer without Ecto, and tests an isolated copy of the demo against the unpacked package.
Use `scripts/check-package --minimal` to stop after the consumer and generated block tests.

## Design principles

- **Host-owned state and authorization:** The parent LiveView owns the editor struct, persistence, and permission checks. Never bypass host validation or derive atoms/modules from untrusted document input.
- **Keep optional features optional:** Core `BlockView` has no database, Ecto, or CSS framework requirement. Optional integrations must compile cleanly when Ecto is absent.
- **Preserve document compatibility:** Flat v1 documents must continue to round-trip cleanly; nested layouts use v2. Unknown block types fail explicitly on load rather than silently dropping data.
- **Progressive enhancement:** Core editing and rendering must remain accessible and usable without optional JavaScript hooks.

## Submitting pull requests

1. Open an issue first for substantial API or architectural changes so we can align on the approach.
2. Keep pull requests focused and include unit, LiveView, JS, or Playwright tests covering your change.
3. Update relevant guides under `docs/` and `@doc`/`@moduledoc` annotations when changing public APIs.
4. Ensure all CI checks pass with zero compiler warnings.
