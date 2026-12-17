defmodule BlockView.Collections.Marketing.Pricing do
  @moduledoc "A plan with a display price, features and an optional link."
  use Phoenix.Component
  @behaviour BlockView.Block
  alias BlockView.Collections.Marketing.Action
  alias BlockView.Collections.Writing.Fields

  def metadata, do: %{label: "Pricing"}

  def defaults,
    do: %{
      "plan" => "",
      "price" => "",
      "period" => "",
      "features" => "",
      "label" => "",
      "url" => "",
      "style" => "standard"
    }

  def settings, do: [Fields.choice("style", ~w(standard featured))]
  def validate(attrs), do: Fields.validate(attrs, defaults(), settings())

  def render(assigns) do
    assigns = assign(assigns, :attrs, assigns.block["attrs"])

    ~H"""
    <div :if={@editing} id={@id}>
      <Fields.field attrs={@attrs} field="plan" label="Plan name" />
      <Fields.field attrs={@attrs} field="price" label="Price including currency" />
      <Fields.field attrs={@attrs} field="period" label="Billing period" />
      <Fields.field attrs={@attrs} field="features" label="Features (one per line)" rows={5} />
      <Action.fields attrs={@attrs} />
    </div>
    <article :if={!@editing} id={@id} class="bv-pricing" data-style={@attrs["style"]}>
      <span :if={@attrs["style"] == "featured"}>Featured</span>
      <h2 :if={@attrs["plan"] != ""}>{@attrs["plan"]}</h2>
      <p><strong>{@attrs["price"]}</strong> {@attrs["period"]}</p>
      <ul :if={@attrs["features"] != ""}>
        <li :for={feature <- Fields.lines(@attrs["features"])}>{feature}</li>
      </ul>
      <Action.link_button attrs={@attrs} />
    </article>
    """
  end
end
