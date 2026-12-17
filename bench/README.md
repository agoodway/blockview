# BlockView Benchmarking & Profiling Suite

Benchee-based benchmarks and OTP `:tprof` profiling for measuring and optimizing the `:block_view` package across document sizes, flat v1 vs. nested v2 trees, and all core subsystems.

## Quick start

```sh
# Run a fast pass across all suites (100 and 1,000 blocks)
mix bench --quick

# Save a baseline before making changes
mix bench --save baseline

# Make an optimization, then compare against the saved baseline
mix bench --compare baseline --only codec,operations
```

Saved snapshots and JSON summaries are written under `bench/results/<tag>/` (gitignored).

## Suites

| Suite | Covers |
| --- | --- |
| `codec` | `Codec.load/2` (flat v1 & nested v2), `Codec.migrate/2`, `Document.entries/1`, `Document.locate/2` |
| `operations` | `Operations.apply/3` (`update`, `insert`, `insert_into`, `duplicate`, `delete`, `move_to`, `reorder`) |
| `editor` | `Editor.handle/3` (typing updates, `insert`, `navigate`, `transform`, `paste`, `undo`), `Writing.catalog/1`, `Editor.dirty?/1` |
| `render` | `BlockView.editor/1` (Open Margin, Classic, View mode) and `BlockView.render/1` (Open Margin, Headless) |
| `storage` | `Storage.export_json/2`, `Storage.import_json/2`, `Storage.load/3` with host schema migrations |
| `writing` | `Writing.validate/2`, `Writing.plain/1`, `Writing.split_content/3` across 10–1,000 rich-text runs |
| `catalog` | `Registry.new/1` (builtins & full 27-block catalog), `Metadata.picker_groups/1`, `Metadata.matches?/2` |

## Common options

```sh
mix bench --help
mix bench --list
mix bench --only render --sizes 100,500,1000
mix bench --only codec --reductions
mix bench --only editor --warmup 1.0 --time 3.0 --memory-time 1.0
```

## Function-level profiling (`:tprof`)

Use `mix bench.profile` to pinpoint the exact functions consuming CPU time, heap words, or call counts:

```sh
mix bench.profile --list
mix bench.profile codec_load_v2
mix bench.profile render_editor_v2 --mode memory --top 25
mix bench.profile editor_transform_v2 --only-app
mix bench.profile storage_import_v2 --mode calls --size 1000
```

## Workflow for performance improvements

1. Capture a baseline: `mix bench --save baseline`
2. Profile the target bottleneck: `mix bench.profile <scenario>` (check both `--mode time` and `--mode memory`)
3. Implement the optimization and verify correctness with `mix test --warnings-as-errors`
4. Compare against the baseline: `mix bench --compare baseline --only <suite>`
5. Re-run `MIX_ENV=test mix run --no-start scripts/measure.exs` to cross-check the CI smoke benchmark
