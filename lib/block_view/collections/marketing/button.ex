defmodule BlockView.Collections.Marketing.Button do
  @moduledoc "An HTTPS link styled as a button."
  use Phoenix.Component
  @behaviour BlockView.Block
  alias BlockView.Collections.Marketing.Action
  alias BlockView.Collections.Writing.Fields

  def metadata, do: %{label: "Button"}

  def defaults,
    do: %{"label" => "Learn more", "url" => "", "style" => "solid", "alignment" => "left"}

  def settings, do: [Fields.choice("style", ~w(solid outline)), Fields.alignment()]
  def validate(attrs), do: Fields.validate(attrs, defaults(), settings())

  def render(assigns) do
    assigns = assign(assigns, :attrs, assigns.block["attrs"])

    ~H"""
    <div id={@id} class="bv-button" data-style={@attrs["style"]} data-alignment={@attrs["alignment"]}>
      <Action.fields :if={@editing} attrs={@attrs} />
      <Action.link_button :if={!@editing} attrs={@attrs} />
    </div>
    """
  end
end
