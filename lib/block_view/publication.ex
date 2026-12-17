defmodule BlockView.Publication do
  @moduledoc """
  Components for published content. Custom container renderers can use
  `children/1` to place slots while retaining the reader's presentation.
  """
  use Phoenix.Component

  alias BlockView.Slots

  @doc false
  attr :publication, :map, required: true
  attr :block, :map, required: true
  attr :top_level, :boolean, default: false

  def block(assigns) do
    publication = assigns.publication
    block = assigns.block
    type = block["type"]
    class = publication.classes[type]
    class = if is_binary(class) and String.trim(class) != "", do: class

    cond do
      assigns.top_level and publication.mode == :margin ->
        assigns = assign(assigns, :class, class)

        ~H"""
        <div
          class={if @class, do: "bv-block " <> @class, else: "bv-block"}
          data-block-id={@block["id"]}
          data-block-type={@block["type"]}
        >
          <div class="bv-content">
            {render_block(assigns)}
          </div>
        </div>
        """

      class ->
        assigns = assign(assigns, :class, class)

        ~H"""
        <div class={@class}>
          {render_block(assigns)}
        </div>
        """

      true ->
        render_block(assigns)
    end
  end

  defp render_block(%{publication: publication, block: block} = assigns) do
    type = block["type"]

    case Map.fetch(publication.registry, type) do
      {:ok, module} ->
        renderer = Map.get(publication.renderers, type, module)

        assigns
        |> assign(
          id: "#{publication.editor_id}-content-#{block["id"]}",
          registry: publication.registry,
          editor_id: publication.editor_id,
          media_urls: publication.media_urls,
          editing: false
        )
        |> renderer.render()

      :error ->
        ~H"""
        <p class="bv-unavailable">Unavailable block</p>
        """
    end
  end

  @doc """
  Render a declared slot's children in order. An absent slot renders nothing.
  The original block module supplies the slot names, even for custom renderers.

      <BlockView.Publication.children publication={@publication} block={@block} name="content" />
  """
  attr :publication, :map, required: true
  attr :block, :map, required: true
  attr :name, :string, required: true

  def children(assigns) do
    type = assigns.block["type"]

    defs =
      case assigns.publication do
        %{slot_defs: %{^type => cached}} -> cached
        %{slot_defs: _} -> %{}
        _ -> Slots.definitions(Map.fetch!(assigns.publication.registry, type))
      end

    name = assigns.name

    unless Map.has_key?(defs, name) do
      raise ArgumentError,
            "Undeclared slot #{inspect(name)} for block type #{inspect(type)}"
    end

    children =
      case assigns.block do
        %{"slots" => %{^name => list}} when is_list(list) -> list
        _ -> []
      end

    assigns = assign(assigns, :children, children)

    ~H"""
    <.block
      :for={child <- @children}
      :key={child["id"]}
      publication={@publication}
      block={child}
    />
    """
  end
end
