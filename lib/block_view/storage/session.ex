defmodule BlockView.Storage.Session do
  @moduledoc """
  Persistence adapter for a process owning an editor. Forward timer messages
  to `timeout/3`. The host writer receives the current document and expected
  revision, and returns `{:ok, new_revision}`, `{:error, :stale}` or
  `{:error, reason}`. Only a successful write advances the baseline.

  The optional `:notify` function receives `{:change | :save, document, revision}`.
  Set `:autosave` to milliseconds (default 750) or `false`.
  """

  alias BlockView.{Editor, Storage}

  defstruct [:editor, :revision, :saved, :timer, :notify, :autosave, :error, imported: false]

  def new(editor, revision, opts \\ []) do
    %__MODULE__{
      editor: Editor.mark_saved(editor),
      revision: revision,
      saved: editor.document,
      notify: Keyword.get(opts, :notify, fn _ -> :ok end),
      autosave: Keyword.get(opts, :autosave, 750)
    }
  end

  def dirty?(session), do: session.editor.document !== session.saved

  def handle(session, event, params) do
    accept(session, Editor.handle(session.editor, event, params))
  end

  @doc "Validate the candidate document before notifications or timer changes."
  def handle(session, event, params, validate) do
    editor = Editor.handle(session.editor, event, params)
    with :ok <- validate.(editor.document), do: {:ok, accept(session, editor)}
  end

  @doc "Apply one atomic edit, notifying and scheduling autosave only on success."
  def transact(%{error: :stale}, _), do: {:error, :stale}

  def transact(%{editor: %{mode: :edit, errors: errors}} = session, commands)
      when map_size(errors) == 0 do
    editor = Editor.transact(session.editor, commands)
    if editor.errors == %{}, do: {:ok, accept(session, editor)}, else: {:error, :invalid}
  end

  def transact(_, _), do: {:error, :invalid}

  @doc "Replace the draft only on successful import. Keep the expected revision."
  def import_json(session, bytes, opts \\ []) do
    import_json(session, bytes, opts, fn _ -> :ok end)
  end

  @doc "Validate imported references before installing the draft."
  def import_json(session, bytes, opts, validate) do
    editor = session.editor

    with {:ok, document} <- Storage.import_json(bytes, editor.registry, opts),
         :ok <- validate.(document) do
      replacement = Editor.new(editor.id, document, editor.registry)
      {:ok, accept(%{session | imported: true}, %{replacement | saved_document: session.saved})}
    end
  end

  defp accept(session, editor) do
    changed = session.editor.document !== editor.document
    next = %{session | editor: editor}
    next = if changed and next.error != :stale, do: %{next | error: nil}, else: next
    if changed, do: next.notify.({:change, editor.document, next.revision})

    cond do
      not writable?(next) -> cancel(next)
      changed or session.editor.errors != %{} -> schedule(cancel(next))
      true -> next
    end
  end

  defp writable?(session),
    do: dirty?(session) and session.editor.errors == %{} and session.error != :stale

  defp schedule(%{autosave: false} = session), do: session

  defp schedule(session),
    do: %{session | timer: :erlang.start_timer(session.autosave, self(), :block_view_save)}

  def cancel(session) do
    if session.timer, do: :erlang.cancel_timer(session.timer)
    %{session | timer: nil}
  end

  def timeout(%{timer: ref} = session, ref, writer) when is_reference(ref),
    do: save(session, writer)

  def timeout(session, _, _), do: session

  def save(session, writer) do
    session = cancel(session)

    if writable?(session) do
      document = session.editor.document

      case writer.(document, session.revision) do
        {:ok, revision} ->
          session.notify.({:save, document, revision})

          %{
            session
            | revision: revision,
              saved: document,
              imported: false,
              editor: Editor.mark_saved(session.editor),
              error: nil
          }

        {:error, reason} ->
          %{session | error: reason}
      end
    else
      session
    end
  end
end
