defmodule DemoWeb.JournalLive do
  use DemoWeb, :live_view
  alias BlockView.{Codec, Editor}
  alias Demo.{Catalog, Journal, Store}

  @impl true
  def mount(params, session, socket) do
    id = Map.fetch!(params, "id")
    registry = Catalog.journal_registry()
    saved = Store.get({:journal, id})
    template = params["blank"] != "1"

    initial =
      cond do
        saved -> JSON.decode!(saved)
        template -> Journal.document()
        true -> Journal.blank()
      end

    {:ok, doc} = Codec.load(initial, registry)
    blank = !template && is_nil(saved)
    can_edit = Map.get(session, "can_edit", true) == true
    editor = Editor.new("journal", doc, registry)
    editor = if can_edit, do: %{editor | mode: :edit}, else: editor

    editor =
      if can_edit && blank,
        do:
          Editor.handle(editor, "block_view:select", %{
            "editor_id" => "journal",
            "id" => "heading"
          }),
        else: editor

    socket =
      assign(socket,
        editor: editor,
        doc_id: id,
        saved: saved,
        page_title: "Field notes",
        can_edit: can_edit,
        preview: !can_edit,
        width: "desktop",
        theme: "light",
        timer: nil,
        template: template,
        status: if(blank, do: :draft, else: :saved)
      )

    {:ok, socket}
  end

  @impl true
  def handle_event("theme", %{"theme" => theme}, socket) when theme in ~w(light dark),
    do: {:noreply, assign(socket, theme: theme)}

  def handle_event("width", %{"width" => width}, socket) when width in ~w(desktop tablet phone),
    do: {:noreply, assign(socket, width: width)}

  def handle_event("block_view_response", params, socket) do
    scope = if socket.assigns.preview, do: "journal-preview", else: "journal"
    DemoWeb.Responses.submit(socket, params, %{scope => socket.assigns.editor.document})
  end

  def handle_event(_, _, %{assigns: %{can_edit: false}} = socket), do: {:noreply, socket}

  def handle_event(action, _, %{assigns: %{editor: %{errors: errors}}} = socket)
      when action in ["save", "new", "copy_draft", "preview"] and map_size(errors) > 0,
      do: {:noreply, socket}

  def handle_event("preview", params, socket) do
    {:noreply,
     assign(socket,
       preview: !socket.assigns.preview,
       receipt: nil,
       width: if(params["tablet"], do: "tablet", else: "desktop")
     )}
  end

  def handle_event("save", _, socket), do: {:noreply, save(socket)}

  def handle_event("copy_draft", _, socket) do
    id = Journal.new_id()
    Store.put({:journal, id}, JSON.encode!(socket.assigns.editor.document))
    query = if socket.assigns.template, do: %{}, else: %{"blank" => "1"}
    {:noreply, push_navigate(socket, to: ~p"/journal/#{id}?#{query}")}
  end

  def handle_event("new", params, socket) do
    socket = save(socket)

    if socket.assigns.status == :conflict do
      {:noreply, socket}
    else
      query = if params["blank"], do: %{"blank" => "1"}, else: %{}
      {:noreply, push_navigate(socket, to: ~p"/journal/#{Journal.new_id()}?#{query}")}
    end
  end

  def handle_event("block_view:" <> _ = event, params, %{assigns: %{preview: false}} = socket) do
    previous = socket.assigns.editor
    editor = edit(previous, event, params)
    socket = assign(socket, editor: editor)

    cond do
      editor.errors != %{} ->
        {:noreply, cancel_timer(socket)}

      socket.assigns.status == :conflict ->
        {:noreply, socket}

      previous.document === editor.document and previous.errors == %{} ->
        {:noreply, socket}

      Editor.dirty?(editor) ->
        {:noreply, schedule(socket)}

      !socket.assigns.template and is_nil(socket.assigns.saved) ->
        {:noreply, assign(cancel_timer(socket), status: :draft)}

      true ->
        {:noreply, assign(cancel_timer(socket), status: :saved)}
    end
  end

  def handle_event(_, _, socket), do: {:noreply, socket}

  @impl true
  def handle_info({:timeout, ref, :autosave}, %{assigns: %{timer: ref}} = socket),
    do: {:noreply, save(assign(socket, timer: nil))}

  def handle_info({:timeout, _, :autosave}, socket), do: {:noreply, socket}

  defp edit(
         %{
           document: %{
             "blocks" => [
               %{"type" => "heading", "id" => "heading", "attrs" => %{"content" => title}},
               %{"type" => "text", "id" => "text", "attrs" => %{"content" => ""}}
             ]
           }
         } = editor,
         "block_view:split" = event,
         %{"id" => "heading", "before" => before, "after" => ""} = params
       ) do
    if BlockView.Writing.plain(title) == before,
      do: Editor.handle(editor, "block_view:select", %{params | "id" => "text"}),
      else: Editor.handle(editor, event, params)
  end

  defp edit(editor, event, params), do: Editor.handle(editor, event, params)

  defp cancel_timer(socket) do
    if socket.assigns.timer, do: Process.cancel_timer(socket.assigns.timer)
    assign(socket, timer: nil)
  end

  defp schedule(socket) do
    socket = cancel_timer(socket)
    timer = :erlang.start_timer(600, self(), :autosave)
    assign(socket, status: :saving, timer: timer)
  end

  defp save(socket) do
    %{editor: editor, doc_id: id, saved: saved} = socket.assigns

    socket = cancel_timer(socket)

    if editor.errors == %{} and Editor.dirty?(editor) do
      bytes = JSON.encode!(editor.document)

      case Store.compare_and_put({:journal, id}, saved, bytes) do
        :ok -> assign(socket, saved: bytes, editor: Editor.mark_saved(editor), status: :saved)
        :conflict -> assign(socket, status: :conflict)
      end
    else
      socket
    end
  end

  defp icon(assigns) do
    paths = %{
      "page" => "M6 3h8l4 4v14H6z M14 3v5h4 M9 12h6 M9 16h4",
      "chevron" => "m9 6 6 6-6 6",
      "undo" => "M9 5 3 11l6 6 M3 11h11q7 0 7 8",
      "redo" => "M15 5l6 6-6 6 M21 11H10q-7 0-7 8",
      "check" => "m4 12 5 5L20 6",
      "monitor" => "M3 4h18v13H3z M12 17v4 M8 21h8",
      "pencil" => "M3 21l4.5-1L21 6.5 17.5 3 4 16.5 3 21z M14.5 6l3.5 3.5",
      "eye" => "M2 12Q12 -3 22 12Q12 27 2 12z M15 12a3 3 0 1 1-6 0 3 3 0 1 1 6 0",
      "more" => "M5 12h.5 M12 12h.5 M19 12h.5",
      "plus" => "M12 5v14M5 12h14"
    }

    assigns = assign(assigns, :d, Map.fetch!(paths, assigns.name))

    ~H"""
    <svg
      aria-hidden="true"
      viewBox="0 0 24 24"
      width="18"
      height="18"
      fill="none"
      stroke="currentColor"
      stroke-width="1.75"
      stroke-linecap="round"
      stroke-linejoin="round"
    ><path d={@d} /></svg>
    """
  end
end
