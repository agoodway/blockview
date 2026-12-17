defmodule DemoWeb.Blocks.Byline do
  use Phoenix.Component
  @behaviour BlockView.Block

  @impl true
  def metadata, do: %{label: "Byline"}

  @impl true
  def defaults, do: %{"name" => "Guest", "role" => "author"}

  @impl true
  def settings do
    [%{key: "role", label: "Credit", options: [{"Author", "author"}, {"Editor", "editor"}]}]
  end

  @impl true
  def validate(%{"name" => name, "role" => role} = attrs)
      when map_size(attrs) == 2 and is_binary(name) and role in ~w(author editor) do
    if String.valid?(name) and String.trim(name) != "" and String.length(name) <= 80,
      do: {:ok, attrs},
      else: {:error, %{"name" => "Enter a name of 1 to 80 characters"}}
  end

  def validate(_), do: {:error, %{"role" => "Expected a name and a valid credit"}}

  @impl true
  def render(assigns) do
    assigns = assign(assigns, :attrs, assigns.block["attrs"])

    ~H"""
    <%= if @editing do %>
      <label for={@id}>Name</label>
      <input id={@id} name="attrs[name]" value={@attrs["name"]} />
    <% else %>
      <p class="byline" id={@id}>
        <span aria-hidden="true">{@attrs["name"]
        |> String.split()
        |> Enum.take(2)
        |> Enum.map_join(&String.first/1)}</span>
        <strong>{@attrs["name"]}</strong>
        <span :if={@attrs["date"]} class="credit-date">· {@attrs["date"]} · {@attrs["minutes"]} min read</span>
        {if !@attrs["date"] || @attrs["role"] != "author", do: String.capitalize(@attrs["role"])}
      </p>
    <% end %>
    """
  end
end

defmodule DemoWeb.Blocks.JournalByline do
  @moduledoc "Publication credit with optional issue metadata."
  @behaviour BlockView.Block
  alias DemoWeb.Blocks.Byline
  defdelegate settings(), to: Byline
  defdelegate metadata(), to: Byline
  defdelegate render(assigns), to: Byline

  def defaults, do: Map.merge(Byline.defaults(), %{"date" => nil, "minutes" => nil})

  def validate(%{"date" => date, "minutes" => minutes} = attrs)
      when (is_nil(date) and is_nil(minutes)) or
             (is_binary(date) and byte_size(date) <= 48 and is_integer(minutes) and
                minutes in 1..999) do
    with {:ok, _} <- Byline.validate(Map.drop(attrs, ~w(date minutes))), do: {:ok, attrs}
  end

  def validate(_), do: {:error, %{"date" => "Invalid publication date or reading time"}}
end
