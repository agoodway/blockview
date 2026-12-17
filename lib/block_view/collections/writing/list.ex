defmodule BlockView.Collections.Writing.List do
  @moduledoc "One item per line, displayed as bullets or numbers."
  use Phoenix.Component
  @behaviour BlockView.Block
  alias BlockView.Collections.Writing.Fields

  def metadata, do: %{label: "List"}
  def defaults, do: %{"items" => "", "style" => "bulleted"}
  def settings, do: [Fields.choice("style", ~w(bulleted numbered))]
  def validate(attrs), do: Fields.validate(attrs, defaults(), settings())

  def render(assigns) do
    assigns = assign(assigns, :attrs, assigns.block["attrs"])

    ~H"""
    <div :if={@editing} id={@id}>
      <Fields.field attrs={@attrs} field="items" label="List items (one per line)" rows={5} />
    </div>
    <.dynamic_tag
      :if={!@editing}
      id={@id}
      tag_name={if @attrs["style"] == "numbered", do: "ol", else: "ul"}
      class="bv-writing-list"
    >
      <li :for={item <- Fields.lines(@attrs["items"])}>{item}</li>
    </.dynamic_tag>
    """
  end
end
