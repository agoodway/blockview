defmodule BlockView.Media.Picker do
  @moduledoc """
  Per-editor upload component. The host applies the server message to the
  current editor and acknowledges it with `send_update/2` and
  `result: {request_id, :ok | {:error, reason}}`.
  """
  use Phoenix.LiveComponent
  alias BlockView.Media.Target

  @impl true
  def mount(socket), do: {:ok, reset(socket)}

  defp reset(socket, status \\ nil) do
    assign(socket,
      stage: :closed,
      request_id: nil,
      target: nil,
      intent: nil,
      error: nil,
      status: status
    )
  end

  @impl true
  def update(
        %{result: {token, result}},
        %{assigns: %{stage: :applying, request_id: token}} = socket
      ) do
    case result do
      :ok -> {:ok, reset(socket, :applied)}
      {:error, reason} -> {:ok, fail(socket, reason)}
    end
  end

  def update(%{result: _}, socket), do: {:ok, socket}

  def update(
        %{selection: {token, asset}},
        %{assigns: %{stage: :library, request_id: token}} = socket
      ),
      do: {:ok, submit(socket, asset)}

  def update(%{selection: _}, socket), do: {:ok, socket}

  def update(%{editor: editor, media: media} = assigns, socket) do
    previous = socket.assigns[:media]

    socket =
      if previous && previous.context.generation != media.context.generation do
        socket |> cancel() |> reset()
      else
        socket
      end

    {:ok, socket |> assign(assigns) |> assign(:name, "media-" <> editor.id)}
  end

  @impl true
  def handle_event("open_media", params, socket) do
    if socket.assigns.stage == :closed do
      open(socket, intent(params), params)
    else
      {:reply, %{ok: false, reason: :busy},
       assign(socket, :status, "Finish or cancel the current request first.")}
    end
  end

  def handle_event("media_error", _, socket),
    do: {:noreply, assign(socket, :status, "Choose one file at a time.")}

  def handle_event("cancel", _, %{assigns: %{stage: stage}} = socket) when stage != :applying do
    {:noreply, socket |> cancel() |> reset(:cancelled)}
  end

  def handle_event("retry", _, %{assigns: %{stage: :failed}} = socket) do
    open(cancel(socket), socket.assigns.intent, %{})
  end

  def handle_event("library", _, %{assigns: %{stage: :upload} = a} = socket) do
    if a.can_list && a.uploads[a.name].entries == [] && can_list?(a.media) do
      {:noreply, assign(socket, stage: :library)}
    else
      {:noreply, socket}
    end
  end

  def handle_event(
        "upload",
        _,
        %{assigns: %{stage: :library, can_upload: true, media: media}} = socket
      ) do
    case media.adapter.authorize(media.context, :upload, nil) do
      :ok -> {:noreply, assign(socket, stage: :upload)}
      {:error, reason} -> {:noreply, assign(socket, can_upload: false, status: message(reason))}
    end
  end

  def handle_event("validate", _, %{assigns: %{stage: :upload}} = socket) do
    case socket.assigns.uploads[socket.assigns.name].errors do
      [{_, reason} | _] -> {:noreply, fail(socket, reason)}
      [] -> {:noreply, socket}
    end
  end

  def handle_event(_, _, socket), do: {:noreply, socket}

  defp intent(%{"intent" => "insert_after"} = p), do: {:insert_after, p["block_id"]}
  defp intent(%{"intent" => "replace", "block_id" => id}) when is_binary(id), do: {:replace, id}

  defp intent(%{"intent" => "append_gallery", "block_id" => id}) when is_binary(id),
    do: {:append_gallery, id}

  defp intent(_), do: nil

  @doc false
  def can_list?(%{adapter: adapter, context: context}) do
    function_exported?(adapter, :list, 3) && adapter.authorize(context, :list, nil) == :ok
  end

  defp open(socket, intent, params) do
    %{media: media, editor: editor} = socket.assigns
    context = media.context

    with true <- intent != nil && context.editor_id == editor.id,
         {:ok, target} <- Target.capture(editor, context.generation, intent) do
      token = BlockView.Document.new_id()
      upload = media.adapter.authorize(context, :upload, nil)
      can_list = params["upload_only"] != true && can_list?(media)

      socket =
        assign(socket,
          request_id: token,
          target: target,
          intent: intent,
          error: nil,
          status: nil,
          can_list: can_list
        )

      reply = %{ok: true, request_id: token}

      case upload do
        :ok ->
          opts =
            media.adapter.options(context)
            |> Keyword.merge(
              max_entries: 1,
              auto_upload: true,
              progress: &progress(&1, &2, &3, token)
            )

          socket =
            socket
            |> allow_upload(socket.assigns.name, opts)
            |> assign(
              stage: if(can_list && params["library"] == true, do: :library, else: :upload),
              can_upload: true
            )

          {:reply, reply, socket}

        {:error, _} when can_list ->
          {:reply, reply, assign(socket, stage: :library, can_upload: false)}

        {:error, reason} ->
          rejected(socket, reason)
      end
    else
      {:error, reason} -> rejected(socket, reason)
      false -> rejected(socket, :invalid)
    end
  end

  defp rejected(socket, reason),
    do: {:reply, %{ok: false, reason: reason}, reset(socket, message(reason))}

  defp cancel(%{assigns: %{uploads: uploads, name: name}} = socket) do
    Enum.reduce(uploads[name].entries, socket, fn entry, socket ->
      cancel_upload(socket, name, entry.ref)
    end)
  end

  defp cancel(socket), do: socket

  defp progress(name, entry, %{assigns: %{stage: :upload, request_id: token} = a} = socket, token) do
    cond do
      Enum.any?(upload_errors(a.uploads[name], entry), &match?({:writer_failure, _}, &1)) ->
        {:noreply, fail(socket, :unavailable)}

      entry.done? && !entry.cancelled? ->
        finish(socket, entry, token)

      true ->
        {:noreply, socket}
    end
  end

  defp progress(_, _, socket, _), do: {:noreply, socket}

  defp finish(socket, entry, token) do
    %{adapter: adapter, context: context} = socket.assigns.media

    case adapter.authorize(context, :upload, nil) do
      :ok ->
        case store(socket, entry, token) do
          {:ok, asset} -> {:noreply, submit(socket, asset)}
          {:error, reason} -> {:noreply, fail(socket, reason)}
        end

      {:error, reason} ->
        {:noreply, socket |> cancel() |> fail(reason)}
    end
  end

  defp store(socket, entry, token) do
    %{adapter: adapter, context: context} = socket.assigns.media

    consume_uploaded_entry(socket, entry, fn %{path: path} ->
      file = %{
        path: path,
        name: entry.client_name,
        mime: entry.client_type,
        size: entry.client_size,
        request_id: token
      }

      {:ok, adapter.upload(file, context)}
    end)
  end

  defp submit(%{assigns: a} = socket, asset) do
    id =
      case asset.source do
        {:asset, id} -> id
        {:url, _} -> nil
      end

    %{adapter: adapter, context: context} = a.media

    case adapter.authorize(context, :attach, id) do
      :ok ->
        send(
          self(),
          {:block_view_media, a.editor.id, context.generation, a.request_id, a.target, asset}
        )

        assign(socket, stage: :applying, status: "Adding media…")

      {:error, reason} ->
        fail(socket, reason)
    end
  end

  defp fail(socket, reason),
    do: assign(socket, stage: :failed, error: message(reason), status: nil)

  defp message(:too_large), do: "File too large. Choose a smaller file."
  defp message(:too_many_files), do: "Choose one file at a time."
  defp message(:forbidden), do: "You do not have permission to add this media."
  defp message(:stale), do: "The destination changed. Choose a new destination."
  defp message(:unavailable), do: "Media unavailable. Please try again."
  defp message(_), do: "Invalid media. Choose a supported file."

  @impl true
  def render(assigns) do
    ~H"""
    <div
      id={@id}
      data-bv-media-picker
      data-bv-media-applied={@status == :applied}
      data-bv-media-cancelled={@status == :cancelled}
      phx-target={@myself}
      data-request-id={@request_id}
      phx-hook="BlockViewMediaPicker"
    >
      <section :if={@stage != :closed} data-bv-media-panel aria-label="Add media" tabindex="-1">
        <.upload :if={@stage == :upload} upload={@uploads[@name]} id={@id} myself={@myself} />
        <button
          :if={
            @stage == :upload && @can_list &&
              @uploads[@name].entries == []
          }
          type="button"
          phx-click="library"
          phx-target={@myself}
        >Media library</button>
        <.live_component
          :if={@stage == :library}
          module={BlockView.Media.Library}
          id={"bv-library-" <> @editor.id}
          media={@media}
          picker_id={@id}
          request_id={@request_id}
        />
        <button
          :if={@stage == :library && @can_upload}
          type="button"
          phx-click="upload"
          phx-target={@myself}
        >Choose file</button>
        <p :if={@error} role="alert">{@error}</p>
        <button :if={@stage == :failed} type="button" phx-click="retry" phx-target={@myself}>Retry</button>
        <button type="button" disabled={@stage == :applying} phx-click="cancel" phx-target={@myself}>Cancel</button>
      </section>
      <div :if={is_binary(@status)} role="status" data-bv-media-status>{@status}</div>
    </div>
    """
  end

  defp upload(assigns) do
    ~H"""
    <form
      id={@id <> "-upload"}
      phx-target={@myself}
      phx-change="validate"
      phx-submit="validate"
      phx-auto-recover="ignore"
    >
      <label for={@upload.ref}>Choose file</label>
      <.live_file_input upload={@upload} data-bv-media-input />
      <small>{if @upload.accept == :any, do: "Any format", else: @upload.accept} · {limit(
        @upload.max_file_size
      )} maximum</small>
      <div :for={entry <- @upload.entries} role="status">
        {entry.client_name} · {entry.progress}%
        <progress value={entry.progress} max="100" aria-label="Upload progress"></progress>
      </div>
    </form>
    """
  end

  defp limit(bytes) when rem(bytes, 1_048_576) == 0, do: "#{div(bytes, 1_048_576)} MiB"
  defp limit(bytes), do: "#{bytes} bytes"
end
