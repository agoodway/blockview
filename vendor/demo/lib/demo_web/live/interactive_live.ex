defmodule DemoWeb.InteractiveLive do
  use DemoWeb, :live_view
  alias BlockView.{Codec, Editor, Registry}
  alias BlockView.Collections.Interactive
  alias Interactive.Form, as: Question

  defmodule Counter do
    use DemoWeb, :live_component

    @impl true
    def mount(socket), do: {:ok, assign(socket, count: 0)}

    @impl true
    def handle_event("cheer", _, socket), do: {:noreply, update(socket, :count, &(&1 + 1))}

    @impl true
    def render(assigns) do
      ~H"""
      <div id={@id}>
        <button type="button" phx-target={@myself} phx-click="cheer">Cheer</button>
        <output aria-live="polite">{@count} cheers</output>
      </div>
      """
    end
  end

  defmodule Widgets do
    use BlockView.Collections.Interactive.Embed, components: %{"Cheers" => Counter}
  end

  @impl true
  def mount(_, _, socket) do
    blocks = Map.put(Interactive.blocks(), "live_component", Widgets)
    {:ok, registry} = Registry.new(Map.merge(BlockView.builtins(), blocks))
    {:ok, document} = Codec.load(example(), registry)
    {:ok, assign(socket, editor: Editor.new("draft", document, registry), receipts: %{})}
  end

  defp example do
    %{
      "version" => 1,
      "blocks" => [
        %{
          "id" => "days",
          "type" => "tabs",
          "attrs" => %{
            "label" => "Weekend schedule",
            "items" => [
              %{
                "title" => "Saturday",
                "body" => "Meet the artists at the print studio from 10 to noon."
              },
              %{"title" => "Sunday", "body" => "Join the garden sketch walk at 2 pm."}
            ]
          }
        },
        %{
          "id" => "faq",
          "type" => "accordion",
          "attrs" => %{
            "label" => "Visiting the studio",
            "items" => [
              %{"title" => "What should I bring?", "body" => "We supply paper, ink and pencils."},
              %{"title" => "Is there a fee?", "body" => "All sessions are free."}
            ]
          }
        },
        %{
          "id" => "idea",
          "type" => "form",
          "attrs" => %{
            "prompt" => "What should we draw next?",
            "kind" => "textarea",
            "submit" => "Suggest a subject"
          }
        },
        %{"id" => "applause", "type" => "live_component", "attrs" => %{"component" => "Cheers"}}
      ]
    }
  end

  @impl true
  def handle_event("block_view:" <> _ = event, params, socket) do
    {:noreply, update(socket, :editor, &Editor.handle(&1, event, params))}
  end

  def handle_event("block_view_response", %{"scope" => scope, "block_id" => id} = params, socket)
      when scope in ["draft", "reader"] do
    block = Enum.find(socket.assigns.editor.document["blocks"], &(&1["id"] == id))

    case Question.response(scope, block, params) do
      {:ok, answer} ->
        {:noreply, put_receipt(socket, scope, "Received for #{id} — #{answer}")}

      {:error, _} ->
        {:noreply, put_receipt(socket, scope, "Please check your response.")}
    end
  end

  def handle_event(_, _, socket), do: {:noreply, socket}

  defp put_receipt(socket, scope, text), do: update(socket, :receipts, &Map.put(&1, scope, text))

  @impl true
  def render(assigns) do
    ~H"""
    <main class="workspace pair">
      <header class="masthead">
        <h1>Open studio weekend</h1>
        <.link href={~p"/editor"}>Main editor</.link>
      </header>
      <p>
        Edit the schedule in Draft, then try it in Visitor view. Reload to reset the examples and responses.
      </p>
      <div class="columns">
        <section class="sheet" aria-label="Author">
          <h2>Draft</h2>
          <BlockView.editor editor={@editor} />
          <p id="draft-receipt" role="status">{@receipts["draft"]}</p>
        </section>
        <section class="sheet" aria-label="Visitor">
          <h2>Visitor view</h2>
          <BlockView.render id="reader" document={@editor.document} registry={@editor.registry} />
          <p id="reader-receipt" role="status">{@receipts["reader"]}</p>
        </section>
      </div>
    </main>
    """
  end
end
