# Block discovery

A block's `metadata/0` must return a map with a nonblank `:label`. The DSL
generates it from the block declaration. Override it after the declaration
to add details used by the gallery and insertion menus.

```elixir
defmodule ShopWeb.Blocks.PricingCard do
  use BlockView.Block

  block "Pricing card" do
    field :title, :string
  end

  @impl true
  def metadata do
    Map.merge(super(), %{
      category: "Commerce",
      description: "Show a subscription plan",
      keywords: ["subscription", "billing"],
      icon: "pricing",
      thumbnail: "/images/pricing-card.svg"
    })
  end
end
```

Use nonblank strings and a list of nonblank keyword strings. Serve the
optional thumbnail from a root-relative path on the same origin. Encode
spaces as `%20`. Omit the thumbnail or use `nil` for an icon. Icon names
use the built-in picker icons, with a box for unknown names.
`BlockView.Registry.new/1` rejects malformed metadata with
`{:error, {:invalid_block, type}}`.

`BlockView.Metadata.entry(type, module)` returns only the type, label and
five discovery fields shown above. Built-in types retain their categories
and descriptions. Other types default to “Custom” and “Custom block”.
The default icon name is the type and the keyword list starts empty.

`BlockView.Writing.catalog(editor)` restricts entries to the current slot
and sorts by label then type. `BlockView.Metadata.matches?(entry, query)`
requires every search word to appear in the type, label, category,
description or keywords, ignoring case. An empty query matches everything.
Custom menu slots still receive `{type, label}` tuples in both `entries`
and `matches`.
