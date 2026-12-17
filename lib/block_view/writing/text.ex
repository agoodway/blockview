defmodule BlockView.Writing.Text do
  @moduledoc "Opt-in paragraph with inline marks."
  use Phoenix.Component
  @behaviour BlockView.Block
  alias BlockView.{Blocks.Text, Writing}

  defdelegate metadata(), to: Text
  defdelegate defaults(), to: Text
  def optional_attributes, do: ["alignment"]

  def validate(%{"alignment" => alignment} = attrs)
      when alignment in ~w(left center right justify) do
    with {:ok, valid} <- Writing.validate(Text, Map.delete(attrs, "alignment")) do
      {:ok, Map.put(valid, "alignment", alignment)}
    end
  end

  def validate(attrs), do: Writing.validate(Text, attrs)

  def render(%{editing: true} = assigns), do: Writing.field(assign(assigns, :module, Text))

  def render(assigns) do
    ~H"""
    <p id={@id} class="bv-text" data-alignment={@block["attrs"]["alignment"]} phx-no-format><Writing.inline content={@block["attrs"]["content"]} /></p>
    """
  end
end
