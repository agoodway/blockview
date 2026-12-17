defmodule BlockView.Collections.Interactive.Embed do
  @moduledoc """
  An empty allowlist by default. To enable embeds, register a host block:

      defmodule MyApp.Widgets do
        use BlockView.Collections.Interactive.Embed, components: %{"poll" => MyApp.Poll}
      end

  Only the scoped id is passed to the LiveComponent. Handle its events with @myself.
  """
  use Phoenix.Component
  @behaviour BlockView.Block
  alias BlockView.Collections.Interactive

  defmacro __using__(opts) do
    quote do
      use Phoenix.Component
      @behaviour BlockView.Block
      alias BlockView.Collections.Interactive.Embed
      @components unquote(Keyword.fetch!(opts, :components))
      def metadata, do: Embed.metadata()
      def defaults, do: Embed.defaults()
      def validate(attrs), do: Embed.validate(attrs, @components)
      def render(assigns), do: Embed.render(assigns, @components)
    end
  end

  def metadata, do: %{label: "Live component"}
  def defaults, do: %{"component" => ""}

  def validate(attrs), do: validate(attrs, %{})

  def validate(%{"component" => key} = attrs, components) when map_size(attrs) == 1 do
    if key == "" or resolve(components, key) do
      {:ok, attrs}
    else
      {:error, %{"component" => "Choose an available component"}}
    end
  end

  def validate(_, _), do: {:error, %{"attrs" => "Expected a component key"}}

  defp resolve(components, key) when is_binary(key) and key != "" do
    with true <- Interactive.label?(key),
         {:ok, module} when is_atom(module) <- Map.fetch(components, key),
         true <- Code.ensure_loaded?(module),
         true <- function_exported?(module, :__live__, 0),
         %{kind: :component} <- module.__live__() do
      module
    else
      _ -> nil
    end
  end

  defp resolve(_, _), do: nil

  def render(assigns), do: render(assigns, %{})

  def render(assigns, components) do
    key = assigns.block["attrs"]["component"]

    assigns =
      assign(assigns,
        key: key,
        module: resolve(components, key),
        instance: Interactive.instance_id(assigns),
        choices: components |> Map.keys() |> Enum.filter(&resolve(components, &1)) |> Enum.sort()
      )

    ~H"""
    <%= cond do %>
      <% @editing -> %>
        <label for={@id}>Live component</label>
        <select id={@id} name="attrs[component]">
          <option value="">No component</option>
          <option :for={key <- @choices} value={key} selected={key == @key}>{key}</option>
        </select>
      <% @module -> %>
        <div id={@id}><.live_component module={@module} id={@instance} /></div>
      <% true -> %>
        <p id={@id} class="bv-unavailable">Unavailable component</p>
    <% end %>
    """
  end
end
