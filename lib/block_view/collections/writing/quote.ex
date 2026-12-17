defmodule BlockView.Collections.Writing.Quote do
  @moduledoc "A quotation with optional attribution."
  use Phoenix.Component
  @behaviour BlockView.Block
  alias BlockView.Collections.Writing.Fields

  def metadata, do: %{label: "Quote"}
  def defaults, do: %{"content" => "", "attribution" => "", "alignment" => "left"}
  def settings, do: [Fields.alignment()]
  def validate(attrs), do: Fields.validate(attrs, defaults(), settings())

  def render(assigns) do
    assigns = assign(assigns, :attrs, assigns.block["attrs"])

    ~H"""
    <div :if={@editing} id={@id}>
      <Fields.field attrs={@attrs} field="content" label="Quotation" rows={4} />
      <Fields.field attrs={@attrs} field="attribution" label="Attribution (optional)" />
    </div>
    <figure :if={!@editing} id={@id} class="bv-quote" data-alignment={@attrs["alignment"]}>
      <blockquote>{@attrs["content"]}</blockquote>
      <figcaption :if={@attrs["attribution"] != ""}>{@attrs["attribution"]}</figcaption>
    </figure>
    """
  end
end
