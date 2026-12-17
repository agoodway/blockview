defmodule BlockView.Collections.Writing.Callout do
  @moduledoc "A note with a visible tone label."
  use Phoenix.Component
  @behaviour BlockView.Block
  alias BlockView.Collections.Writing.Fields

  def metadata, do: %{label: "Writing callout"}
  def defaults, do: %{"content" => "", "tone" => "info"}
  def settings, do: [Fields.choice("tone", ~w(info tip warning))]
  def validate(attrs), do: Fields.validate(attrs, defaults(), settings())

  def render(assigns) do
    assigns = assign(assigns, :attrs, assigns.block["attrs"])

    ~H"""
    <aside id={@id} class="bv-writing-callout" data-tone={@attrs["tone"]}>
      <strong>{String.capitalize(@attrs["tone"])}</strong>
      <Fields.field :if={@editing} attrs={@attrs} field="content" label="Callout text" rows={3} />
      <p :if={!@editing}>{@attrs["content"]}</p>
    </aside>
    """
  end
end
