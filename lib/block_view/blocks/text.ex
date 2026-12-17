defmodule BlockView.Blocks.Text do
  @moduledoc "Plain text with preserved line breaks, up to 10,000 characters."
  use Phoenix.Component
  @behaviour BlockView.Block

  def metadata, do: %{label: "Text"}
  def defaults, do: %{"content" => ""}

  def validate(%{"content" => text} = attrs) when is_binary(text) and map_size(attrs) == 1 do
    cond do
      not String.valid?(text) -> {:error, %{"content" => "Expected text"}}
      String.length(text) > 10_000 -> {:error, %{"content" => "Use at most 10,000 characters"}}
      true -> {:ok, attrs}
    end
  end

  def validate(_), do: {:error, %{"content" => "Expected text"}}

  def render(assigns) do
    ~H"""
    <%= if @editing do %>
      <label for={@id}>Text</label>
      <textarea id={@id} name="attrs[content]" rows="5">{Phoenix.HTML.Form.normalize_value("textarea", @block["attrs"]["content"])}</textarea>
    <% else %>
      <p id={@id} class="bv-text">{@block["attrs"]["content"]}</p>
    <% end %>
    """
  end
end
