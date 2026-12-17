defmodule BlockView.LayoutsTest do
  use ExUnit.Case, async: true
  import Phoenix.LiveViewTest
  alias BlockView.{Codec, Document, Editor, Layouts, Operations, Registry}

  defp registry do
    {:ok, registry} = Registry.new(Map.merge(BlockView.builtins(), Layouts.blocks()))
    registry
  end

  defp node(type, id), do: %{"id" => id, "type" => type, "attrs" => registry()[type].defaults()}
  defp node(type, id, slots), do: Map.put(node(type, id), "slots", slots)
  defp tree(blocks), do: %{"version" => 2, "blocks" => blocks}
  defp ids(doc), do: Enum.map(Document.entries(doc), & &1.block["id"])

  defp page do
    grid = node("grid", "g", %{"content" => [node("text", "a"), node("text", "b")]})

    tree([
      node("section", "s", %{"content" => [grid], "footer" => [node("spacer", "space")]}),
      node("container", "c")
    ])
  end

  defp change(doc, command) do
    assert {:ok, result} = Operations.apply(doc, command, registry())
    assert {:ok, ^result} = Codec.load(result, registry())
    result
  end

  test "flat round trips stay v1, migration is explicit and repeatable, first container promotes" do
    flat = Jason.decode!(File.read!("test/fixtures/document_v1.json"))
    assert {:ok, ^flat} = Codec.load(flat, registry())
    assert change(flat, {:insert, "text", nil})["version"] == 1
    assert change(flat, {:insert, "spacer", nil})["version"] == 1
    assert {:ok, migrated} = Codec.migrate(flat, registry())
    assert migrated == tree(flat["blocks"])
    assert {:ok, ^migrated} = Codec.migrate(migrated, registry())
    assert {:error, _} = Codec.migrate(%{flat | "blocks" => [nil]}, registry())

    assert %{"version" => 2, "blocks" => [first, %{"slots" => %{}}]} =
             change(flat, {:insert, "section", nil})

    assert first == hd(flat["blocks"])
    assert {:error, _} = Codec.load(%{page() | "version" => 1}, registry())
  end

  test "recursive validation rejects invalid shapes, names, types and attributes without dropping children" do
    doc = page()
    assert {:ok, ^doc} = Codec.load(Jason.decode!(Jason.encode!(doc)), registry())

    for bad <- [
          nil,
          [],
          %{content: []},
          %{"unknown" => []},
          %{"content" => %{}},
          %{"content" => [nil]}
        ] do
      assert {:error, _} = Codec.load(tree([node("container", "p", bad)]), registry())
    end

    for child <- [
          node("text", "x", %{}),
          node("text", "bad id"),
          Map.put(node("grid", "x"), "extra", true),
          Map.put(node("text", "x"), "type", "untrusted"),
          put_in(node("grid", "x"), ["attrs", "columns"], "url(x)")
        ] do
      assert {:error, {0, {"content", {0, _}}}} =
               Codec.load(tree([node("section", "s", %{"content" => [child]})]), registry())
    end

    for id <- ~w(a b g s c) do
      bad = put_in(doc, ["blocks", Access.at(0), "slots", "footer"], [node("text", id)])
      assert {:error, _} = Codec.load(bad, registry())
    end
  end

  test "traversal, nested updates, anchor insertion and sibling permutations preserve everything else" do
    assert ids(page()) == ~w(s g a b space c)
    assert %{depth: 3, index: 1, parent: {"g", "content"}} = Document.locate(page(), "b")

    doc =
      page() |> change({:update, "a", %{"content" => "A"}}) |> change({:insert, "divider", "a"})

    assert ["s", "g", "a", divider, "b", "space", "c"] = ids(doc)

    doc =
      doc
      |> change({:move, divider, :down})
      |> change({:reorder, {"g", "content"}, ["b", divider, "a"]})

    assert ids(doc) == ["s", "g", "b", divider, "a", "space", "c"]
    assert Document.find(doc, "a")["attrs"]["content"] == "A"
    assert ids(change(doc, {:delete, "g"})) == ~w(s space c)

    for order <- [["a", "b"], ["a", "b", "space"], ["a", "b", "a"]] do
      assert {:error, :invalid_order} =
               Operations.apply(doc, {:reorder, {"g", "content"}, order}, registry())
    end
  end

  test "duplicate assigns fresh IDs to every descendant in every slot, preserving attrs and order" do
    doc = change(page(), {:update, "b", %{"content" => "Second"}})
    assert %{"blocks" => [original, copy, _]} = change(doc, {:duplicate, "s"})
    assert original == hd(doc["blocks"])
    assert MapSet.disjoint?(MapSet.new(ids(doc)), MapSet.new(ids(tree([copy]))))

    shape = fn block ->
      for entry <- Document.entries(tree([block])),
          do: {entry.depth, entry.index, entry.block["type"], entry.block["attrs"]}
    end

    assert shape.(copy) == shape.(original)
    assert length(copy["slots"]["footer"]) == 1
  end

  test "destination indices are final indices, even when removal shifts the target path" do
    doc =
      page()
      |> change({:move_to, "s", {"c", "content"}, 0})
      |> change({:move_to, "a", {"g", "content"}, 1})

    assert ids(doc) == ~w(c s g b a space)

    doc =
      doc |> change({:move_to, "g", {"s", "footer"}, 0}) |> change({:move_to, "b", :root, :end})

    assert ids(doc) == ~w(c s g a space b)
    assert Document.locate(doc, "g").parent == {"s", "footer"}

    for command <- [{:move_to, "c", {"c", "content"}, 0}, {:move_to, "s", {"g", "content"}, 0}] do
      assert {:error, :cycle} = Operations.apply(doc, command, registry())
    end

    for target <- [{"s", "missing"}, {"b", "content"}, {"stale", "content"}] do
      assert {:error, _} = Operations.apply(doc, {:move_to, "g", target, 0}, registry())
    end

    for index <- [-1, 2, "1", nil] do
      assert {:error, :invalid_index} =
               Operations.apply(doc, {:move_to, "b", :root, index}, registry())
    end
  end

  test "columns restrict both directions on import, insertion and move" do
    for block <- [node("column", "x"), node("columns", "x", %{"columns" => [node("text", "y")]})] do
      assert {:error, _} = Codec.load(tree([block]), registry())
    end

    doc =
      tree([node("columns", "cols"), node("text", "t")])
      |> change({:insert_into, "column", {"cols", "columns"}})

    [_, column, _] = ids(doc)

    for command <- [
          {:insert, "column", nil},
          {:insert, "text", column},
          {:move_to, column, :root, 0},
          {:move_to, "t", {"cols", "columns"}, 0},
          {:insert_into, "column", {column, "content"}}
        ] do
      assert {:error, :forbidden_child} = Operations.apply(doc, command, registry())
    end
  end

  test "depth counts the entire incoming subtree, including on moves" do
    assert Document.max_depth() == 8

    chain =
      Enum.reduce(Document.max_depth()..1//-1, nil, fn depth, child ->
        node("container", "n#{depth}", %{"content" => List.wrap(child)})
      end)

    doc = tree([chain, node("grid", "g", %{"content" => [node("text", "x")]})])
    assert {:ok, ^doc} = Codec.load(doc, registry())

    assert {:error, _} =
             Codec.load(tree([node("section", "outer", %{"content" => [chain]})]), registry())

    deepest = "n#{Document.max_depth()}"
    target = {"n#{Document.max_depth() - 1}", "content"}

    assert {:error, :max_depth} =
             Operations.apply(doc, {:insert_into, "text", {deepest, "content"}}, registry())

    assert {:error, :max_depth} = Operations.apply(doc, {:move_to, "g", target, :end}, registry())

    assert Document.locate(change(doc, {:move_to, "x", target, :end}), "x").depth ==
             Document.max_depth()
  end

  test "nested selection follows inserted siblings and clears when deleting an ancestor" do
    action = fn editor, name, params ->
      Editor.handle(editor, "block_view:" <> name, Map.put(params, "editor_id", "ed"))
    end

    view = Editor.new("ed", page(), registry())
    assert action.(view, "move_to", %{"id" => "a", "destination" => "root"}).document == page()
    editor = view |> action.("toggle", %{}) |> action.("select", %{"id" => "b"})
    assert editor.selected_id == "b"
    copy = action.(editor, "duplicate", %{"id" => "g"})
    assert Document.locate(copy.document, copy.selected_id).parent == {"s", "content"}
    inserted = action.(copy, "insert", %{"type" => "heading", "after_id" => "a"})
    assert Document.locate(inserted.document, inserted.selected_id).index == 1
    rejected = action.(inserted, "move_to", %{"id" => "s", "destination" => "g:content"})
    assert rejected.errors["editor"]
    assert rejected.document == inserted.document
    assert action.(rejected, "delete", %{"id" => "s"}).selected_id == nil
  end

  test "recursive read-only rendering escapes text, has no editor or hooks and tolerates a missing leaf" do
    doc = change(page(), {:update, "a", %{"content" => "<script>"}})

    html =
      render_component(&BlockView.render/1, id: "preview", document: doc, registry: registry())

    assert html =~
             ~r/preview-content-s.*preview-content-g.*&lt;script&gt;.*preview-content-space/s

    refute html =~ ~r/<form|phx-|<button|<script>/

    missing =
      render_component(&BlockView.render/1,
        id: "p",
        document: doc,
        registry: Map.delete(registry(), "text")
      )

    assert missing =~ "Unavailable block"
  end
end
