defmodule BlockView.EditorView do
  @moduledoc false
  use Phoenix.Component
  alias BlockView.{Controls, Renderer, Slots, Toolbar}
  alias BlockView.Margin.Controls, as: Margin
  alias Phoenix.LiveView.JS

  def render(assigns) do
    margin = assigns.margin && !assigns.headless
    editing = assigns.editor.mode == :edit
    media = if !assigns.headless && editing, do: assigns.media
    builtin = !assigns.headless && assigns.toolbar == []
    entry = builtin && is_nil(assigns.show_toolbar) && !editing
    default_toolbar = builtin && !entry && assigns.show_toolbar != false
    registry = assigns.editor.registry
    type_meta = build_type_meta(registry)
    tree = Enum.any?(type_meta, fn {_, meta} -> meta.container end)
    selected_ids = Map.get(assigns.editor, :selected_ids, [])

    has_extra_selected =
      case selected_ids do
        [] -> false
        [only] -> only != assigns.editor.selected_id
        _ -> true
      end

    slot_cache =
      if editing && (tree || margin || assigns.sortable) do
        build_slot_cache(
          registry,
          type_meta,
          tree && (assigns.sortable || margin),
          !assigns.headless
        )
      else
        %{}
      end

    classic_js =
      if editing && !assigns.headless && !margin do
        focus_after =
          if default_toolbar,
            do: "#bv-add-#{assigns.editor.id}",
            else: "##{assigns.editor.id}-list"

        %{
          toggle_more: encode_js(JS.toggle_attribute({"aria-expanded", "true", "false"})),
          delete: encode_js(JS.push("block_view:delete") |> JS.focus(to: focus_after))
        }
      end

    assigns =
      assigns
      |> assign(:entry, entry)
      |> assign(
        :catalog,
        if(margin && editing,
          do: BlockView.Writing.catalog(assigns.editor),
          else: []
        )
      )
      |> assign(:ui, %{
        media: media,
        media_urls: assigns.media_urls,
        margin: margin,
        headless: assigns.headless,
        row_actions: assigns.row_actions,
        settings: assigns.settings,
        menu: assigns.menu,
        default_toolbar: default_toolbar,
        selected: if(has_extra_selected, do: MapSet.new(selected_ids), else: nil),
        has_extra_selected: has_extra_selected,
        tree: tree,
        type_meta: type_meta,
        slot_cache: slot_cache,
        classic_js: classic_js
      })
      |> assign(:editing, editing)
      |> assign(:blocks, assigns.editor.document["blocks"])

    ~H"""
    <section
      id={@editor.id}
      data-block-view
      data-bv={@ui.margin}
      data-bv-clipboard={@ui.margin && !is_nil(@editor.clipboard)}
      data-bv-range={@ui.margin && length(@editor.selected_ids) > 1}
      data-writing-catalog={if @ui.margin && @editing, do: JSON.encode!(@catalog)}
      data-editing={to_string(@editing)}
      data-bv-theme={unless @headless, do: @theme}
      data-bv-headless={@headless}
      phx-hook={@root_hook || if(@ui.margin, do: "BlockViewMargin")}
      aria-label={@label}
    >
      <Toolbar.entry :if={@entry} editor={@editor} />
      <%= if @show_toolbar != false && @toolbar != [] do %>
        {render_slot(@toolbar, %{editor: @editor, editing: @editing})}
      <% else %>
        <Toolbar.toolbar
          :if={@ui.default_toolbar}
          editor={@editor}
          editing={@editing}
          margin={@ui.margin}
          on_toggle_theme={@on_toggle_theme}
        />
      <% end %>
      <%= if @ui.margin && @editing do %>
        <div
          :if={@show_toolbar == false && @toolbar == []}
          hidden
          id={"bv-shortcuts-#{@editor.id}"}
          {BlockView.HistoryControls.shortcut_attributes(@editor)}
        />
        <template data-writing-icons>
          <span
            :for={entry <- @catalog}
            data-type={entry.type}
          >
            <Margin.preview_icon entry={entry} />
          </span>
        </template>
        <Margin.actions :if={@row_actions == []} editor={@editor} />
        <Margin.picker
          :if={@editor.panel in [:menu, :menu_before] && @menu == []}
          editor={@editor}
          catalog={@catalog}
          upload={@ui.media && @ui.default_toolbar}
        />
      <% end %>
      <Toolbar.menu
        :if={
          @editing && @editor.panel == :menu && is_nil(@editor.selected_id) &&
            ((!@headless && !@ui.margin) || @menu != [])
        }
        editor={@editor}
        menu={@menu}
        upload={@ui.media && @ui.default_toolbar}
      />
      <.live_component
        :if={@ui.media}
        module={BlockView.Media.Picker}
        id={"bv-media-" <> @editor.id}
        editor={@editor}
        media={@ui.media}
      />
      <div :if={@editor.errors != %{}} role="alert" class="bv-error">
        <p :for={{field, reason} <- @editor.errors}>{field} — {reason}</p>
      </div>
      <p
        :if={@show_toolbar != false && !@headless && @blocks == [] && (@editing || @toolbar != [])}
        class="bv-empty"
      >
        {if @editing, do: "Choose Add block to see what you can insert.", else: "No blocks yet."}
      </p>
      <.list
        ui={@ui}
        id={"#{@editor.id}-list"}
        editor={@editor}
        editing={@editing}
        sortable={@sortable}
        blocks={@blocks}
        parent_id={nil}
        depth={1}
        parent_type={nil}
        rule={:any}
        name={nil}
      />
    </section>
    """
  end

  def list(assigns) do
    ui = assigns.ui
    tree = Map.get_lazy(ui, :tree, fn -> Slots.enabled?(assigns.editor.registry) end)

    allowed_json =
      if tree && (assigns.sortable || ui.margin) do
        if assigns.editing && assigns.depth <= BlockView.Document.max_depth() do
          case Map.get(Map.get(ui, :slot_cache, %{}), {assigns.parent_type, assigns.rule}) do
            %{allowed_json: json} when is_binary(json) ->
              json

            _ ->
              Slots.types(assigns.editor.registry, assigns.parent_type, assigns.rule)
              |> JSON.encode!()
          end
        else
          "[]"
        end
      end

    assigns =
      assigns
      |> assign(:count, length(assigns.blocks))
      |> assign(:allowed_json, allowed_json)
      |> assign(:tree, tree)

    assigns = assign(assigns, :rows, rows(assigns))

    ~H"""
    <div
      class="bv-list"
      tabindex="-1"
      id={@id}
      data-parent-id={@parent_id}
      data-allowed-types={@allowed_json}
      data-slot={@name}
      data-editor-id={@editor.id}
      data-editing={to_string(@editing)}
      phx-hook={if @sortable, do: if(@tree, do: "BlockViewTreeSortable", else: "BlockViewSortable")}
    >
      <.row
        :for={{block, index, editor, list} <- @rows}
        :key={block["id"]}
        editor={editor}
        editing={list.editing}
        sortable={list.sortable}
        block={block}
        tree={list.tree}
        depth={list.depth}
        selected={list.editing && editor.selected_id == block["id"]}
        position={index + 1}
        count={list.count}
        ui={list.ui}
        headless={list.ui.headless}
        row_actions={list.ui.row_actions}
        settings_slot={list.ui.settings}
        menu={list.ui.menu}
        default_toolbar={list.ui.default_toolbar}
      />
    </div>
    """
  end

  defp rows(assigns) do
    %{editor: editor, ui: ui} = assigns
    list = Map.take(assigns, [:ui, :tree, :depth, :editing, :sortable, :count])
    inactive = Map.take(editor, [:id, :registry, :selected_id, :panel])
    type_meta = Map.get(ui, :type_meta)
    has_row_actions = ui.row_actions != []

    Enum.with_index(assigns.blocks, fn block, index ->
      block_type = block["type"]

      container? =
        case type_meta do
          %{^block_type => meta} -> meta.container
          _ -> Slots.definitions(editor.registry[block_type]) != %{}
        end

      context =
        if block["id"] == editor.selected_id or has_row_actions or container?,
          do: editor,
          else: inactive

      {block, index, context, list}
    end)
  end

  defp row(assigns) do
    type = assigns.block["type"]

    meta =
      case assigns.ui do
        %{type_meta: %{^type => m}} -> m
        _ -> block_type_meta(Map.fetch!(assigns.editor.registry, type))
      end

    in_selected =
      assigns.selected or
        (assigns.ui.has_extra_selected and
           MapSet.member?(assigns.ui.selected, assigns.block["id"]))

    assigns =
      assigns
      |> assign(:container, meta.container)
      |> assign(:label, meta.label)
      |> assign(:downcase_label, meta.downcase_label)
      |> assign(:settings, meta.settings)
      |> assign(:in_selected, in_selected)
      |> assign(:row_id, "#{assigns.editor.id}-row-#{assigns.block["id"]}")

    ~H"""
    <article
      id={@row_id}
      class="bv-block"
      data-block-id={@block["id"]}
      data-block-type={@block["type"]}
      data-selected={to_string(@in_selected)}
      aria-label={if @editing, do: "#{@label}, block #{@position} of #{@count}"}
      aria-current={if @selected, do: "true"}
    >
      <%= if @editing && @row_actions != [] do %>
        {render_slot(@row_actions, %{
          editor: @editor,
          block: @block,
          label: @label,
          selected: @selected,
          first: @position == 1,
          last: @position == @count,
          sortable: @sortable,
          settings: @settings
        })}
      <% else %>
        <Margin.gutter
          :if={@editing && @ui.margin}
          editor={@editor}
          block={@block}
          label={@label}
          settings={@settings}
          sortable={@sortable}
        />
        <Margin.strip
          :if={@ui.margin && @selected && !@editor.panel}
          label={@label}
          settings={@settings}
        />
        <div
          :if={@editing && !@headless && !@ui.margin}
          class="bv-actions"
          role="group"
          aria-label={@label <> " actions"}
        >
          <span :if={@sortable} data-block-handle aria-hidden="true" title="Drag to move">⠿</span>
          <button
            type="button"
            phx-value-editor_id={@editor.id}
            phx-value-id={@block["id"]}
            phx-click="block_view:select"
          >
            Edit {@downcase_label}
          </button>
          <button
            type="button"
            id={"#{@editor.id}-more-#{@block["id"]}"}
            class="bv-more"
            aria-expanded="false"
            aria-controls={"#{@editor.id}-actions-#{@block["id"]}"}
            phx-click={@ui.classic_js.toggle_more}
          >More</button>
          <div class="bv-secondary" id={"#{@editor.id}-actions-#{@block["id"]}"}>
            <button
              type="button"
              phx-value-editor_id={@editor.id}
              phx-value-id={@block["id"]}
              phx-value-direction="up"
              data-bv-move="up"
              disabled={@position == 1}
              phx-click="block_view:move"
            >
              Move up
            </button>
            <button
              type="button"
              phx-value-editor_id={@editor.id}
              phx-value-id={@block["id"]}
              phx-value-direction="down"
              data-bv-move="down"
              disabled={@position == @count}
              phx-click="block_view:move"
            >
              Move down
            </button>
            <button
              :if={@settings != []}
              type="button"
              id={"#{@editor.id}-open-settings-#{@block["id"]}"}
              aria-expanded={to_string(@selected and @editor.panel == :settings)}
              aria-controls={
                if @selected and @editor.panel == :settings,
                  do: "#{@editor.id}-settings-#{@block["id"]}"
              }
              phx-value-editor_id={@editor.id}
              phx-value-id={@block["id"]}
              phx-click={
                if @selected and @editor.panel == :settings,
                  do: "block_view:close",
                  else: "block_view:settings"
              }
            >
              Settings
            </button>
            <button
              type="button"
              id={"#{@editor.id}-open-menu-#{@block["id"]}"}
              aria-expanded={to_string(@selected and @editor.panel == :menu)}
              aria-controls={
                if @selected and @editor.panel == :menu, do: "#{@editor.id}-menu-#{@block["id"]}"
              }
              phx-value-editor_id={@editor.id}
              phx-value-id={@block["id"]}
              phx-click={
                if @selected and @editor.panel == :menu,
                  do: "block_view:close",
                  else: "block_view:menu"
              }
            >
              Insert after
            </button>
            <button
              type="button"
              phx-value-editor_id={@editor.id}
              phx-value-id={@block["id"]}
              phx-click="block_view:duplicate"
            >
              Duplicate
            </button>
            <button
              type="button"
              class="bv-danger"
              phx-value-editor_id={@editor.id}
              phx-value-id={@block["id"]}
              phx-click={@ui.classic_js.delete}
            >
              Delete
            </button>
          </div>
        </div>
      <% end %>
      <dialog
        :if={@ui.margin && @tree && @selected && @row_actions == []}
        class="bv-move-panel bv-overlay"
        aria-label="Move block"
        phx-mounted={JS.ignore_attributes(["open"])}
      >
        <header>
          <h3>Move block</h3><button type="button" data-dismiss aria-label="Close"><Margin.icon name="close" /></button>
        </header>
        <BlockView.Layouts.Controls.move editor={@editor} block={@block} indexed={true} />
        <p>No other destinations available.</p>
      </dialog>
      <BlockView.Layouts.Controls.move
        :if={@tree && @selected && !@headless && (!@ui.margin || @row_actions != [])}
        editor={@editor}
        block={@block}
      />
      <div :if={!@container} class="bv-content">
        <form
          :if={@selected}
          id={"#{@editor.id}-form#{if Map.get(@editor, :revision, 0) > 0, do: @editor.revision}-#{@block["id"]}"}
          phx-change="block_view:update"
          phx-no-unused-field
          phx-submit="block_view:update"
          phx-value-id={@block["id"]}
          aria-label={@label <> " content"}
          tabindex="-1"
          phx-mounted={if is_nil(@editor.panel), do: focus_first_field_or_form()}
        >
          <input type="hidden" name="editor_id" value={@editor.id} />
          <Renderer.block
            editor_id={@editor.id}
            block={@block}
            registry={@editor.registry}
            media={@ui.media}
            media_urls={@ui.media_urls}
            margin={@ui.margin}
            editing={true}
          />
        </form>
        <Renderer.block
          :if={!@selected}
          editor_id={@editor.id}
          block={@block}
          registry={@editor.registry}
          media={@ui.media}
          media_urls={@ui.media_urls}
          editing={false}
        />
      </div>
      <div :if={@container} class="bv-content">
        <Renderer.block
          ui={@ui}
          editor={@editor}
          depth={@depth}
          sortable={@sortable}
          editor_id={@editor.id}
          block={@block}
          registry={@editor.registry}
          media={@ui.media}
          media_urls={@ui.media_urls}
          editing={false}
        />
      </div>
      <Margin.inspector
        :if={@ui.margin && @selected && @editor.panel == :settings && @settings_slot == []}
        editor={@editor}
        block={@block}
        label={@label}
        settings={@settings}
      />
      <Controls.settings
        :if={
          @selected && @editor.panel == :settings &&
            ((!@headless && !@ui.margin) || @settings_slot != [])
        }
        editor={@editor}
        settings_slot={@settings_slot}
        editor_id={@editor.id}
        block={@block}
        settings={@settings}
      />
      <Toolbar.menu
        :if={
          @selected && @editor.panel in [:menu, :menu_before] &&
            ((!@headless && !@ui.margin) || @menu != [])
        }
        editor={@editor}
        menu={@menu}
        upload={@ui.media && @ui.default_toolbar}
      />
    </article>
    """
  end

  defp focus_first_field_or_form do
    JS.focus_first() |> JS.focus(to: {:closest, "form:not(:focus-within)"})
  end

  defp encode_js(%JS{ops: ops}) do
    Phoenix.json_library().encode!(ops)
  end

  defp build_type_meta(registry) do
    Map.new(registry, fn {type, module} -> {type, block_type_meta(module)} end)
  end

  defp block_type_meta(module) do
    defs = Slots.definitions(module)
    label = module.metadata().label

    settings =
      if function_exported?(module, :settings, 0), do: module.settings(), else: []

    %{
      module: module,
      label: label,
      downcase_label: String.downcase(label),
      container: map_size(defs) > 0,
      sorted_slots: if(map_size(defs) <= 1, do: :maps.to_list(defs), else: Enum.sort(defs)),
      settings: settings
    }
  end

  defp build_slot_cache(registry, type_meta, include_allowed_json?, include_add_options?) do
    pairs =
      [{nil, :any}] ++
        for {parent_type, %{container: true, sorted_slots: slots}} <- type_meta,
            {_slot_name, rule} <- slots do
          {parent_type, rule}
        end

    pairs
    |> Enum.uniq()
    |> Map.new(fn {parent_type, rule} = key ->
      allowed = Slots.types(registry, parent_type, rule)

      entry = %{}

      entry =
        if include_allowed_json? do
          Map.put(entry, :allowed_json, JSON.encode!(allowed))
        else
          entry
        end

      entry =
        if include_add_options? and not is_nil(parent_type) do
          options =
            allowed
            |> Enum.map(fn type -> {type_meta[type].label, type} end)
            |> Enum.sort()

          Map.put(entry, :add_options_html, render_options_html(options))
        else
          entry
        end

      {key, entry}
    end)
  end

  defp render_options_html([]), do: nil

  defp render_options_html(options) do
    options
    |> Enum.map(fn {label, type} ->
      [
        ~s(<option value="),
        Phoenix.HTML.Engine.html_escape(type),
        ~s(">),
        Phoenix.HTML.Engine.html_escape(label),
        "</option>"
      ]
    end)
    |> IO.iodata_to_binary()
    |> Phoenix.HTML.raw()
  end
end
