defmodule BlockView.CompositionTest do
  use ExUnit.Case, async: true
  alias BlockView.{Codec, Document, Editor, Layouts, Registry, Storage, Writing}

  defp event(editor, action, params \\ %{}) do
    Editor.handle(editor, "block_view:" <> action, Map.put(params, "editor_id", editor.id))
  end

  setup do
    types = BlockView.builtins() |> Map.merge(Layouts.blocks()) |> Map.merge(Writing.blocks())
    {:ok, registry} = Registry.new(types)
    editor = Editor.new("page", Document.empty(), registry) |> event("toggle")
    %{editor: editor}
  end

  test "clipboard validates the destination, promotes v1 and regenerates descendant IDs", %{
    editor: editor
  } do
    tree = Editor.transact(editor, [{:insert, "columns", nil}])
    parent = tree.selected_id
    tree = Editor.transact(tree, [{:insert_into, "column", {parent, "columns"}}])
    child = tree.selected_id
    tree = Editor.transact(tree, [{:insert_into, "text", {child, "content"}}])
    selected = event(tree, "select", %{"id" => child}) |> event("copy")
    rejected = event(selected, "paste", %{"after_id" => nil})
    assert rejected.errors != %{}
    assert rejected.document == tree.document
    pasted = event(selected, "paste")
    assert pasted.errors == %{}
    assert length(Document.entries(pasted.document)) == 5
    assert event(pasted, "undo").document == tree.document

    clipboard = event(tree, "select_all") |> Editor.selection()
    clone = event(editor, "paste", %{"data" => clipboard})
    assert clone.document["version"] == 2
    assert {:ok, _} = Codec.load(clone.document, clone.registry)

    ids =
      for doc <- [tree.document, clone.document],
          entry <- Document.entries(doc),
          do: entry.block["id"]

    assert length(Enum.uniq(ids)) == 6
    assert event(clone, "undo").document == Document.empty()
  end

  test "container transform, nested move and migration keep formatting and a clean undo point", %{
    editor: editor
  } do
    page = Editor.transact(editor, [{:insert, "text", nil}])
    section = page.selected_id

    page =
      Editor.transact(page, [
        {:transform, section, "section", %{}},
        {:insert_into, "text", {section, "content"}}
      ])

    assert page.document["version"] == 2
    id = page.selected_id
    runs = [%{"text" => "aλ", "marks" => ["em"]}]
    page = Editor.transact(page, [{:update, id, %{"content" => runs}}]) |> Editor.mark_saved()

    next =
      Editor.transact(page, [{:split, id, "a", "λ"}, {:move_to, id, {section, "footer"}, :end}])

    assert Editor.dirty?(next)

    assert [%{"text" => "λ", "marks" => ["em"]}] =
             Document.find(next.document, next.selected_id)["attrs"]["content"]

    assert Document.locate(next.document, id).parent == {section, "footer"}
    undo = event(next, "undo")
    refute Editor.dirty?(undo)
    assert undo.document == page.document
    assert event(undo, "redo").document == next.document

    {:ok, bytes} = Storage.export_json(next.document, next.registry)
    upgrade = fn attrs -> {:ok, Map.update!(attrs, "content", &Writing.plain/1)} end
    opts = [schema_version: 2, migrations: %{1 => %{blocks: %{"text" => upgrade}}}]
    assert {:ok, loaded} = Storage.import_json(bytes, next.registry, opts)
    assert Document.find(loaded, id)["attrs"]["content"] == "a"
    assert Document.find(loaded, next.selected_id)["attrs"]["content"] == "λ"
  end
end
