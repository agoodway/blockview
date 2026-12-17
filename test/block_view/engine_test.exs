defmodule BlockView.EngineTest do
  use ExUnit.Case, async: true
  require Phoenix.LiveViewTest
  alias BlockView.{Editor, Registry}
  alias BlockView.Editor.Traversal

  defp event(editor, name, params \\ %{}) do
    Editor.handle(editor, "block_view:" <> name, Map.put(params, "editor_id", editor.id))
  end

  defp write(editor, value, id \\ "a"),
    do: event(editor, "update", %{"id" => id, "attrs" => %{"content" => value}})

  defp content(editor), do: hd(editor.document["blocks"])["attrs"]["content"]
  defp ids(editor), do: Traversal.ids(editor.document)

  setup do
    {:ok, registry} = Registry.new(BlockView.builtins())

    blocks =
      for id <- ~w(a b c), do: %{"id" => id, "type" => "text", "attrs" => %{"content" => id}}

    view = Editor.new("one", %{"version" => 1, "blocks" => blocks}, registry)
    editor = view |> event("toggle") |> event("select", %{"id" => "a"})
    %{view: view, editor: editor}
  end

  test "a batch rolls back selection, history and document even after allocating ids", %{
    editor: editor,
    view: view
  } do
    commands = [{:insert, "text", "a"}, {:move, "c", :up}, {:update, "a", %{"content" => 2}}]
    failed = Editor.transact(editor, commands)
    refute failed.errors == %{}
    assert %{failed | errors: %{}} == editor
    assert Editor.transact(view, [{:delete, "a"}]).document == view.document

    changed = Editor.transact(editor, Enum.take(commands, 2))
    assert ["a", new, "c", "b"] = ids(changed)
    assert new == changed.selected_id
    restored = event(changed, "undo")
    assert restored.document == editor.document
    assert restored.selected_ids == ["a"]
    assert event(restored, "redo").document == changed.document
  end

  test "typing coalesces by block and time, and save is a boundary", %{editor: editor} do
    refute Editor.dirty?(editor)
    typed = editor |> write("h") |> write("hi")
    assert Editor.dirty?(typed)
    assert event(typed, "undo").document == editor.document
    other = write(typed, "b2", "b")
    assert event(other, "undo").document == typed.document
    Process.sleep(751)
    assert typed |> write("hi!") |> event("undo") |> content() == "hi"

    saved = Editor.mark_saved(typed)
    refute Editor.dirty?(saved)
    undone = saved |> write("again") |> event("undo")
    refute Editor.dirty?(undone)
    assert Editor.dirty?(event(undone, "undo"))
    assert Editor.dirty?(event(undone, "redo"))
    assert event(write(undone, "branch"), "redo").document == write(undone, "branch").document
  end

  test "undo and redo retain the latest 100 changes", %{
    editor: editor
  } do
    full =
      Enum.reduce(1..110, editor, fn n, state ->
        Editor.transact(state, [{:update, "a", %{"content" => to_string(n)}}])
      end)

    oldest = Enum.reduce(1..110, full, fn _, state -> event(state, "undo") end)
    assert content(oldest) == "10"

    assert Enum.reduce(1..100, oldest, fn _, state -> event(state, "redo") end).document ==
             full.document
  end

  test "invalid patches and no-ops neither consume history nor destroy redo after reorder", %{
    editor: editor
  } do
    changed = write(editor, "changed")
    moved = event(changed, "reorder", %{"ids" => ~w(c b a)})
    invalid = write(moved, 42)
    refute invalid.errors == %{}
    assert invalid.document == moved.document
    undone = event(invalid, "undo")
    assert undone.document == changed.document
    assert undone.selected_id == "a"
    assert undone.errors == %{}

    again =
      undone
      |> write(false)
      |> event("move", %{"id" => "a", "direction" => "up"})
      |> event("redo")

    assert again.document == moved.document
    assert again.errors == %{}
    assert again |> event("undo") |> event("undo") |> content() == "a"
  end

  test "split preserves heading, creates text and focuses it, empty removal focuses previous", %{
    editor: editor
  } do
    heading =
      event(editor, "transform", %{
        "id" => "a",
        "type" => "heading",
        "attrs" => %{"level" => "h3"}
      })

    assert [
             %{"id" => "a", "type" => "heading", "attrs" => %{"content" => "a", "level" => "h3"}}
             | _
           ] = heading.document["blocks"]

    assert event(heading, "undo").document == editor.document
    split = event(heading, "split", %{"id" => "a", "before" => "Hello", "after" => "World"})

    assert [
             %{"type" => "heading", "attrs" => %{"content" => "Hello"}},
             %{"type" => "text", "id" => new, "attrs" => %{"content" => "World"}} | _
           ] = split.document["blocks"]

    assert split.selected_id == new
    assert event(split, "undo").document == heading.document
    assert event(split, "remove_empty", %{"id" => new}).document == split.document
    removed = split |> write("", new) |> event("remove_empty", %{"id" => new})
    assert removed.selected_id == "a"
    assert ids(removed) == ~w(a b c)
    assert event(removed, "undo").selected_id == new

    assert editor
           |> write("")
           |> event("remove_empty", %{"id" => "a"})
           |> Map.fetch!(:selected_id) == "b"
  end

  test "an invalid second half or transform cannot leave a partial edit", %{editor: editor} do
    for {action, attrs} <- [
          {"split", %{"before" => "edit", "after" => String.duplicate("x", 10_001)}},
          {"split", %{"before" => "edit", "after" => 42}},
          {"transform", %{"type" => "System", "attrs" => %{}}},
          {"transform", %{"type" => "heading", "attrs" => %{"level" => "script"}}}
        ] do
      failed = event(editor, action, Map.put(attrs, "id", "a"))
      assert failed.errors != %{}
      assert %{failed | errors: %{}} == editor
    end
  end

  test "range navigation keeps an anchor, stops at boundaries and follows reordered ids", %{
    editor: editor
  } do
    last = event(editor, "select", %{"id" => "c"})
    all = event(last, "select", %{"id" => "a", "extend" => true})
    assert all.selected_ids == ~w(a b c)
    assert all.selected_id == "a"
    assert event(all, "navigate", %{"id" => "a", "direction" => "up"}) == all
    range = event(all, "navigate", %{"id" => "a", "direction" => "down", "extend" => true})
    assert range.selected_ids == ~w(b c)
    assert range.selected_id == "b"
    moved = event(range, "reorder", %{"ids" => ~w(c a b)})
    assert moved.selected_ids == ~w(c b)
    assert event(moved, "undo").selected_ids == range.selected_ids
    single = event(moved, "navigate", %{"id" => "b", "direction" => "up"})
    assert single.selected_ids == ["a"]
    assert event(single, "undo").document == range.document
  end

  test "copy and cut use document order and each paste allocates fresh identities", %{
    editor: editor
  } do
    chosen = event(editor, "select", %{"ids" => ~w(c a)})
    copy = chosen |> write("branch") |> event("undo") |> event("copy")
    assert content(event(copy, "redo")) == "branch"
    refute Editor.dirty?(copy)
    assert Traversal.ids(copy.clipboard) == ~w(a c)
    pasted = event(copy, "paste")
    assert ["a", "b", "c", first, second] = ids(pasted)
    assert pasted.selected_ids == [first, second]
    assert pasted.selected_id == second
    assert Enum.map(pasted.document["blocks"], & &1["attrs"]["content"]) == ~w(a b c a c)
    twice = event(pasted, "paste", %{"after_id" => "a"})
    assert length(Enum.uniq(ids(twice))) == 7
    assert event(twice, "undo").document == pasted.document
    assert event(twice, "undo") |> event("redo") |> ids() == ids(twice)

    cut = event(chosen, "cut")
    assert ids(cut) == ["b"]
    assert cut.selected_ids == []
    assert cut.clipboard == copy.clipboard
    undone = event(cut, "undo")
    assert undone.document == chosen.document
    assert undone.selected_ids == chosen.selected_ids
    assert undone.clipboard == copy.clipboard
    assert event(editor, "cut", %{"expected" => copy.clipboard}).document == editor.document
  end

  test "untrusted clipboard data cannot execute markup, spoof identities or replace good state",
       %{editor: editor} do
    copy = editor |> event("copy") |> write("tmp") |> event("undo")
    [block] = copy.clipboard["blocks"]

    image = %{
      "type" => "image",
      "id" => "img",
      "attrs" => Map.put(BlockView.Blocks.Image.defaults(), "url", "javascript:alert(1)")
    }

    for data <-
          [
            nil,
            "<script>",
            %{},
            %{"version" => 99, "blocks" => [block]},
            %{"version" => 1, "blocks" => []},
            Map.put(copy.clipboard, "module", "System")
          ] ++
            for(
              bad <- [
                image,
                block,
                %{block | "id" => "x\" onclick=evil"},
                %{block | "id" => "x", "type" => "System"},
                %{block | "id" => "x", "attrs" => %{"content" => %{"html" => "x"}}},
                %{block | "id" => "x", "attrs" => %{"content" => "x", "__proto__" => %{}}}
              ],
              do: %{"version" => 1, "blocks" => [block, bad]}
            ) do
      rejected = event(copy, "paste", %{"data" => data})
      assert rejected.errors != %{}
      assert %{rejected | errors: %{}} == copy
    end

    markup = "<script>alert(1)</script>"
    data = put_in(copy.clipboard, ["blocks", Access.at(0), "attrs", "content"], markup)
    pasted = event(copy, "paste", %{"data" => data})
    assert pasted.selected_id != "a"

    html =
      Phoenix.LiveViewTest.render_component(&BlockView.HistoryControls.render/1,
        editor: pasted,
        shortcuts: true
      )

    refute html =~ markup
    assert html =~ "&lt;script&gt;"
  end

  test "events are edit-only and isolated even when block IDs match", %{
    editor: editor,
    view: view
  } do
    other = Editor.new("other", editor.document, editor.registry) |> event("toggle")

    for name <-
          ~w(undo redo select_all cut copy paste delete_selection split remove_empty transform navigate) do
      params = %{"editor_id" => editor.id, "id" => "a", "data" => editor.document}
      assert Editor.handle(other, "block_view:" <> name, params) == other
      rejected = event(view, name, params)
      assert rejected.errors != %{}
      assert %{rejected | errors: %{}} == view
    end
  end

  defmodule WithId do
    def metadata, do: %{label: "Reference"}
    def defaults, do: %{"id" => "literal"}
    def validate(attrs), do: {:ok, attrs}
    def render(_), do: nil
  end

  test "native clipboard JSON preserves integers beyond JavaScript precision" do
    value = 9_007_199_254_740_993
    block = %{"id" => "a", "type" => "reference", "attrs" => %{"id" => value}}
    doc = %{"version" => 1, "blocks" => [block]}

    editor =
      Editor.new("book", doc, %{"reference" => WithId}) |> event("toggle") |> event("select_all")

    bytes = JSON.encode!(doc)
    assert event(editor, "cut", %{"expected_json" => "{"}).document == doc
    cut = event(editor, "cut", %{"expected_json" => bytes})
    assert cut.document["blocks"] == []
    assert cut.clipboard == doc
    pasted = event(cut, "paste", %{"data_json" => bytes})
    assert [%{"attrs" => %{"id" => ^value}}] = pasted.document["blocks"]
  end

  test "copying a selected parent and child rekeys the subtree once and preserves attributes" do
    {:ok, registry} = Registry.new(Map.put(BlockView.Layouts.blocks(), "reference", WithId))
    child = %{"id" => "child", "type" => "reference", "attrs" => WithId.defaults()}

    section = %{
      "id" => "parent",
      "type" => "section",
      "attrs" => registry["section"].defaults(),
      "slots" => %{"content" => [child]}
    }

    {:ok, tree} = BlockView.Codec.load(%{"version" => 2, "blocks" => [section]}, registry)
    chosen = Editor.new("book", tree, registry) |> event("toggle") |> event("select_all")
    assert Editor.selection(chosen) == tree
    cut = event(chosen, "cut")
    assert cut.clipboard == tree
    assert cut.document["blocks"] == []
    assert event(cut, "undo").document == tree
    pasted = chosen |> event("copy") |> event("paste")
    assert [^section, copy] = pasted.document["blocks"]
    assert [%{"attrs" => %{"id" => "literal"}}] = copy["slots"]["content"]
    assert length(Enum.uniq(ids(pasted))) == 4
    assert event(pasted, "delete_selection").document == tree
  end

  test "row actions target their own block even after a selection change", %{editor: editor} do
    selected = event(editor, "select", %{"id" => "c"})
    cut = event(selected, "cut", %{"id" => "b"})
    assert ids(cut) == ~w(a c)
    assert Traversal.ids(cut.clipboard) == ["b"]
    assert event(selected, "cut", %{"id" => "gone"}).document == selected.document
  end

  test "a cut cannot delete new text under the same ID", %{editor: editor} do
    copy = event(editor, "copy")
    updated = write(copy, "Still typing")
    rejected = event(updated, "cut", %{"expected" => copy.clipboard})
    assert rejected.errors != %{}
    assert rejected.document == updated.document
    assert rejected.clipboard == copy.clipboard
    assert event(rejected, "undo").document == editor.document
  end
end
