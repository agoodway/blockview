defmodule ExampleCommerceTest do
  use ExUnit.Case, async: true
  alias BlockView.{Collection, Document, Operations}
  alias ExampleCommerce.PricingCard

  test "the collection supplies a usable card and local assets" do
    assert {:ok, %{registry: registry, assets: [{ExampleCommerce, assets}]}} =
             Collection.compose([BlockView.builtins(), ExampleCommerce])

    assert registry["pricing_card"] == PricingCard

    assert assets.css == ["priv/static/card.css"]
    assert assets.hooks == [{"priv/static/card.mjs", "cardHooks"}]

    for path <- assets.css ++ Enum.map(assets.hooks, &elem(&1, 0)) do
      assert File.regular?(path)
    end

    assert {:ok, doc} =
             Operations.apply(Document.empty(), {:insert, "pricing_card", nil}, registry)

    html =
      BlockView.render(%{
        id: "reader",
        registry: registry,
        document: doc,
        margin: true,
        theme: "light",
        __changed__: nil
      })
      |> Phoenix.HTML.Safe.to_iodata()
      |> IO.iodata_to_binary()

    assert html =~ "Professional"
    assert html =~ "$29"
    assert html =~ "ExampleCommerceCard"
  end

  test "invalid colors fail validation" do
    assert {:error, %{"accent" => _}} =
             PricingCard.validate(Map.put(PricingCard.defaults(), "accent", "red"))
  end

  test "legacy prices upgrade without overwriting ambiguous values" do
    migrate = PricingCard.migrations()[1]

    assert migrate.(%{"amount" => 29, "title" => "Pro"}) ==
             {:ok, %{"price" => 29, "title" => "Pro"}}

    assert {:error, _} = migrate.(%{"amount" => 29, "price" => 39})
    assert {:error, _} = migrate.(%{"title" => "Pro"})
  end
end
