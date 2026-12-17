defmodule BlockView.EditorTest do
  use ExUnit.Case, async: true
  alias BlockView.{Document, Editor, Registry}
  alias BlockView.Test.SampleBlock

  defmodule Configurable do
    defdelegate metadata(), to: SampleBlock
    defdelegate render(assigns), to: SampleBlock
    def defaults, do: %{"content" => "", "tone" => "info"}

    def settings,
      do: [%{key: "tone", label: "Tone", options: [{"Info", "info"}, {"Warning", "warning"}]}]

    def validate(%{"tone" => tone} = attrs) when tone in ["info", "warning"],
      do: SampleBlock.validate(attrs)

    def validate(_), do: {:error, %{"tone" => "Invalid tone"}}
  end

  defmodule MalformedErrors do
    defdelegate metadata(), to: SampleBlock
    defdelegate render(assigns), to: SampleBlock
    defdelegate defaults(), to: SampleBlock
    def validate(%{"content" => ""} = attrs), do: {:ok, attrs}
    def validate(_), do: {:error, %{"content" => {:invalid, 1}}}
  end

  test "unexpected validator errors cannot put unrenderable values into editor state" do
    {:ok, registry} = Registry.new(%{"bad" => MalformedErrors})

    editor =
      Editor.new("first", Document.empty(), registry)
      |> event("toggle")
      |> event("insert", %{"type" => "bad"})

    result =
      event(editor, "update", %{"id" => editor.selected_id, "attrs" => %{"content" => "edit"}})

    assert result.document == editor.document
    assert [{field, message}] = Map.to_list(result.errors)
    assert is_binary(field) and is_binary(message)
  end

  setup do
    {:ok, registry} = Registry.new(%{"text" => SampleBlock, "callout" => Configurable})
    document = Jason.decode!(File.read!("test/fixtures/document_v1.json"))
    editor = Editor.new("first", document, registry)
    %{editor: editor, editing: event(editor, "toggle"), registry: registry}
  end

  defp event(editor, name, params \\ %{}) do
    Editor.handle(editor, "block_view:" <> name, Map.put(params, "editor_id", editor.id))
  end

  test "dismissal only clears a current, valid selection", %{editing: editing} do
    active = event(editing, "insert", %{"type" => "text"})
    params = %{"id" => active.selected_id}
    assert event(active, "deselect", %{"id" => "old"}) == active

    invalid = %{active | errors: %{"content" => "Required"}}
    assert event(invalid, "deselect", params) == invalid

    cleared = event(active, "deselect", params)
    assert %{selected_id: nil, selected_ids: [], anchor_id: nil, mode: :edit} = cleared
    assert cleared.document == active.document
    assert event(cleared, "undo").document == editing.document
  end

  test "a new block is immediately editable and duplicates become the active selection", %{
    registry: registry
  } do
    editor = Editor.new("first", Document.empty(), registry)
    assert %{mode: :view, panel: nil, selected_id: nil, errors: %{}, query: ""} = editor
    editing = event(editor, "toggle")
    assert editing.mode == :edit
    inserted = event(editing, "insert", %{"type" => "text"})
    assert [%{"id" => id}] = inserted.document["blocks"]
    assert inserted.selected_id == id

    edited =
      inserted
      |> event("select", %{"id" => id})
      |> event("update", %{
        "id" => id,
        "attrs" => %{"content" => "Hello"},
        "_target" => ["attrs", "content"],
        "type" => "ignored"
      })

    assert [original] = edited.document["blocks"]
    assert original["attrs"] == %{"content" => "Hello"}
    copy = event(edited, "duplicate", %{"id" => id})
    assert [^original, duplicate] = copy.document["blocks"]
    assert copy.selected_id == duplicate["id"]
    assert duplicate["attrs"] == original["attrs"]
    deleted = event(copy, "delete", %{"id" => copy.selected_id})
    assert deleted.selected_id == nil
    assert deleted.document == edited.document
    assert event(deleted, "toggle").mode == :view
  end

  test "menu search keeps its anchor and insertion selects the new row", %{editing: editing} do
    two = event(editing, "insert", %{"type" => "text"})
    [a, b] = two.document["blocks"]
    menu = two |> event("menu", %{"id" => "a"}) |> event("search", %{"query" => "call"})
    assert %{panel: :menu, selected_id: "a", query: "call"} = menu
    inserted = event(menu, "insert", %{"type" => "callout", "after_id" => "a"})
    assert [^a, new, ^b] = inserted.document["blocks"]
    assert inserted.selected_id == new["id"]
    assert %{panel: nil, query: ""} = inserted
    append = event(inserted, "menu")
    assert %{panel: :menu, selected_id: nil} = append
    appended = event(append, "insert", %{"type" => "text"})
    assert [^a, ^new, ^b, last] = appended.document["blocks"]
    assert appended.selected_id == last["id"]
    assert %{mode: :view, selected_id: nil, panel: nil, query: ""} = event(menu, "toggle")
  end

  test "settings target the requested row and stay open through invalid and corrected patches", %{
    editing: editing
  } do
    inserted = event(editing, "insert", %{"type" => "callout"})
    id = inserted.selected_id
    settings = inserted |> event("select", %{"id" => "a"}) |> event("settings", %{"id" => id})
    assert %{panel: :settings, selected_id: ^id} = settings
    invalid = event(settings, "update", %{"id" => id, "attrs" => %{"tone" => "other"}})
    assert invalid.errors == %{"tone" => "Invalid tone"}
    assert invalid.document == settings.document
    corrected = event(invalid, "update", %{"id" => id, "attrs" => %{"tone" => "warning"}})
    assert corrected.errors == %{}
    assert corrected.panel == :settings

    assert List.last(corrected.document["blocks"])["attrs"] == %{
             "tone" => "warning",
             "content" => ""
           }

    assert %{panel: nil, selected_id: ^id} = event(corrected, "close")
    assert %{panel: nil, selected_id: nil} = event(corrected, "delete", %{"id" => id})
  end

  test "move, reorder and unrelated deletion preserve selection", %{editing: editing} do
    two = event(editing, "insert", %{"type" => "text"})
    [a, b] = two.document["blocks"]
    up = event(two, "move", %{"id" => b["id"], "direction" => "up"})
    assert up.document["blocks"] == [b, a]
    down = event(up, "move", %{"id" => b["id"], "direction" => "down"})
    assert down.document == two.document
    assert down.selected_id == b["id"]
    assert event(down, "undo").document == up.document
    reordered = event(two, "reorder", %{"ids" => [b["id"], "a"]})
    assert reordered.document == up.document
    assert reordered.selected_id == b["id"]
    assert event(up, "delete", %{"id" => "a"}).selected_id == b["id"]
  end

  test "view mode rejects mutations and opening editing controls", %{editor: editor} do
    for {name, params} <- [
          {"select", %{"id" => "a"}},
          {"menu", %{}},
          {"settings", %{"id" => "a"}},
          {"insert", %{"type" => "text"}},
          {"duplicate", %{"id" => "a"}},
          {"delete", %{"id" => "a"}},
          {"move", %{"id" => "a", "direction" => "up"}},
          {"reorder", %{"ids" => ["a"]}},
          {"update", %{"id" => "a", "attrs" => %{"content" => "bad"}}}
        ] do
      result = event(editor, name, params)
      assert result.document == editor.document
      assert %{mode: :view, panel: nil, selected_id: nil} = result
    end
  end

  test "the same block id in two editors never shares selection or edits", %{editing: first} do
    second = Editor.new("second", first.document, first.registry) |> event("toggle")
    params = %{"editor_id" => "first", "id" => "a", "attrs" => %{"content" => "changed"}}
    selected = Editor.handle(first, "block_view:select", params)
    assert selected.selected_id == "a"
    refute Editor.handle(selected, "block_view:update", params).document == second.document

    for name <- ["toggle", "select", "update", "delete", "menu"] do
      assert Editor.handle(second, "block_view:" <> name, params) == second
    end

    assert Editor.handle(first, "block_view:delete", %{"id" => "a"}) == first
    assert Editor.handle(first, "block_view:toggle", nil) == first
  end

  test "malformed, stale and unknown events retain the last good document and selection", %{
    editing: editing
  } do
    selected = event(editing, "select", %{"id" => "a"})

    for {name, params} <- [
          {"unknown", %{}},
          {"insert", %{}},
          {"insert", %{"type" => "System"}},
          {"menu", %{"id" => "gone"}},
          {"settings", %{"id" => "gone"}},
          {"select", %{"id" => "gone"}},
          {"update", %{"id" => "a", "attrs" => nil}},
          {"update", %{"id" => "a", "attrs" => %{"unknown" => 1}}},
          {"move", %{"id" => "a", "direction" => "elsewhere"}},
          {"delete", %{}},
          {"reorder", %{"ids" => []}},
          {"search", %{"query" => []}}
        ] do
      result = event(selected, name, params)
      assert result.document == selected.document
      assert result.selected_id == "a"
      assert map_size(result.errors) > 0

      assert Enum.all?(result.errors, fn {field, message} ->
               is_binary(field) and is_binary(message)
             end)
    end

    assert Editor.handle(selected, "delete", %{"editor_id" => "first", "id" => "a"}).document ==
             selected.document
  end

  test "a settings change cannot clear an unrelated invalid image field" do
    {:ok, registry} = Registry.new(BlockView.builtins())

    editor =
      Editor.new("first", Document.empty(), registry)
      |> event("toggle")
      |> event("insert", %{"type" => "image"})

    id = editor.selected_id
    invalid = event(editor, "update", %{"id" => id, "attrs" => %{"url" => "http://invalid"}})
    assert %{"url" => _} = invalid.errors

    changed =
      invalid
      |> event("settings", %{"id" => id})
      |> event("update", %{"id" => id, "attrs" => %{"size" => "large"}})
      |> event("close")
      |> event("move", %{"id" => id, "direction" => "up"})

    assert changed.errors == invalid.errors

    fixed =
      event(changed, "update", %{"id" => id, "attrs" => %{"url" => "https://example.org/a"}})

    assert fixed.errors == %{}
  end
end
