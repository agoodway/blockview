defmodule BlockView.Toolbar do
  @moduledoc false
  use Phoenix.Component

  alias Phoenix.LiveView.JS
  alias BlockView.{Controls, Document, HistoryControls, Slots, Writing}

  @icons %{
    undo: "M9 5 4 10l5 5M4 10h10a5 5 0 1 1 0 10h-2",
    redo: "m15 5 5 5-5 5M20 10H10a5 5 0 1 0 0 10h2",
    heading: "M5 4v16M19 4v16M5 12h14",
    down: "m6 9 6 6 6-6",
    list: "M8 6h13M8 12h13M8 18h13M3 6h.5M3 12h.5M3 18h.5",
    quote: "M4 4v16M9 6h12M9 12h8M9 18h12",
    block: "M7 3 3 7l4 4M17 3l4 4-4 4M13 3l-2 8M4 14v5a2 2 0 0 0 2 2h12a2 2 0 0 0 2-2v-5",
    strong: "M6 4h7a4 4 0 0 1 0 8H6zm0 8h8a4 4 0 0 1 0 8H6z",
    em: "M10 4h9M5 20h9M14.5 4l-5 16",
    s: "M17 6c-2-4-11-3-11 1 0 2 2 3 4 3.5M16 14c5 5-7 9-11 4M3 12h18",
    code: "m7 7-5 5 5 5M17 7l5 5-5 5M14 4l-4 16",
    u: "M5 4v6a7 7 0 0 0 14 0V4M4 21h16",
    color: "m15 3 6 6-9 9-6-6zM6 12l-3 5 4 4 5-3M3 21h14",
    link: "m10 13 4-4M9 8l3-3a5 5 0 0 1 7 7l-3 3M15 16l-3 3a5 5 0 0 1-7-7l3-3",
    sup: "M3 8l9 12M12 8 3 20M16 6a2.5 2.5 0 1 1 5 0c0 2-5 3-5 6h5",
    sub: "M3 4l9 12M12 4 3 16M16 14a2.5 2.5 0 1 1 5 0c0 2-5 3-5 6h5",
    left: "M3 5h18M3 10h11M3 15h18M3 20h13",
    center: "M3 5h18M7 10h10M3 15h18M6 20h12",
    right: "M3 5h18M10 10h11M3 15h18M8 20h13",
    justify: "M3 5h18M3 10h18M3 15h18M3 20h18",
    add:
      "M12 4H5a2 2 0 0 0-2 2v13a2 2 0 0 0 2 2h13a2 2 0 0 0 2-2v-7M3 18l6-6 4 4 2-2 5 5M8 8h.5M18 2v8M14 6h8",
    search: "M17 10a7 7 0 1 1-14 0 7 7 0 1 1 14 0zm-2 5 6 6",
    sun:
      "M17 12a5 5 0 1 1-10 0 5 5 0 1 1 10 0zM12 1v2M12 21v2M1 12h2M21 12h2M4 4l1.5 1.5M18.5 18.5 20 20M4 20l1.5-1.5M18.5 5.5 20 4",
    moon: "M21 13A9 9 0 0 1 11 3a9 9 0 1 0 10 10Z",
    more: "M4 12h.1M12 12h.1M20 12h.1"
  }

  @marks [
    strong: "Bold",
    em: "Italic",
    s: "Strikethrough",
    code: "Inline code",
    u: "Underline",
    color: "Color and highlight",
    link: "Link",
    sup: "Superscript",
    sub: "Subscript"
  ]

  def entry(assigns) do
    blank = assigns.editor.document["blocks"] == []

    assigns =
      assign(assigns,
        blank: blank,
        start_text: blank && "text" in Slots.insertion_types(assigns.editor)
      )

    ~H"""
    <div class={["bv-entry", @blank && "bv-entry-blank"]}>
      <button
        :if={!@blank || @start_text}
        id={"#{@editor.id}-toggle"}
        class={@start_text && "bv-primary"}
        type="button"
        phx-click="block_view:toggle"
        phx-value-editor_id={@editor.id}
        phx-value-start={if @start_text, do: "text"}
      >{if @start_text, do: "Start writing", else: "Edit"}</button>
      <button
        :if={@blank}
        id={"bv-add-#{@editor.id}"}
        type="button"
        phx-click="block_view:toggle"
        phx-value-editor_id={@editor.id}
        phx-value-start="menu"
      >Add block</button>
    </div>
    """
  end

  def toolbar(assigns) do
    assigns = assign_new(assigns, :show_mode, fn -> true end)
    editor = assigns.editor
    block = Document.find(editor.document, editor.selected_id)
    types = Slots.insertion_types(editor)
    registry = editor.registry
    rich = for {type, mod} <- Writing.blocks(), registry[type] == mod, do: type
    writing = assigns.editing && block["type"] in rich
    start = !assigns.editing && editor.document["blocks"] == []

    inserts =
      for {type, mod} <- BlockView.Collections.Writing.blocks(),
          type in ~w(list checklist quote code) and registry[type] == mod and type in types,
          do: type

    assigns =
      assign(assigns,
        start: start,
        start_text: start && "text" in types,
        expanded: editor.panel == :menu && is_nil(editor.selected_id),
        writing: writing,
        rich: rich,
        block: block,
        types: types,
        inserts: inserts,
        marks: @marks,
        prefix: "bv-tools-" <> editor.id
      )

    ~H"""
    <div
      id={@prefix}
      class="bv-toolbar"
      phx-hook={if @margin, do: "BlockViewToolbar"}
      role="toolbar"
      aria-label="Document toolbar"
    >
      <button
        :if={@show_mode}
        id={"#{@editor.id}-toggle"}
        class={["tools-mode", @start_text && "bv-primary"]}
        type="button"
        phx-click="block_view:toggle"
        phx-value-editor_id={@editor.id}
        phx-value-start={if @start_text, do: "text"}
      >
        {cond do
          @start_text -> "Start writing"
          @editing -> "View"
          true -> "Edit"
        end}
      </button>
      <div :if={@editing} class="tools-strip">
        <div
          class="tools-group"
          id={@prefix <> "-history"}
          {HistoryControls.shortcut_attributes(@editor, @margin)}
        >
          <.tool
            name={:undo}
            label="Undo"
            phx-click="block_view:undo"
            phx-value-editor_id={@editor.id}
            disabled={@editor.history.past == []}
          />
          <.tool
            name={:redo}
            label="Redo"
            phx-click="block_view:redo"
            phx-value-editor_id={@editor.id}
            disabled={@editor.history.future == []}
          />
        </div>
        <div :if={"heading" in @rich || @inserts != []} class="tools-group">
          <.tool
            :if={"heading" in @rich}
            name={:heading}
            label="Text style"
            disabled={!@writing || "heading" not in @types}
            popovertarget={@prefix <> "-style"}
            dropdown
          />
          <div :if={"heading" in @rich} popover id={@prefix <> "-style"} class="tools-menu">
            <button
              :for={level <- 0..6}
              :if={level != 0 || ("text" in @rich && "text" in @types)}
              type="button"
              phx-click={style(@editor, @block, level)}
            >
              {if level == 0, do: "Paragraph", else: "Heading #{level}"}
            </button>
          </div>
          <.tool
            :if={"list" in @inserts || "checklist" in @inserts}
            name={:list}
            label="Insert list"
            popovertarget={@prefix <> "-list"}
            dropdown
          />
          <div
            :if={"list" in @inserts || "checklist" in @inserts}
            popover
            id={@prefix <> "-list"}
            class="tools-menu"
          >
            <button
              :if={"list" in @inserts}
              type="button"
              phx-click={insert(@editor, "list", %{style: "bulleted"})}
            >Bulleted list</button>
            <button
              :if={"list" in @inserts}
              type="button"
              phx-click={insert(@editor, "list", %{style: "numbered"})}
            >Numbered list</button>
            <button
              :if={"checklist" in @inserts}
              type="button"
              phx-click={insert(@editor, "checklist", %{items: [%{text: "", done: false}]})}
            >Checklist</button>
          </div>
          <.tool
            :if={"quote" in @inserts}
            name={:quote}
            label="Insert quote"
            phx-click={insert(@editor, "quote")}
          />
          <.tool
            :if={"code" in @inserts}
            name={:block}
            label="Insert code block"
            phx-click={insert(@editor, "code")}
          />
        </div>
        <div
          :if={@rich != []}
          class="tools-group"
          id={@prefix <> "-inline"}
          data-bv-inline
          phx-update="ignore"
        >
          <.tool
            :for={{mark, label} <- @marks}
            name={mark}
            label={label}
            data-mark={mark}
            disabled
            aria-pressed="false"
          />
        </div>
        <div :if={@rich != []} class="tools-group">
          <.tool
            :for={alignment <- [:left, :center, :right, :justify]}
            name={alignment}
            label={if alignment == :justify, do: "Justify", else: "Align #{alignment}"}
            disabled={!@writing || (alignment == :justify && @block["type"] == "heading")}
            aria-pressed={
              to_string(@writing && (@block["attrs"]["alignment"] || "left") == to_string(alignment))
            }
            phx-click={
              JS.push("block_view:update",
                value: %{
                  editor_id: @editor.id,
                  id: @editor.selected_id,
                  attrs: %{alignment: alignment}
                }
              )
            }
          />
        </div>
      </div>
      <div class="tools-end">
        <div :if={@editing || @start} class="tools-group">
          <.tool
            id={"bv-add-#{@editor.id}"}
            name={:add}
            label="Add block"
            caption="Add"
            aria-expanded={to_string(@expanded)}
            aria-controls={if @expanded, do: "#{@editor.id}-menu"}
            phx-click={
              cond do
                @start -> "block_view:toggle"
                @expanded -> "block_view:close"
                true -> "block_view:menu"
              end
            }
            phx-value-start={if @start, do: "menu"}
            phx-value-editor_id={@editor.id}
          />
        </div>
        <.tool
          :if={@editing}
          name={:more}
          label="Block actions"
          popovertarget={@prefix <> "-actions"}
        />
        <div :if={@editing} popover id={@prefix <> "-actions"} class="tools-menu">
          <button :if={"text" in @types} type="button" phx-click={insert(@editor, "text")}>Add text</button>
          <button
            :for={
              {action, name} <- [
                {"select_all", "Select all blocks"},
                {"copy", "Copy blocks"},
                {"cut", "Cut blocks"},
                {"paste", "Paste blocks"}
              ]
            }
            type="button"
            phx-click={"block_view:" <> action}
            phx-value-editor_id={@editor.id}
            disabled={
              if action == "paste",
                do: !@editor.clipboard,
                else: action != "select_all" && @editor.selected_ids == []
            }
          >{name}</button>
        </div>
        <.tool
          :if={@margin}
          name={:search}
          label="Find in document"
          popovertarget={@prefix <> "-find"}
        />
        <div :if={@margin} popover id={@prefix <> "-find"} class="tools-find" phx-update="ignore">
          <input type="search" aria-label="Find in document" placeholder="Find in document" />
          <span aria-live="polite"></span>
          <button type="button" data-step="-1" aria-label="Previous match"><.icon name={:down} /></button>
          <button type="button" data-step="1" aria-label="Next match"><.icon name={:down} /></button>
        </div>
        <.tool
          :for={{name, label} <- [sun: "Dark mode", moon: "Light mode"]}
          name={name}
          label={label}
          phx-click={
            @on_toggle_theme ||
              JS.toggle_attribute({"data-bv-theme", "light", "dark"},
                to: {:closest, "[data-block-view]"}
              )
          }
        />
      </div>
    </div>
    <span
      :if={@editing && length(@editor.selected_ids) > 1}
      class="bv-selection-count"
      aria-live="polite"
    >{length(@editor.selected_ids)} selected</span>
    <button
      :if={@start_text}
      type="button"
      class="bv-start-draft"
      phx-click="block_view:toggle"
      phx-value-editor_id={@editor.id}
      phx-value-start="text"
    >Click to start writing</button>
    """
  end

  defp insert(editor, type, attrs \\ %{}) do
    JS.push("block_view:insert",
      value: %{editor_id: editor.id, after_id: editor.selected_id, type: type, attrs: attrs}
    )
  end

  defp style(editor, block, level) do
    alignment = block["attrs"]["alignment"] || "left"
    type = if level == 0, do: "text", else: "heading"

    attrs =
      if level == 0,
        do: %{alignment: alignment},
        else: %{
          level: "h#{level}",
          alignment: if(alignment == "justify", do: "left", else: alignment)
        }

    JS.push("block_view:transform",
      value: %{editor_id: editor.id, id: editor.selected_id, type: type, attrs: attrs}
    )
  end

  attr :name, :atom, required: true
  attr :label, :string, required: true
  attr :dropdown, :boolean, default: false
  attr :caption, :string, default: nil
  attr :rest, :global, include: ~w(disabled popovertarget)

  defp tool(assigns) do
    ~H"""
    <button type="button" data-tool={@name} aria-label={@label} title={@label} {@rest}>
      <.icon name={@name} />
      <.icon :if={@dropdown} name={:down} />
      <%= if @caption do %>
        {@caption}<span class="bv-sr-only">{String.replace_prefix(@label, @caption, "")}</span>
      <% else %>
        <span class="bv-sr-only">{@label}</span>
      <% end %>
    </button>
    """
  end

  defp icon(assigns) do
    assigns = assign(assigns, :path, Map.fetch!(@icons, assigns.name))

    ~H"""
    <svg viewBox="0 0 24 24" aria-hidden="true"><path d={@path} /></svg>
    """
  end

  def upload_action(assigns) do
    ~H"""
    <button
      type="button"
      data-bv-media-action="insert_after"
      data-bv-media-anchor={@after_id}
      phx-click="block_view:close"
      phx-value-editor_id={@editor_id}
    >Upload media</button>
    """
  end

  def menu(assigns) do
    assigns = assign(assigns, :entries, BlockView.Writing.catalog(assigns.editor))

    ~H"""
    <Controls.menu
      editor_id={@editor.id}
      editor={@editor}
      menu={@menu}
      upload={assigns[:upload]}
      entries={@entries}
      after_id={if @editor.panel == :menu, do: @editor.selected_id}
      before_id={if @editor.panel == :menu_before, do: @editor.selected_id}
      query={@editor.query}
    />
    """
  end
end
