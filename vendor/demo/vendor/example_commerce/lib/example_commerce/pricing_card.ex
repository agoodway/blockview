defmodule ExampleCommerce.PricingCard do
  use BlockView.Block
  @behaviour BlockView.Block.Migrations

  block "Pricing card" do
    field(:title, :string, default: "Professional")
    field(:price, :number, min: 0, default: 29)
    field(:accent, {:custom, ExampleCommerce.Color}, default: "#225588")
    setting(:alignment, options: ~w(left center right))
  end

  @impl true
  def metadata do
    Map.merge(super(), %{
      category: "Commerce",
      description: "Show a subscription plan",
      keywords: ["subscription"],
      icon: "pricing",
      thumbnail: "/images/pricing-card.svg"
    })
  end

  @impl true
  def schema_version, do: 2

  @impl true
  def migrations, do: %{1 => &upgrade_price/1}

  defp upgrade_price(%{"amount" => amount} = attrs) when not is_map_key(attrs, "price"),
    do: {:ok, attrs |> Map.delete("amount") |> Map.put("price", amount)}

  defp upgrade_price(%{"price" => _} = attrs) when not is_map_key(attrs, "amount"),
    do: {:ok, attrs}

  defp upgrade_price(_), do: {:error, :invalid_price}

  def display(assigns) do
    ~H"""
    <article
      id={@id}
      class="commerce-card"
      style={"--card-accent: #{@attrs["accent"]}"}
      data-align={@attrs["alignment"]}
      phx-hook="ExampleCommerceCard"
    >
      <h3 :if={@attrs["title"] != ""}>{@attrs["title"]}</h3>
      <p>
        <span><strong data-price>${@attrs["price"]}</strong> per month</span>
        <button type="button" data-copy-price hidden aria-label="Copy price" title="Copy price">
          <svg
            aria-hidden="true"
            width="18"
            height="18"
            viewBox="0 0 24 24"
            fill="none"
            stroke="currentColor"
            stroke-width="1.75"
            stroke-linecap="round"
            stroke-linejoin="round"
          >
            <rect x="8" y="8" width="12" height="13" rx="2" />
            <path d="M15 5a2 2 0 0 0-2-2H5a2 2 0 0 0-2 2v9a2 2 0 0 0 2 2" />
          </svg>
        </button>
      </p>
      <span role="status"></span>
    </article>
    """
  end
end
