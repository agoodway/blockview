defmodule DemoWeb.ThemesLive do
  use DemoWeb, :live_view
  alias BlockView.{Codec, Document, Editor}
  alias Demo.{Catalog, Journal, Publications}

  @draft "theme-draft"

  @impl true
  def mount(_, session, socket) do
    registry = Catalog.journal_registry()
    {:ok, document} = Codec.load(sample(registry), registry)
    can_edit = Map.get(session, "can_edit", true) == true
    editor = Editor.new(@draft, document, registry)
    editor = if can_edit, do: %{editor | mode: :edit}, else: editor

    {:ok,
     assign(socket,
       page_title: "Publishing themes",
       can_edit: can_edit,
       editor: editor,
       readers: Publications.all(),
       receipt: nil,
       receipt_scope: nil
     )}
  end

  @impl true
  def handle_event(
        "block_view:" <> _ = event,
        %{"editor_id" => @draft} = params,
        %{assigns: %{can_edit: true}} = socket
      ) do
    {:noreply, update(socket, :editor, &Editor.handle(&1, event, params))}
  end

  def handle_event("block_view_response", %{"scope" => scope} = params, socket) do
    %{editor: editor, readers: readers} = socket.assigns
    documents = Map.new(readers, &{"reader-" <> &1.key, editor.document})
    editing_target = editor.mode == :edit and editor.selected_id == params["block_id"]

    documents =
      if editing_target, do: documents, else: Map.put(documents, @draft, editor.document)

    if Map.has_key?(documents, scope) do
      DemoWeb.Responses.submit(assign(socket, :receipt_scope, scope), params, documents)
    else
      {:noreply, socket}
    end
  end

  def handle_event(_, _, socket), do: {:noreply, socket}

  defp sample(registry) do
    journal = Journal.document()
    intro = Enum.map(~w(heading text image), &Document.find(journal, &1))
    nested = Map.put(Document.find(journal, "trail"), "id", "nested")
    section = block(registry, "section", "section", %{})
    section = Map.put(section, "slots", %{"content" => [nested], "footer" => []})

    tabs =
      block(registry, "tabs", "tabs", %{
        "label" => "Planning the walk",
        "items" => [
          %{"title" => "Ferry", "body" => "Take the morning ferry from Klaksvík to Syðradalur."},
          %{
            "title" => "Trail",
            "body" => "Follow the path north from Trøllanes to the lighthouse."
          }
        ]
      })

    ask = block(registry, "ask", "form", %{"prompt" => "Where should we walk next?"})
    applause = block(registry, "applause", "live_component", %{"component" => "Cheers"})
    %{"version" => 2, "blocks" => intro ++ [section, tabs, ask, applause]}
  end

  defp block(registry, id, type, attrs) do
    defaults = Map.fetch!(registry, type).defaults()
    %{"id" => id, "type" => type, "attrs" => Map.merge(defaults, attrs)}
  end
end
