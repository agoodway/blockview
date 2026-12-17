defmodule BlockView.Blocks.Heading do
  @moduledoc "A plain text heading with configurable level and alignment."
  use Phoenix.Component
  @behaviour BlockView.Block

  @levels ~w(h1 h2 h3 h4 h5 h6)
  @alignments ~w(left center right)

  def metadata, do: %{label: "Heading"}
  def defaults, do: %{"content" => "", "level" => "h2", "alignment" => "left"}

  def settings do
    [
      %{key: "level", label: "Level", options: Enum.map(@levels, &{String.upcase(&1), &1})},
      %{
        key: "alignment",
        label: "Alignment",
        options: Enum.map(@alignments, &{String.capitalize(&1), &1})
      }
    ]
  end

  def validate(attrs) when is_map(attrs) do
    cond do
      attrs["level"] not in @levels ->
        {:error, %{"level" => "Choose H1 through H6"}}

      attrs["alignment"] not in @alignments ->
        {:error, %{"alignment" => "Choose an alignment"}}

      not is_binary(attrs["content"]) or not String.valid?(attrs["content"]) ->
        {:error, %{"content" => "Expected text"}}

      map_size(attrs) != 3 ->
        {:error, %{"attrs" => "Unexpected heading attribute"}}

      true ->
        {:ok, attrs}
    end
  end

  def validate(_), do: {:error, %{"attrs" => "Expected heading attributes"}}

  defp heading_tag(level) when level in @levels, do: level
  defp heading_tag(_), do: "h2"

  def render(assigns) do
    assigns = assign(assigns, :attrs, assigns.block["attrs"])

    ~H"""
    <%= if @editing do %>
      <label for={@id}>Heading</label>
      <input id={@id} type="text" name="attrs[content]" value={@attrs["content"]} />
    <% else %>
      <.dynamic_tag
        tag_name={heading_tag(@attrs["level"])}
        id={@id}
        class="bv-heading"
        data-alignment={@attrs["alignment"]}
        phx-no-format
      >{@attrs["content"]}</.dynamic_tag>
    <% end %>
    """
  end
end
