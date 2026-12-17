defmodule DemoWeb.UploadsLive do
  use DemoWeb, :live_view
  alias BlockView.{Document, Editor, Registry}
  alias Demo.Media
  alias BlockView.Blocks.Image

  defmodule EditableImage do
    @moduledoc false
    @behaviour BlockView.Block
    defdelegate metadata(), to: Image
    defdelegate defaults(), to: Image
    defdelegate settings(), to: Image

    def validate(%{"url" => "/uploads/files/" <> _} = attrs),
      do: DemoWeb.Blocks.UploadImage.validate(attrs)

    def validate(attrs), do: DemoWeb.Blocks.JournalImage.validate(attrs)

    def render(assigns) do
      Image.render(Phoenix.Component.assign(assigns, :upload_target, "#upload"))
    end
  end

  @impl true
  def mount(_, session, socket) do
    can_edit = Map.get(session, "can_edit", true) == true

    socket =
      assign(socket,
        can_edit: can_edit,
        gallery: false,
        replacing: nil,
        editor: new_editor(),
        error: nil,
        page_title: "Media uploads"
      )

    {:ok,
     if(can_edit,
       do: allow_upload(socket, :media, Keyword.put(Media.options(), :auto_upload, true)),
       else: socket
     )}
  end

  defp new_editor do
    {:ok, registry} =
      BlockView.builtins()
      |> Map.merge(BlockView.Collections.Media.blocks())
      |> Map.put("image", EditableImage)
      |> Registry.new()

    Editor.new("media", Document.empty(), registry)
    |> Editor.handle("block_view:toggle", %{"editor_id" => "media"})
  end

  @impl true
  def handle_event(_, _, %{assigns: %{can_edit: false}} = socket), do: {:noreply, socket}

  def handle_event("block_view:" <> _ = event, params, socket) do
    editor = Editor.handle(socket.assigns.editor, event, params)

    socket =
      if editor.mode == :view or
           (socket.assigns.replacing != nil and socket.assigns.replacing != selected_image(editor)),
         do: cancel_all(socket),
         else: socket

    {:noreply, assign(socket, editor: editor, error: nil)}
  end

  def handle_event("reset", _, socket) do
    Media.Store.clear()
    {:noreply, assign(cancel_all(socket), editor: new_editor(), gallery: false, error: nil)}
  end

  def handle_event("cancel", _, socket), do: {:noreply, assign(cancel_all(socket), :error, nil)}

  def handle_event("replace", %{"id" => id}, socket) do
    case selected_image(socket.assigns.editor) do
      {^id, _} = target ->
        {:noreply, assign(socket, replacing: target, gallery: false, error: nil)}

      _ ->
        {:noreply, assign(socket, :error, "Select an image to replace.")}
    end
  end

  def handle_event("insert_url", %{"url" => url}, socket) do
    editor = socket.assigns.editor

    with :edit <- editor.mode,
         true <- editor.errors == %{} and socket.assigns.replacing == nil,
         {[], []} <- uploaded_entries(socket, :media),
         false <- url == "",
         {:ok, _} <- DemoWeb.Blocks.JournalImage.validate(%{Image.defaults() | "url" => url}),
         %{errors: errors} = next when errors == %{} <-
           Editor.transact(editor, [{:insert, "image", nil, %{"url" => url}}]) do
      {:noreply, assign(socket, editor: next, error: nil)}
    else
      _ ->
        {:noreply,
         assign(
           socket,
           :error,
           "Cannot insert image. Check the URL and finish any pending upload."
         )}
    end
  end

  def handle_event("validate", params, socket),
    do: {:noreply, assign(socket, gallery: params["gallery"] == "true", error: nil)}

  def handle_event("insert", params, socket) do
    editor = socket.assigns.editor

    with :edit <- editor.mode,
         true <- editor.errors == %{},
         true <- params["replace_id"] == replacement_id(socket.assigns.replacing),
         [] <- socket.assigns.uploads.media.errors,
         {[_], []} <- uploaded_entries(socket, :media) do
      [result] =
        consume_uploaded_entries(socket, :media, fn %{path: path}, entry ->
          {:ok,
           insert(editor, path, entry, params["gallery"] == "true", socket.assigns.replacing)}
        end)

      case result do
        {:ok, editor} -> {:noreply, assign(socket, editor: editor, replacing: nil, error: nil)}
        {:error, message} -> {:noreply, assign(socket, :error, message)}
      end
    else
      _ -> {:noreply, assign(socket, :error, "Choose one valid file in edit mode.")}
    end
  end

  def handle_event(_, _, socket), do: {:noreply, socket}

  defp selected_image(%{mode: :edit, selected_id: id, document: document}) do
    case Enum.find(document["blocks"], &(&1["id"] == id)) do
      %{"type" => "image", "attrs" => %{"url" => url}} -> {id, url}
      _ -> nil
    end
  end

  defp selected_image(_), do: nil
  defp replacement_id({id, _}), do: id
  defp replacement_id(nil), do: nil

  defp insert(editor, path, entry, gallery, nil), do: Media.insert(editor, path, entry, gallery)

  defp insert(editor, path, entry, _, {id, _} = target) do
    with ^target <- selected_image(editor),
         {:ok, url} <- stage_replacement(path, entry),
         %{errors: errors} = next when errors == %{} <-
           Editor.transact(editor, [{:update, id, %{"url" => url}}]) do
      {:ok, next}
    else
      {:error, _} = failure -> failure
      _ -> {:error, "Choose a PNG or JPEG for the selected image."}
    end
  end

  defp stage_replacement(path, entry) do
    with true <- entry.client_type in ["image/png", "image/jpeg"],
         {:ok, staged} <- Media.insert(new_editor(), path, entry, false),
         [%{"type" => "image", "attrs" => %{"url" => url}}] <- staged.document["blocks"] do
      {:ok, url}
    end
  end

  defp cancel_all(socket) do
    Enum.reduce(socket.assigns.uploads.media.entries, socket, &cancel_upload(&2, :media, &1.ref))
    |> assign(:replacing, nil)
  end

  defp message(:too_large), do: "File exceeds 5 MiB."
  defp message(:too_many_files), do: "Choose one file at a time."
  defp message(:not_accepted), do: "Unsupported file type."
  defp message(_), do: "Upload failed. Please try again."

  @impl true
  def render(assigns) do
    ~H"""
    <main class="bv-uploads" data-bv data-bv-local-image="/images/kalsoy.png">
      <header class="bv-media-row">
        <h1>Media uploads</h1>
        <button :if={@can_edit} phx-click="reset">Reset and remove files</button>
      </header>
      <p>
        Anyone with a file link can open it until you reset or disconnect. Reloading clears this draft.
      </p>
      <dialog
        :if={@can_edit && @editor.mode == :edit}
        class="bv-upload-sheet"
        open
        aria-labelledby="upload-title"
      >
        <form
          id="upload"
          data-active={to_string(!!@replacing || !!@error || @uploads.media.entries != [])}
          phx-hook="BVUpload"
          tabindex="-1"
          phx-change="validate"
          phx-submit="insert"
        >
          <input :if={@replacing} type="hidden" name="replace_id" value={replacement_id(@replacing)} />
          <div class="bv-media-row">
            <h2 id="upload-title">
              {if @replacing, do: "Replace selected image", else: "Add media"}
            </h2>
            <button
              :if={@replacing || @error || @uploads.media.entries != []}
              type="button"
              phx-click="cancel"
            >
              Cancel upload
            </button>
          </div>
          <div class="bv-media-drop" phx-drop-target={@uploads.media.ref}>
            <Image.image_icon />
            <strong>{if @replacing, do: "Drop an image here", else: "Drop a file here"}</strong>
            <span id="upload-policy">{if @replacing,
              do: "PNG or JPEG",
              else: "PNG, JPEG, WAV, MP4 or PDF"} up to 5 MiB</span>
            <div class="bv-media-row">
              <label class="bv-media-primary">
                {if @uploads.media.entries == [], do: "Choose file", else: "Choose another"}
                <.live_file_input
                  upload={@uploads.media}
                  accept={if @replacing, do: ".png,.jpg,.jpeg", else: @uploads.media.accept}
                  aria-describedby="upload-policy"
                />
              </label>
              <button :if={!@replacing && @uploads.media.entries == []} type="button" data-media-url>From URL</button>
            </div>
          </div>
          <Image.source_dialog id="upload-source" replacing={false} />
          <label :if={!@replacing} class="bv-upload-gallery">
            <input type="checkbox" name="gallery" value="true" checked={@gallery} />
            Add image to the selected gallery or start a new one
          </label>
          <div :for={entry <- @uploads.media.entries} class="bv-upload-entry">
            <div class="bv-media-row">
              <.live_img_preview
                :if={entry.valid? && entry.client_type in ["image/png", "image/jpeg"]}
                entry={entry}
                alt="Selected image preview"
              />
              <b>{entry.client_name}</b>
            </div>
            <progress :if={entry.valid?} aria-label="Upload progress" value={entry.progress} max="100">{entry.progress}%</progress>
            <div :if={entry.valid?} class="bv-media-row">
              <span aria-hidden="true">{if entry.done?,
                do: "100% · Ready",
                else: "#{entry.progress}% · Uploading"}</span>
              <span class="bv-upload-announcement" role="status">
                {if entry.done?,
                  do: "Ready to insert",
                  else: "Uploading · #{div(entry.progress, 25) * 25}%"}
              </span>
              <button
                type="submit"
                class="bv-media-primary"
                disabled={!entry.done? || @uploads.media.errors != [] || @editor.errors != %{}}
              >
                {cond do
                  @error -> "Retry"
                  @replacing -> "Replace image"
                  true -> "Upload and insert"
                end}
              </button>
            </div>
            <p :for={error <- upload_errors(@uploads.media, entry)} role="alert">{message(error)}</p>
          </div>
          <p :for={error <- upload_errors(@uploads.media)} role="alert">{message(error)}</p>
          <p :if={@error} role="alert">{@error}</p>
          <button :if={@error && @uploads.media.entries == []} type="button" data-retry hidden>Retry</button>
        </form>
      </dialog>
      <BlockView.editor :if={@can_edit} editor={@editor} />
      <p :if={!@can_edit}>Uploads require edit access.</p>
    </main>
    """
  end
end
