defmodule BlockView.CollectionTest do
  use ExUnit.Case, async: true

  alias BlockView.{Collection, Registry}

  defmodule Cards do
    def blocks, do: %{"card" => BlockView.Blocks.Text}

    def assets,
      do: %{css: ["priv/static/card.css"], hooks: [{"priv/static/card.mjs", "cardHooks"}]}
  end

  defmodule BadBlocks do
    def blocks, do: []
  end

  defmodule BadAssets do
    def blocks, do: %{}
    def assets, do: %{css: ["priv/../other.css"], hooks: []}
  end

  defmodule AbsoluteAssets do
    def blocks, do: %{}
    def assets, do: %{css: [], hooks: [{"/tmp/global.mjs", "hooks"}]}
  end

  defmodule Widgets do
    def blocks, do: %{}
    def assets, do: %{css: [], hooks: [{"priv/static/widget.mjs", "widgetHooks"}]}
  end

  test "preserves registration and ordered, owner-qualified assets" do
    assert {:ok, %{registry: %{}, assets: []}} = Collection.compose([])

    assert {:ok, %{registry: registry, assets: assets}} =
             Collection.compose([BlockView.builtins(), Widgets, BlockView.Layouts, Cards])

    assert registry ==
             Map.merge(BlockView.builtins(), BlockView.Layouts.blocks())
             |> Map.merge(Cards.blocks())

    assert Registry.fetch(registry, "card") == {:ok, BlockView.Blocks.Text}
    assert assets == [{Widgets, Widgets.assets()}, {Cards, Cards.assets()}]
  end

  test "rejects collisions in either order even if both blocks are valid" do
    other = %{"card" => BlockView.Blocks.Image}

    for entries <- [[Cards, other], [other, Cards]] do
      assert Collection.compose(entries) == {:error, {:duplicate_type, "card"}}
    end
  end

  test "checks callbacks, file references and registered blocks" do
    for invalid <- [Unknown, List, BadBlocks, 42] do
      assert Collection.compose([invalid]) == {:error, {:invalid_collection, invalid}}
    end

    for invalid <- [BadAssets, AbsoluteAssets] do
      assert Collection.compose([invalid]) == {:error, {:invalid_assets, invalid}}
    end

    assert Collection.compose([%{"broken" => List}]) == {:error, {:invalid_block, "broken"}}
  end
end
