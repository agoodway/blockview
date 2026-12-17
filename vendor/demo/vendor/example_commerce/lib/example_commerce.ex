defmodule ExampleCommerce do
  @behaviour BlockView.Collection

  @impl true
  def blocks, do: %{"pricing_card" => ExampleCommerce.PricingCard}

  @impl true
  def assets, do: %{css: ["priv/static/card.css"], hooks: [{"priv/static/card.mjs", "cardHooks"}]}
end
