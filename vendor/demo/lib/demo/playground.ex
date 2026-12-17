defmodule Demo.Playground do
  alias BlockView.{Document, Editor, Operations}

  @workshop Map.new(Demo.WritingGallery.document()["blocks"], &{&1["type"], &1["attrs"]})
  @samples %{
    "heading" => %{"content" => "Walking above the sea"},
    "byline" => %{"name" => "Elin Moss"},
    "live_component" => %{"component" => "Cheers"},
    "text" => %{
      "content" =>
        "At low tide, the creek is a silver thread through the cordgrass. A pair of egrets waits at the bend."
    },
    "callout" => %{
      "content" => "The boardwalk opens at sunrise. Bring binoculars for the heron rookery."
    }
  }

  def sandbox do
    editing("sandbox", Demo.Journal.document(), Demo.Catalog.journal_registry())
  end

  def try_in_sandbox(editor, specimen) do
    editor = if editor.mode == :edit, do: editor, else: toggle(editor)
    document = with_registry_defaults(specimen.document, editor.registry)
    Editor.transact(editor, [{:paste, document, nil}])
  end

  defp with_registry_defaults(document, registry) do
    update_in(document, ["blocks", Access.all()], fn block ->
      defaults = registry[block["type"]].defaults()
      %{block | "attrs" => Map.merge(defaults, block["attrs"])}
    end)
  end

  def specimen("column", registry) do
    {:ok, doc} = Operations.apply(Document.empty(), {:insert, "columns", nil}, registry)
    [parent] = doc["blocks"]

    {:ok, doc} =
      Operations.apply(doc, {:insert_into, "column", {parent["id"], "columns"}}, registry)

    specimen_editor(doc, registry)
  end

  def specimen(type, registry) do
    {:ok, document} = Operations.apply(Document.empty(), {:insert, type, nil}, registry)
    [block] = document["blocks"]
    patch = @samples[type] || @workshop[type] || %{}
    {:ok, document} = Operations.apply(document, {:update, block["id"], patch}, registry)
    specimen_editor(document, registry)
  end

  defp specimen_editor(document, registry) do
    block = List.last(Document.entries(document)).block

    Editor.handle(editing("specimen", document, registry), "block_view:select", %{
      "editor_id" => "specimen",
      "id" => block["id"]
    })
  end

  def editing(id, document, registry) do
    Editor.new(id, document, registry) |> toggle()
  end

  defp toggle(editor), do: Editor.handle(editor, "block_view:toggle", %{"editor_id" => editor.id})
end
