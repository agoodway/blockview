defmodule DemoWeb.PersistenceLive do
  use DemoWeb, :live_view

  alias BlockView.{Editor, Media, Storage}
  alias BlockView.Media.{Picker, Source, Target}
  alias Demo.Media.Durable
  alias BlockView.Storage.{Lifecycle, Session}
  alias Demo.{Catalog, Persistence}
  alias Demo.Persistence.{History, Page, Repo}

  @impl true
  def mount(params, session, socket) do
    slug = Map.get(params, "id", "main")
    can_edit = Map.get(session, "can_edit", true) == true

    socket =
      assign(socket,
        page_title: "SQLite documents",
        slug: slug,
        can_edit: can_edit,
        actor: if(can_edit, do: {:author, session["media_nonce"]}, else: :reader),
        can_publish: can_edit and Map.get(session, "can_publish", can_edit) == true,
        theme: "light",
        reader: nil,
        receipt: nil,
        draft: nil,
        export: nil,
        message: nil
      )

    cond do
      !Process.whereis(Repo) ->
        {:ok,
         assign(socket, message: "Start the demo with BLOCK_VIEW_SQLITE=1 to enable SQLite.")}

      not (is_binary(slug) and Regex.match?(~r/\A[a-zA-Z0-9_-]{1,80}\z/, slug)) ->
        {:ok, assign(socket, message: "Invalid document ID.")}

      can_edit ->
        {:ok, reopen(socket)}

      true ->
        case History.published(slug) do
          {:ok, document, number} ->
            {:ok,
             assign(socket,
               reader: %{
                 document: document,
                 number: number,
                 media_urls: Durable.document_urls(document, %{actor: :reader, document_id: slug})
               }
             )}

          {:error, _} ->
            {:ok, assign(socket, message: "This page is unavailable.")}
        end
    end
  end

  defp reopen(socket) do
    case Persistence.open_draft(socket.assigns.slug) do
      {:ok, document, head} ->
        install_draft(socket, document, head)

      {:error, _} ->
        assign(socket, message: "Unable to open the saved document. No changes were made.")
    end
  end

  defp install_draft(socket, document, head) do
    %{draft: previous, slug: slug} = socket.assigns

    options =
      if previous do
        Session.cancel(previous)
        [notify: previous.notify, autosave: previous.autosave]
      else
        [notify: fn event -> Phoenix.PubSub.broadcast(Demo.PubSub, "page:" <> slug, event) end]
      end

    editor = Editor.new("main", document, Catalog.writing_registry())

    socket
    |> assign(
      draft: Session.new(editor, head.revision, options),
      head: head,
      entries: [],
      next_cursor: nil,
      preview: nil,
      notice: nil,
      message: nil,
      receipt: nil,
      export: nil
    )
    |> install_media()
    |> refresh_history()
  end

  defp install_media(socket) do
    %{slug: slug, actor: actor, draft: draft} = socket.assigns

    media =
      Media.new(Durable, %{
        document_id: slug,
        editor_id: draft.editor.id,
        generation: make_ref(),
        actor: actor
      })

    socket
    |> assign(media: media, completed: MapSet.new(), media_refs: nil)
    |> update_draft(draft)
  end

  defp update_draft(socket, draft) do
    refs = Source.references(draft.editor.document)
    socket = assign(socket, draft: draft, message: nil, notice: nil, export: nil)

    if refs == socket.assigns.media_refs do
      socket
    else
      urls = Durable.resolve(Enum.map(refs, &elem(&1, 0)), socket.assigns.media.context)
      assign(socket, media_urls: urls, media_refs: refs)
    end
  end

  defp validate_changes(assigns, document) do
    refs = Source.references(document)

    if refs == assigns.media_refs,
      do: :ok,
      else: Durable.validate_pairs(refs, assigns.media.context)
  end

  defp refresh_history(socket) do
    %{slug: slug, head: head} = socket.assigns

    case History.list(slug, head.draft_number + 1) do
      {:ok, entries, cursor} ->
        # While previewing, keep earlier pages and their cursor across autosaves.
        if socket.assigns.preview && cursor && socket.assigns.preview.number < cursor do
          all = Enum.uniq_by(entries ++ socket.assigns.entries, & &1.number)
          assign(socket, entries: all, history_error: false)
        else
          assign(socket, entries: entries, next_cursor: cursor, history_error: false)
        end

      {:error, _} ->
        assign(socket, history_error: true)
    end
  end

  defp response_documents(%{reader: %{number: number}, slug: slug}) do
    case History.published(slug) do
      {:ok, document, ^number} -> %{"main" => document}
      _ -> %{}
    end
  end

  defp response_documents(%{draft: %{editor: %{mode: :view, document: document}}}),
    do: %{"main" => document}

  defp response_documents(_), do: %{}

  @impl true
  def handle_event("block_view_response", params, socket) do
    DemoWeb.Responses.submit(socket, params, response_documents(socket.assigns))
  end

  def handle_event(_, _, %{assigns: %{can_edit: false}} = socket), do: {:noreply, socket}
  def handle_event(_, _, %{assigns: %{draft: nil}} = socket), do: {:noreply, socket}

  def handle_event("block_view:" <> _ = event, params, socket) do
    case Session.handle(
           socket.assigns.draft,
           event,
           params,
           &validate_changes(socket.assigns, &1)
         ) do
      {:ok, draft} ->
        {:noreply, update_draft(socket, draft)}

      {:error, _} ->
        {:noreply, assign(socket, message: "This media is unavailable for this document.")}
    end
  end

  def handle_event("toggle_theme", _, socket) do
    {:noreply, update(socket, :theme, &if(&1 == "light", do: "dark", else: "light"))}
  end

  def handle_event("save", _, socket) do
    {:noreply, save(socket, :manual)}
  end

  def handle_event("toggle_autosave", _, socket) do
    draft = socket.assigns.draft
    draft = if draft.autosave, do: %{Session.cancel(draft) | autosave: false}, else: resume(draft)
    {:noreply, assign(socket, draft: draft)}
  end

  def handle_event("retry_history", _, socket), do: {:noreply, refresh_history(socket)}

  def handle_event("older_versions", _, %{assigns: %{next_cursor: cursor}} = socket)
      when is_integer(cursor) do
    case History.list(socket.assigns.slug, cursor) do
      {:ok, entries, next_cursor} ->
        all = Enum.uniq_by(socket.assigns.entries ++ entries, & &1.number)
        {:noreply, assign(socket, entries: all, next_cursor: next_cursor, notice: nil)}

      {:error, _} ->
        {:noreply, assign(socket, notice: "Older versions are unavailable. Try again.")}
    end
  end

  def handle_event("preview_version", params, socket) do
    with number when is_integer(number) <- displayed_number(socket, params),
         {:ok, document, ^number} <- History.fetch(socket.assigns.slug, number) do
      {:noreply,
       assign(socket,
         preview: %{
           number: number,
           document: document,
           media_urls: Durable.document_urls(document, socket.assigns.media.context)
         },
         notice: nil
       )}
    else
      _ -> {:noreply, assign(socket, preview: nil, notice: "This version is unavailable.")}
    end
  end

  def handle_event("close_preview", _, socket) do
    {:noreply, assign(socket, preview: nil, notice: nil)}
  end

  def handle_event(event, params, socket) when event in ~w(publish unpublish restore_version) do
    %{draft: draft, head: head, can_publish: can_publish} = socket.assigns

    action =
      case event do
        "publish" when can_publish ->
          if params["number"] == to_string(head.draft_number), do: :publish

        "unpublish" when can_publish ->
          :unpublish

        "restore_version" ->
          number = displayed_number(socket, params)
          if is_integer(number) and number < head.draft_number, do: {:restore, number}

        _ ->
          nil
      end

    if action && ready?(draft) && params["revision"] == to_string(head.revision) do
      {:noreply, transition(socket, action)}
    else
      {:noreply, assign(socket, notice: "Check the current draft and try again.")}
    end
  end

  def handle_event("copy_draft", _, %{assigns: %{draft: %{error: :stale} = draft}} = socket)
      when draft.editor.errors == %{} do
    slug = BlockView.Document.new_id()

    case Persistence.copy(socket.assigns.slug, slug, draft.editor.document) do
      {:ok, _} ->
        {:noreply, push_navigate(socket, to: ~p"/persistence?id=#{slug}")}

      {:error, _} ->
        {:noreply, assign(socket, message: "Could not save a copy. Your draft is still here.")}
    end
  end

  def handle_event("reload", _, socket), do: {:noreply, reopen(socket)}

  def handle_event("import", %{"json" => bytes}, socket) do
    case Session.import_json(
           socket.assigns.draft,
           bytes,
           Page.storage(),
           &Durable.validate_refs(&1, socket.assigns.media.context)
         ) do
      {:ok, draft} ->
        {:noreply, socket |> assign(draft: draft) |> install_media()}

      {:error, _} ->
        {:noreply,
         assign(socket,
           message: "Import failed. Check the schema and blocks. Your draft is unchanged."
         )}
    end
  end

  def handle_event("export", _, socket) do
    editor = socket.assigns.draft.editor

    case Storage.export_json(editor.document, editor.registry, Page.storage()) do
      {:ok, bytes} ->
        {:noreply, assign(socket, export: bytes, message: nil)}

      {:error, _} ->
        {:noreply, assign(socket, message: "Cannot export this draft. Check its size.")}
    end
  end

  def handle_event(_, _, socket), do: {:noreply, socket}

  @impl true
  def handle_info({:timeout, ref, :block_view_save}, %{assigns: %{draft: %Session{}}} = socket)
      when is_reference(ref), do: {:noreply, save(socket, ref)}

  def handle_info({:timeout, _, :block_view_save}, socket), do: {:noreply, socket}

  def handle_info(
        {:block_view_media, editor_id, generation, request, target, asset},
        %{assigns: %{media: media, can_edit: true} = a} = socket
      ) do
    if editor_id == a.draft.editor.id and generation == media.context.generation and
         not MapSet.member?(a.completed, request) do
      socket = assign(socket, completed: MapSet.put(a.completed, request))

      case apply_asset(a, target, asset) do
        {:ok, draft} ->
          send_update(Picker, id: "bv-media-" <> editor_id, result: {request, :ok})
          {:noreply, update_draft(socket, draft)}

        {:error, _} = error ->
          send_update(Picker, id: "bv-media-" <> editor_id, result: {request, error})
          {:noreply, socket}
      end
    else
      {:noreply, socket}
    end
  end

  def handle_info({:block_view_media, _, _, _, _, _}, socket), do: {:noreply, socket}

  defp apply_asset(
         %{media: media, draft: draft},
         target,
         %{source: {:asset, id}, kind: kind} = asset
       ) do
    with :ok <- Durable.authorize(media.context, :attach, id),
         :ok <- Durable.validate_pairs([{id, kind}], media.context),
         {:ok, commands} <- Target.commands(target, draft.editor, media.context.generation, asset) do
      Session.transact(draft, commands)
    end
  end

  defp apply_asset(_, _, _), do: {:error, :invalid}

  defp resume(draft) do
    draft = %{draft | autosave: 750}

    if Session.dirty?(draft) and draft.editor.errors == %{} and draft.error != :stale do
      %{draft | timer: :erlang.start_timer(draft.autosave, self(), :block_view_save)}
    else
      draft
    end
  end

  defp save(socket, reason) do
    %{draft: draft, head: head, slug: slug} = socket.assigns
    writer = &Persistence.save(slug, &1, &2)

    saved =
      case reason do
        :manual when draft.revision == 0 ->
          # A deliberate first save may create an empty page.
          Session.save(%{draft | saved: nil}, writer)

        :manual ->
          Session.save(draft, writer)

        ref ->
          Session.timeout(draft, ref, writer)
      end

    if saved.revision == head.revision do
      saved = if saved.saved == nil, do: %{saved | saved: draft.saved}, else: saved
      assign(socket, draft: saved)
    else
      revision = saved.revision
      {:ok, %{revision: ^revision} = next} = Lifecycle.next(head, :save)
      socket |> assign(draft: saved, head: next, notice: nil) |> refresh_history()
    end
  end

  defp ready?(draft) do
    draft.revision > 0 and draft.error == nil and draft.editor.errors == %{} and
      not Session.dirty?(draft)
  end

  defp displayed_number(socket, params) do
    Enum.find_value(socket.assigns.entries, fn entry ->
      if params["number"] == to_string(entry.number), do: entry.number
    end)
  end

  defp transition(socket, action) do
    %{slug: slug, head: head, draft: draft} = socket.assigns

    case Persistence.transition(slug, head, action) do
      {:ok, document, next} when action not in [:publish, :unpublish] ->
        draft.notify.({:save, document, next.revision})

        socket
        |> install_draft(document, next)
        |> assign(notice: "Restored as version #{next.draft_number}.")

      {:ok, _, next} ->
        notice =
          if action == :publish,
            do: "Published version #{next.draft_number}.",
            else: "Page taken offline."

        assign(socket, head: next, draft: %{draft | revision: next.revision}, notice: notice)

      {:error, :stale} ->
        assign(socket, draft: %{Session.cancel(draft) | error: :stale}, notice: nil)

      {:error, _} ->
        assign(socket, notice: "Could not update this page. Your draft is unchanged.")
    end
  end

  @impl true
  def render(assigns) do
    ~H"""
    <main class={["workspace", @draft && "draft-workspace"]}>
      <header class="masthead">
        <h1>SQLite documents</h1>
        <span :if={@draft} role="status">
          Revision {@draft.revision} · {status(@draft)}
        </span>
      </header>
      <p :if={@message} role="alert">{@message}</p>
      <section :if={@draft} id="sheet-main" class="sheet" aria-label="Document">
        <div :if={@draft.error == :stale} role="alert">
          Another tab saved a newer revision. Autosave is paused.
          Save a separate copy or export your draft before reloading.
          <button phx-click="copy_draft" disabled={@draft.editor.errors != %{}}>Save my copy</button>
          <button phx-click="reload">Discard draft and reload</button>
        </div>
        <p :if={@draft.error && @draft.error != :stale} role="alert">
          Save failed. Your draft is still here. Try saving again.
        </p>
        <BlockView.editor
          editor={@draft.editor}
          media={@media}
          media_urls={@media_urls}
          sortable={true}
          theme={@theme}
          on_toggle_theme="toggle_theme"
        />
        <div class="draft-actions">
          <button
            id="save"
            phx-click="save"
            disabled={
              @draft.error == :stale or @draft.editor.errors != %{} or
                (@draft.revision > 0 and !Session.dirty?(@draft))
            }
          >
            Save now
          </button>
          <button phx-click="toggle_autosave">{if @draft.autosave,
            do: "Turn off autosave",
            else: "Turn on autosave"}</button>
          <button phx-click="export">Export draft</button>
        </div>
        <label :if={@export}>
          Copy document JSON <textarea readonly rows="6" id="export">{@export}</textarea>
        </label>
        <details>
          <summary>Import JSON</summary>
          <form id="import" phx-submit="import">
            <label>Document JSON (up to 1 MiB)<textarea name="json" required rows="6"></textarea></label>
            <p>
              Import replaces your draft. {if @draft.autosave,
                do: "Autosave is on.",
                else: "Use Save now to keep it."}
            </p>
            <button>Replace draft</button>
          </form>
        </details>
      </section>
      <section :if={@reader} id="sheet-main" class="sheet" aria-label="Document">
        <BlockView.render
          id="main"
          media_urls={@reader.media_urls}
          document={@reader.document}
          registry={Catalog.writing_registry()}
        />
      </section>
      <div :if={@draft && @history_error} role="alert">
        Version history is unavailable. <button phx-click="retry_history">Retry history</button>
      </div>
      <DemoWeb.RevisionControls.panel
        :if={@draft}
        head={@head}
        status={Lifecycle.status(@head)}
        ready={ready?(@draft)}
        can_publish={@can_publish}
        entries={@entries}
        next_cursor={@next_cursor}
        preview={@preview}
        registry={@draft.editor.registry}
        theme={@theme}
        public_path={~p"/published/#{@slug}"}
        notice={@notice}
      />
      <DemoWeb.Responses.receipt message={assigns[:receipt]} />
    </main>
    """
  end

  defp status(%{error: :stale}), do: "Conflict"
  defp status(%{editor: %{errors: errors}}) when map_size(errors) > 0, do: "Fix errors to save"

  defp status(draft) do
    cond do
      Session.dirty?(draft) -> "Unsaved changes"
      draft.revision == 0 -> "New document"
      true -> "Saved"
    end
  end
end
