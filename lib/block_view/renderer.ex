defmodule BlockView.Renderer do
  @moduledoc false
  use Phoenix.Component

  alias BlockView.{Publication, PublicationTheme}

  def render(assigns) do
    resolved =
      assigns
      |> Map.take([:theme, :margin, :headless, :classes, :renderers])
      |> PublicationTheme.resolve!(assigns.registry)

    {slot_defs, sorted_slots} = build_slot_maps(assigns.registry)

    trimmed_classes =
      for {type, class} <- resolved.classes,
          is_binary(class) and String.trim(class) != "",
          into: %{},
          do: {type, class}

    publication =
      resolved
      |> Map.merge(%{
        classes: trimmed_classes,
        registry: assigns.registry,
        editor_id: assigns.id,
        media_urls: assigns[:media_urls] || %{},
        slot_defs: slot_defs,
        sorted_slots: sorted_slots
      })

    assigns = assign(assigns, :publication, publication)

    ~H"""
    <div id={@id} {reader_attributes(@publication)}>
      <%= if @publication.mode == :margin do %>
        <div class="bv-list">
          <.blocks blocks={@document["blocks"]} publication={@publication} />
        </div>
      <% else %>
        <.blocks blocks={@document["blocks"]} publication={@publication} />
      <% end %>
    </div>
    """
  end

  defp build_slot_maps(registry) do
    Enum.reduce(registry, {%{}, %{}}, fn {type, module}, {defs_acc, sorted_acc} ->
      defs = BlockView.Slots.definitions(module)

      if map_size(defs) == 0 do
        {defs_acc, sorted_acc}
      else
        sorted = if map_size(defs) == 1, do: :maps.to_list(defs), else: Enum.sort(defs)
        {Map.put(defs_acc, type, defs), Map.put(sorted_acc, type, sorted)}
      end
    end)
  end

  defp reader_attributes(publication) do
    attrs = mode_attributes(publication)

    case String.trim(publication.root_class || "") do
      "" -> attrs
      class -> Keyword.put(attrs, :class, class)
    end
  end

  defp mode_attributes(%{mode: :headless}), do: ["data-bv-reader": "headless"]

  defp mode_attributes(publication) do
    [
      "data-block-view": true,
      "data-bv": publication.mode == :margin,
      "data-bv-theme": publication.base,
      "data-editing": "false"
    ]
  end

  defp blocks(assigns) do
    ~H"""
    <Publication.block
      :for={block <- @blocks}
      :key={block["id"]}
      block={block}
      publication={@publication}
      top_level={true}
    />
    """
  end

  def block(assigns) do
    case Map.fetch(assigns.registry, assigns.block["type"]) do
      {:ok, module} ->
        assigns
        |> assign(:id, "#{assigns.editor_id}-content-#{assigns.block["id"]}")
        |> module.render()

      :error ->
        ~H"""
        <p class="bv-unavailable">Unavailable block</p>
        """
    end
  end
end
