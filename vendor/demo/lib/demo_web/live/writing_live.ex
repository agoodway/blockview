defmodule DemoWeb.WritingLive do
  use DemoWeb, :live_view
  alias BlockView.{Editor, Writing}

  @impl true
  def mount(_, session, socket) do
    registry = Demo.Catalog.writing_registry()
    editor = Editor.new("writer", Demo.Documents.seed(), registry)
    can_edit = Map.get(session, "can_edit", true) == true

    editor =
      if can_edit,
        do:
          Editor.handle(%{editor | mode: :edit}, "block_view:select", %{
            "editor_id" => editor.id,
            "id" => "a"
          }),
        else: editor

    {:ok, assign(socket, editor: editor, can_edit: can_edit, page_title: "Writing")}
  end

  @impl true
  def handle_event("block_view_response", params, socket) do
    documents = %{"writer" => socket.assigns.editor.document}
    DemoWeb.Responses.submit(socket, params, documents)
  end

  def handle_event("block_view:" <> _ = event, params, %{assigns: %{can_edit: true}} = socket) do
    {:noreply, update(socket, :editor, &Editor.handle(&1, event, params))}
  end

  def handle_event(_, _, socket), do: {:noreply, socket}

  @impl true
  def render(assigns) do
    ~H"""
    <main class="workspace">
      <header class="masthead">
        <h1>Writing</h1>
        <.link href={~p"/editor"}>Standard editor</.link>
      </header>
      <section class="sheet">
        <%= if @can_edit do %>
          <p>
            Press / in an empty block, type ## then Space for a heading, or select text to format it.
          </p>
          <Writing.editor editor={@editor} sortable={true} />
        <% else %>
          <BlockView.render id="writer" document={@editor.document} registry={@editor.registry} />
        <% end %>
      </section>
      <footer>Enter splits a block. Shift + Enter adds a line. Reload to reset.</footer>
      <DemoWeb.Responses.receipt message={assigns[:receipt]} />
    </main>
    """
  end
end
