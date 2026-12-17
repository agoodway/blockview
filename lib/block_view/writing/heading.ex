defmodule BlockView.Writing.Heading do
  @moduledoc "Opt-in heading with inline marks."
  use Phoenix.Component
  @behaviour BlockView.Block
  alias BlockView.{Blocks.Heading, Writing}

  defdelegate metadata(), to: Heading
  defdelegate defaults(), to: Heading
  defdelegate settings(), to: Heading
  def validate(attrs), do: Writing.validate(Heading, attrs)

  def render(%{editing: true} = assigns), do: Writing.field(assign(assigns, :module, Heading))

  def render(assigns) do
    attrs = assigns.block["attrs"]
    level = if attrs["level"] in ~w(h1 h2 h3 h4 h5 h6), do: attrs["level"], else: "h2"

    assigns = assign(assigns, level: level, attrs: attrs)

    ~H"""
    <.dynamic_tag
      tag_name={@level}
      id={@id}
      class="bv-heading"
      data-alignment={@attrs["alignment"]}
      phx-no-format
    ><Writing.inline content={@attrs["content"]} /></.dynamic_tag>
    """
  end
end
