defmodule BlockView.Layouts.View do
  @moduledoc false
  use Phoenix.Component
  alias BlockView.{EditorView, Publication, Renderer, Slots}

  @ratios Enum.map(20..80, &to_string/1)

  defp split(%{
         "type" => "columns",
         "attrs" => %{"columns" => "2", "ratio" => ratio},
         "slots" => %{"columns" => [_, _]}
       })
       when ratio in @ratios, do: String.to_integer(ratio)

  defp split(_), do: nil

  def render(assigns) do
    type = assigns.block["type"]
    ui = assigns[:ui]
    publication = assigns[:publication]

    definitions =
      cond do
        match?(%{type_meta: %{^type => _}}, ui) ->
          ui.type_meta[type].sorted_slots

        match?(%{sorted_slots: %{^type => _}}, publication) ->
          publication.sorted_slots[type]

        true ->
          defs = Slots.definitions(assigns.registry[type])
          if map_size(defs) <= 1, do: :maps.to_list(defs), else: Enum.sort(defs)
      end

    assigns =
      assigns
      |> assign(:ratio, split(assigns.block))
      |> assign(:publication, publication)
      |> assign(:definitions, definitions)
      |> assign(:depth, assigns[:depth] || 1)
      |> assign(:ui, ui)
      |> assign(:editor, assigns[:editor])
      |> assign(:sortable, assigns[:sortable] || false)

    ~H"""
    <%= if @block["type"] == "section" do %>
      <section id={@id} {layout_attributes(@publication, @block, @ratio)}>
        <.region
          :for={{name, rule} <- @definitions}
          name={name}
          rule={rule}
          parent={@block}
          publication={@publication}
          blocks={get_in(@block, ["slots", name]) || []}
          registry={@registry}
          editor_id={@editor_id}
          ui={@ui}
          editor={@editor}
          depth={@depth + 1}
          sortable={@sortable}
        />
      </section>
    <% else %>
      <div
        id={@id}
        {layout_attributes(@publication, @block, @ratio)}
        aria-hidden={if @block["type"] == "spacer", do: "true"}
      >
        <.region
          :for={{name, rule} <- @definitions}
          name={name}
          rule={rule}
          parent={@block}
          publication={@publication}
          blocks={get_in(@block, ["slots", name]) || []}
          registry={@registry}
          editor_id={@editor_id}
          ui={@ui}
          editor={@editor}
          depth={@depth + 1}
          sortable={@sortable}
        />
        <div
          :if={
            @ratio && @editor && @editor.mode == :edit && @sortable &&
              @editor.selected_id == @block["id"]
          }
          id={"#{@id}-resize"}
          class="bv-resize"
          phx-hook="BlockViewResize"
          role="separator"
          tabindex="0"
          aria-label="First column width"
          aria-orientation="vertical"
          aria-valuemin="20"
          aria-valuemax="80"
          aria-valuenow={@ratio}
          aria-valuetext={"#{@ratio}%"}
        >
          <span aria-hidden="true">↔</span>
        </div>
      </div>
    <% end %>
    """
  end

  defp layout_attributes(%{mode: :headless}, _, _), do: []

  defp layout_attributes(_, block, ratio) do
    attrs = block["attrs"]

    [
      class: "bv-layout",
      "data-layout": block["type"],
      "data-gap": attrs["gap"],
      "data-padding": attrs["padding"],
      "data-width": attrs["width"],
      "data-align": attrs["align"],
      "data-columns": attrs["columns"],
      "data-ratio": ratio,
      style:
        if(ratio,
          do: "--bv-first: #{ratio}fr; --bv-second: #{100 - ratio}fr; --bv-split: #{ratio}%"
        ),
      "data-narrow": attrs["narrow"],
      "data-size": attrs["size"],
      "data-compact": attrs["compact"]
    ]
  end

  defp region(%{editor: nil, publication: %{mode: :headless}} = assigns) do
    ~H"""
    <Publication.children publication={@publication} block={@parent} name={@name} />
    """
  end

  defp region(%{editor: nil, publication: publication} = assigns) when not is_nil(publication) do
    ~H"""
    <div :if={@blocks != []} class="bv-list" data-slot={@name}>
      <Publication.children publication={@publication} block={@parent} name={@name} />
    </div>
    """
  end

  defp region(%{editor: nil} = assigns) do
    ~H"""
    <div :if={@blocks != []} class="bv-list" data-slot={@name}>
      <Renderer.block
        :for={block <- @blocks}
        :key={block["id"]}
        block={block}
        registry={@registry}
        editor_id={@editor_id}
        editing={false}
      />
    </div>
    """
  end

  defp region(assigns) do
    editing = assigns.editor.mode == :edit
    show_add = !assigns.ui.headless && editing && assigns.depth <= BlockView.Document.max_depth()

    cached_options_html =
      if show_add do
        key = {assigns.parent["type"], assigns.rule}

        case assigns.ui do
          %{slot_cache: %{^key => %{add_options_html: html}}} -> {:cached, html}
          _ -> :uncached
        end
      else
        :none
      end

    assigns =
      assigns
      |> assign(:editing, editing)
      |> assign(:cached_options_html, cached_options_html)

    ~H"""
    <%= case @cached_options_html do %>
      <% {:cached, html} -> %>
        <BlockView.Layouts.Controls.add
          editor={@editor}
          parent={@parent}
          name={@name}
          rule={@rule}
          options_html={html}
        />
      <% :uncached -> %>
        <BlockView.Layouts.Controls.add
          editor={@editor}
          parent={@parent}
          name={@name}
          rule={@rule}
        />
      <% :none -> %>
    <% end %>
    <EditorView.list
      ui={@ui}
      id={"#{@editor_id}-slot-#{@name}-#{@parent["id"]}"}
      editor={@editor}
      editing={@editing}
      depth={@depth}
      sortable={@sortable}
      parent_id={@parent["id"]}
      parent_type={@parent["type"]}
      rule={@rule}
      name={@name}
      blocks={@blocks}
    />
    """
  end
end
