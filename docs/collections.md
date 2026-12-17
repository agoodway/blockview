# Ship a collection

A collection supplies a type map and, optionally, a list of assets the host bundles.
Any existing module exporting `blocks/0` works. The behaviour adds compile-time callback
checks. See the [standalone example](https://github.com/agoodway/blockview/tree/main/vendor/demo/vendor/example_commerce) and
[demo registration](https://github.com/agoodway/blockview/blob/main/vendor/demo/lib/demo/catalog.ex).

```elixir
defmodule ExampleCommerce do
  @behaviour BlockView.Collection

  @impl true
  def blocks, do: %{"pricing_card" => ExampleCommerce.PricingCard}

  @impl true
  def assets do
    %{css: ["priv/static/card.css"], hooks: [{"priv/static/card.mjs", "cardHooks"}]}
  end
end
```

## Install in Phoenix

Add the collection as a Mix dependency. For development the demo uses a path dependency
and a single host-selected BlockView checkout. In a published collection declare the
compatible version range for BlockView and the minimum Elixir version. The example
targets Elixir 1.20 and BlockView `~> 0.1.0` in this repository. Its browser
assets require no npm dependencies. List any npm dependencies and their versions
in your own package's README.

```elixir
{:ok, %{registry: registry, assets: assets}} =
  BlockView.Collection.compose([BlockView.builtins(), ExampleCommerce])

[{ExampleCommerce, %{css: styles, hooks: factories}}] = assets
```

Pass the same registry to the editor, reader and loader. A duplicate type fails
with `{:error, {:duplicate_type, type}}` even if the modules are identical. When
intentionally replacing one implementation, use `Map.replace!/3` on the combined
registry and validate the result with `BlockView.Registry.new/1`.

## Bundle the assets

The assets list preserves input order and identifies each provider. Paths are
relative to that provider's root. The host chooses which assets to import.
With an esbuild alias named `example_commerce` pointing at the dependency root,
use the following in your LiveSocket entry point.

```js
import "example_commerce/priv/static/card.css"
import {cardHooks} from "example_commerce/priv/static/card.mjs"

const hooks = {...existingHooks, ...cardHooks()}
```

Use package-specific hook names such as `ExampleCommerceCard` so merging hooks
doesn't replace another package's controls. Load them on read-only pages too.
Serve the [sample thumbnail](https://github.com/agoodway/blockview/blob/main/vendor/demo/priv/static/images/pricing-card.svg)
at the path declared by the card. Scope styles to the block and use the supplied
DOM ID for each component instance.

## Verify distribution

Include `lib`, `priv/static`, `mix.exs` and the usage guide in the collection's
Hex package files. Run `scripts/check-package` from this repository with demo
dependencies installed. The script builds both local archives, checks their contents,
generates a block in a minimal Ecto-free app, and runs the Phoenix demo and Chromium
suite against the unpacked dependencies. No packages are published.
