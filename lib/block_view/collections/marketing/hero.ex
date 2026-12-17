defmodule BlockView.Collections.Marketing.Hero do
  @moduledoc "A headline, introduction and optional link."
  use Phoenix.Component
  @behaviour BlockView.Block
  alias BlockView.Collections.Marketing.Action
  alias BlockView.Collections.Writing.Fields

  def metadata, do: %{label: "Hero"}

  def defaults,
    do: %{
      "title" => "",
      "content" => "",
      "label" => "",
      "url" => "",
      "alignment" => "center",
      "level" => "h2"
    }

  def settings, do: [Fields.alignment(), Fields.choice("level", ~w(h1 h2 h3))]
  def validate(attrs), do: Fields.validate(attrs, defaults(), settings())

  def render(assigns) do
    assigns = assign(assigns, :attrs, assigns.block["attrs"])

    ~H"""
    <div :if={@editing} id={@id}>
      <Fields.field attrs={@attrs} field="title" label="Headline" />
      <Fields.field attrs={@attrs} field="content" label="Introduction" rows={4} />
      <Action.fields attrs={@attrs} />
    </div>
    <div :if={!@editing} id={@id} class="bv-hero" data-alignment={@attrs["alignment"]}>
      <.dynamic_tag
        :if={@attrs["title"] != ""}
        tag_name={if @attrs["level"] in ~w(h1 h3), do: @attrs["level"], else: "h2"}
      >
        {@attrs["title"]}
      </.dynamic_tag>
      <p :if={@attrs["content"] != ""}>{@attrs["content"]}</p>
      <Action.link_button attrs={@attrs} />
    </div>
    """
  end
end
