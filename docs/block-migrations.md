# Upgrading stored block attributes

Give the block an independent version when its saved attributes change. For example, this release renames `amount` to `price`. Keep each step pure and retain the original functions for as long as hosts support the older documents.

```elixir
# Inside the registered pricing card module
@behaviour BlockView.Block.Migrations

@impl true
def schema_version, do: 2

@impl true
def migrations, do: %{1 => &rename_amount/1}

defp rename_amount(%{"price" => _}), do: {:error, :unexpected_price}
defp rename_amount(%{"amount" => amount} = attrs) do
  {:ok, Map.put(Map.delete(attrs, "amount"), "price", amount)}
end
defp rename_amount(_), do: {:error, :missing_amount}
```

The host pins the block transition to a [storage](storage.md) release. Here host version 3 contains version 1 cards, and host version 4 contains version 2 cards.

```elixir
{:ok, handlers} =
  BlockView.Block.Migrations.handlers(registry, %{"pricing_card" => {1, 2}})

opts = [schema_version: 4, migrations: %{3 => %{blocks: handlers}}]
{:ok, upgraded} = BlockView.Storage.load(envelope_at_host_version_3, registry, opts)
{:ok, for_save} = BlockView.Storage.dump(upgraded, registry, opts)
```

Keep earlier host steps for older supported envelopes. When card version 3 ships, leave the original range in place and add a new host step at 4 with `{2, 3}`. A host skipping the intermediate release can pin `{1, 3}` to run both functions in order. Missing steps and invalid ranges return `{:error, {type, reason}}` when building handlers.

Storage visits matching blocks at every depth and validates the final document after all host steps. Direct `BlockView.Codec.load/2` stays strict. A failed step stops the load. Keep the original payload until an explicit save succeeds. Neither loading nor dumping writes anything. Host versions live in the envelope, so each pinned step must know the starting schema for every matching block in that document.
