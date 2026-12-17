defmodule BlockView.MediaHost do
  import Phoenix.LiveViewTest

  defmodule Endpoint do
    use Phoenix.Endpoint, otp_app: :block_view
    socket "/live", Phoenix.LiveView.Socket
  end

  defmodule Adapter do
    def options(_), do: [accept: ~w(.png), max_file_size: 1024]
    def authorize(_, _, _), do: :ok
    def upload(%{name: "error.png"}, _), do: {:error, :unavailable}

    def upload(file, context) do
      send(context.actor, {:stored, file.request_id, File.read!(file.path)})
      {:ok, %{kind: :image, source: {:url, "https://example.org/photo.png"}}}
    end
  end

  defmodule Host do
    use Phoenix.LiveView

    def mount(_, session, socket) do
      pairs =
        for id <- ~w(left right) do
          editor = BlockView.Editor.new(id, BlockView.Document.empty(), BlockView.builtins())

          media =
            BlockView.Media.new(session["adapter"], %{
              actor: session["pid"],
              document_id: id,
              editor_id: id,
              generation: 1
            })

          {%{editor | mode: :edit, panel: :menu}, media}
        end

      {:ok, assign(socket, pairs: pairs, pid: session["pid"])}
    end

    def render(assigns) do
      ~H"""
      <BlockView.editor
        :for={{editor, media} <- @pairs}
        editor={editor}
        media={media}
        show_toolbar={editor.id == "left"}
      />
      """
    end

    def handle_info(:switch_generation, socket) do
      pairs =
        for {editor, media} <- socket.assigns.pairs,
            do: {editor, put_in(media.context.generation, 2)}

      {:noreply, assign(socket, pairs: pairs)}
    end

    def handle_info({:block_view_media, id, generation, token, target, asset}, socket) do
      pairs =
        for {editor, media} <- socket.assigns.pairs do
          if editor.id == id do
            {:ok, commands} = BlockView.Media.Target.commands(target, editor, generation, asset)
            {BlockView.Editor.transact(editor, commands), media}
          else
            {editor, media}
          end
        end

      send(socket.assigns.pid, {:attached, id, token, asset})
      send_update(BlockView.Media.Picker, id: "bv-media-" <> id, result: {token, :ok})
      {:noreply, assign(socket, pairs: pairs)}
    end
  end

  @endpoint Endpoint
  def start_host(adapter) do
    ExUnit.Callbacks.start_supervised!({Phoenix.PubSub, name: __MODULE__.PubSub})
    Application.put_env(:block_view, Endpoint, pubsub_server: __MODULE__.PubSub)
    ExUnit.Callbacks.on_exit(fn -> Application.delete_env(:block_view, Endpoint) end)

    ExUnit.Callbacks.start_supervised!(
      {Endpoint,
       secret_key_base: String.duplicate("x", 64), live_view: [signing_salt: "test-pick-123456"]}
    )

    {:ok, view, _} =
      live_isolated(Phoenix.ConnTest.build_conn(), Host,
        session: %{"pid" => self(), "adapter" => adapter}
      )

    view
  end

  def open(view) do
    view |> element("#bv-media-left") |> render_hook("open_media", %{intent: "insert_after"})

    view
    |> render()
    |> LazyHTML.from_document()
    |> LazyHTML.query("#bv-media-left")
    |> LazyHTML.attribute("data-request-id")
    |> hd()
  end
end
