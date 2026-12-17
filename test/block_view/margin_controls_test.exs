defmodule BlockView.Margin.ControlsTest do
  use ExUnit.Case, async: true
  import Phoenix.LiveViewTest
  alias BlockView.{Document, Editor}

  defp editor do
    {:ok, registry} =
      BlockView.Registry.new(Map.merge(BlockView.builtins(), BlockView.Layouts.blocks()))

    block = %{"type" => "heading", "id" => "intro", "attrs" => registry["heading"].defaults()}
    state = Editor.new("story", %{Document.empty() | "blocks" => [block]}, registry)
    %{state | mode: :edit}
  end

  defp event(editor, action, params \\ %{}) do
    Editor.handle(editor, "block_view:" <> action, Map.put(params, "editor_id", editor.id))
  end

  defp render_margin(state, options \\ []) do
    render_component(&BlockView.editor/1, [editor: state] ++ options)
    |> LazyHTML.from_fragment()
  end

  defp count(html, selector) do
    html |> LazyHTML.query(selector) |> LazyHTML.to_tree() |> length()
  end

  test "margin is the default and controls are scoped to the editing instance" do
    html = render_margin(editor(), sortable: true)
    assert count(html, "section[data-bv][phx-hook=BlockViewMargin]") == 1
    assert count(html, ".bv-gutter [data-bv-grip][data-block-handle]") == 1
    assert count(html, ".bv-gutter [data-bv-plus][phx-value-id=intro]") == 1
    assert count(html, ".bv-action-menu [role=menuitem]") > 0
    assert count(html, ".bv-actions, .bv-inspector, .bv-picker, .bv-touch-strip") == 0
    assert count(render_margin(editor()), "[data-block-handle]") == 0

    for state <- [
          render_margin(editor(), headless: true),
          render_margin(event(editor(), "toggle"))
        ] do
      assert count(state, ".bv-gutter, .bv-overlay, .bv-touch-strip") == 0
    end
  end

  test "both editor components can omit the toolbar and blank document actions" do
    state = Editor.new("story", Document.empty(), BlockView.Writing.blocks())

    for component <- [&BlockView.editor/1, &BlockView.Writing.editor/1],
        margin <- [true, false],
        editor <- [state, event(state, "toggle")] do
      html = render_component(component, editor: editor, margin: margin, show_toolbar: false)
      refute html =~ "Document toolbar"
      refute html =~ "Start writing"
      refute html =~ "Add block"
      assert html =~ "story-list"
    end
  end

  test "view mode offers standalone actions unless the toolbar is explicitly enabled" do
    registry = Map.merge(BlockView.Writing.blocks(), BlockView.Collections.Writing.blocks())
    state = %{editor() | registry: registry} |> event("toggle")
    html = render_margin(state)
    assert count(html, "#story-toggle") == 1
    assert count(html, ".bv-toolbar, [data-tool=search], [data-tool=sun]") == 0
    always = render_margin(state, show_toolbar: true)
    assert count(always, ".bv-toolbar #story-toggle, [data-tool=search], [data-tool=sun]") == 3
    assert count(html, ".tools-strip, [data-tool=add], [data-tool=more]") == 0

    blank = render_margin(%{state | document: Document.empty()})
    assert count(blank, ".bv-toolbar") == 0
    assert count(blank, "#story-toggle[phx-value-start=text], #bv-add-story") == 2
  end

  test "the shared toolbar exposes only tools supported by the editor registry" do
    plain = render_margin(editor())
    assert count(plain, "[role=toolbar][phx-hook=BlockViewToolbar]") == 1
    assert count(plain, ".bv-toolbar [phx-hook=BlockViewHistory]") == 1
    assert count(plain, ".bv-toolbar [data-mark], .bv-toolbar [data-tool=list]") == 0

    registry = Map.merge(BlockView.Writing.blocks(), BlockView.Collections.Writing.blocks())
    rich = %{editor() | registry: registry} |> event("select", %{"id" => "intro"})
    html = render_margin(rich)
    assert count(html, "[data-bv-inline] button[data-mark=strong][disabled]") == 1
    assert count(html, "button[data-tool=list]:not([disabled])") == 1
    assert count(html, "button[data-tool=justify][disabled]") == 1
    assert count(render_margin(rich, headless: true), "[role=toolbar]") == 0
    assert count(render_margin(rich, margin: false), ".bv-toolbar [data-mark=strong]") == 1
  end

  test "layout destinations remain available without drag and drop" do
    tree = editor() |> event("select", %{"id" => "intro"}) |> render_margin()
    assert count(tree, ".bv-move-panel") == 1

    assert [allowed] =
             tree
             |> LazyHTML.query(".bv-list:not([phx-hook])")
             |> LazyHTML.attribute("data-allowed-types")

    assert "heading" in JSON.decode!(allowed)
    refute "column" in JSON.decode!(allowed)
  end

  test "the picker exposes allowed slot types, carries the anchor, and never adds a second toolbar" do
    html = editor() |> event("menu", %{"id" => "intro"}) |> render_margin()
    assert count(html, ".bv-toolbar") == 1
    assert count(html, ".bv-picker [role=combobox][aria-controls=story-options]") == 1
    assert count(html, "[role=option][phx-value-type=text][phx-value-after_id=intro]") == 1
    assert count(html, "[role=option][phx-value-type=column]") == 0
    assert count(html, "[role=option][phx-value-type=columns]") == 1
    assert count(html, ".bv-panel") == 0
  end

  test "inspector drafts submit once and errors keep the panel open" do
    state = event(editor(), "settings", %{"id" => "intro"})
    html = render_margin(state)
    assert count(html, ".bv-inspector form[phx-submit='block_view:update']") == 1
    assert count(html, ".bv-inspector form[phx-change]") == 0
    assert count(html, ".bv-inspector select") == 2
    assert count(html, ".bv-inspector input[name=apply][value=true]") == 1
    assert event(state, "close").document == state.document

    draft = %{"id" => "intro", "attrs" => %{"level" => "unknown"}, "apply" => "true"}
    invalid = event(state, "update", draft)
    assert invalid.panel == :settings
    assert invalid.document == state.document
    assert count(render_margin(invalid), ".bv-inspector [role=alert]") == 1

    attrs = %{"level" => "h3", "alignment" => "right"}
    valid = event(invalid, "update", %{draft | "attrs" => attrs})
    assert valid.panel == nil
    assert count(render_margin(valid), ".bv-touch-strip") == 1
    assert Map.take(Document.find(valid.document, "intro")["attrs"], Map.keys(attrs)) == attrs
    assert event(valid, "undo").document == state.document
  end

  test "insert before and move by position respect the parent and undo atomically" do
    start = editor() |> event("menu", %{"id" => "intro", "before" => true})

    assert count(
             render_margin(start),
             "[role=option][phx-value-type=text][phx-value-before_id=intro]"
           ) == 1

    state = event(start, "insert", %{"before_id" => "intro", "type" => "text"})
    assert [%{"id" => id}, %{"id" => "intro"}] = state.document["blocks"]
    assert id == state.selected_id
    assert event(state, "undo").document == start.document

    move = %{"id" => id, "destination" => "root", "position" => "2"}
    moved = event(state, "move_to", move)
    assert [%{"id" => "intro"}, %{"id" => ^id}] = moved.document["blocks"]
    assert event(moved, "undo").document == state.document

    for position <- ["-1", "0", "3", "1.5", "abc"] do
      rejected = event(state, "move_to", %{move | "position" => position})
      assert rejected.errors != %{}
      assert rejected.document == state.document
    end
  end
end
