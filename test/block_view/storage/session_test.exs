defmodule BlockView.Storage.SessionTest do
  use ExUnit.Case, async: true
  alias BlockView.{Editor, Storage.Session}

  @doc_v1 JSON.decode!(File.read!("test/fixtures/document_v1.json"))

  setup do
    editor = Editor.new("demo", @doc_v1, BlockView.builtins())
    session = Session.new(editor, 7, notify: &send(self(), &1), autosave: 10)
    editing = Session.handle(session, "block_view:toggle", %{"editor_id" => "demo"})
    %{session: editing}
  end

  defp edit(session, text) do
    Session.handle(session, "block_view:update", %{
      "editor_id" => "demo",
      "id" => "a",
      "attrs" => %{"content" => text}
    })
  end

  test "only accepted changes notify, superseded timers and duplicate saves do nothing", %{
    session: session
  } do
    refute Session.dirty?(session)
    refute Session.dirty?(edit(session, "Hello"))
    refute_received _
    first = edit(session, "One")
    assert_received {:change, _, 7}
    assert_receive {:timeout, old, :block_view_save}
    second = edit(first, "Two")
    assert_received {:change, doc, 7}
    assert_receive {:timeout, current, :block_view_save}
    assert second == Session.timeout(second, old, fn _, _ -> flunk() end)
    saved = Session.timeout(second, current, fn ^doc, 7 -> {:ok, 8} end)
    assert_received {:save, ^doc, 8}
    refute Session.dirty?(saved)
    assert saved == Session.save(saved, fn _, _ -> flunk() end)
    refute_received _
  end

  test "invalid edits block both writes, correction resumes, reverting cancels", %{
    session: session
  } do
    changed = edit(session, "One")
    assert_receive {:timeout, old, :block_view_save}
    invalid = edit(changed, 123)
    assert invalid.editor.document == changed.editor.document
    assert invalid == Session.save(invalid, fn _, _ -> flunk() end)
    assert invalid == Session.timeout(invalid, old, fn _, _ -> flunk() end)
    corrected = edit(invalid, "One")
    assert_receive {:timeout, current, :block_view_save}
    saved = Session.timeout(corrected, current, fn _, 7 -> {:ok, 8} end)
    refute Session.dirty?(saved)
    reverted = edit(corrected, "Hello")
    refute Session.dirty?(reverted)
    assert reverted == Session.timeout(reverted, current, fn _, _ -> flunk() end)
  end

  test "a failed write keeps the baseline and can be retried", %{session: session} do
    failed = session |> edit("New") |> Session.save(fn _, 7 -> {:error, :offline} end)
    assert failed.error == :offline
    assert Session.dirty?(failed)
    refute_received {:save, _, _}
    retry = Session.save(failed, fn _, 7 -> {:ok, 8} end)
    assert retry.error == nil
    refute Session.dirty?(retry)
  end

  test "imports cannot bypass a stale revision", %{session: session} do
    stale = session |> edit("One") |> Session.save(fn _, 7 -> {:error, :stale} end)
    assert {:error, _} = Session.import_json(stale, "invalid")
    assert {:ok, imported} = Session.import_json(stale, JSON.encode!(BlockView.Document.empty()))
    assert Session.dirty?(imported)
    assert Editor.dirty?(imported.editor)
    refute_receive {:timeout, _, :block_view_save}, 40
    assert imported == Session.save(imported, fn _, _ -> flunk() end)
    assert imported.error == :stale
    refute_received {:save, _, _}
  end

  test "manual saves never schedule writes for edits or imports", %{session: session} do
    edited = Session.new(session.editor, 7, autosave: false) |> edit("Manual")
    assert Session.dirty?(edited)
    refute_receive {:timeout, _, :block_view_save}, 40
    doc = BlockView.Document.empty()
    assert {:ok, imported} = Session.import_json(edited, JSON.encode!(doc))
    assert Editor.dirty?(imported.editor)
    refute_receive {:timeout, _, :block_view_save}, 40
    failed = Session.save(imported, fn ^doc, 7 -> {:error, :offline} end)
    assert Editor.dirty?(failed.editor)
    assert Session.dirty?(failed)
    saved = Session.save(failed, fn ^doc, 7 -> {:ok, 8} end)
    refute Editor.dirty?(saved.editor)
    assert saved.revision == 8
    refute Session.dirty?(saved)
    assert Session.save(saved, fn _, _ -> flunk() end) == saved
  end

  test "a transaction schedules one save and one undo step", %{session: session} do
    commands = [{:insert, "image", nil, %{"url" => "", "asset_id" => "a_1"}}]
    assert {:ok, next} = Session.transact(session, commands)
    assert_received {:change, _, 7}
    refute_received {:change, _, 7}
    assert_receive {:timeout, ref, :block_view_save}
    assert next.timer == ref
    assert [_] = next.editor.history.past
    undo = Editor.handle(next.editor, "block_view:undo", %{"editor_id" => "demo"})
    assert undo.document == session.editor.document

    assert Editor.handle(undo, "block_view:redo", %{"editor_id" => "demo"}).document ==
             next.editor.document

    refute_received _
  end

  test "rejected commands and references have no persistence side effects", %{session: session} do
    commands = [{:insert, "image", nil}]
    assert {:error, :stale} = Session.transact(%{session | error: :stale}, commands)
    assert {:error, _} = Session.transact(put_in(session.editor.mode, :view), commands)

    assert {:error, _} =
             Session.transact(put_in(session.editor.errors, %{"url" => "bad"}), commands)

    assert {:error, _} = Session.transact(session, commands ++ [{:delete, "missing"}])
    deny = fn _ -> {:error, :forbidden} end

    assert {:error, :forbidden} =
             Session.handle(
               session,
               "block_view:insert",
               %{"editor_id" => "demo", "type" => "image"},
               deny
             )

    assert {:error, :forbidden} = Session.import_json(session, JSON.encode!(@doc_v1), [], deny)
    refute_receive _, 30

    pending = edit(session, "Keep this change")
    assert_received {:change, _, 7}
    assert {:error, :invalid} = Session.transact(pending, commands ++ [{:delete, "missing"}])
    assert {:error, :forbidden} = Session.import_json(pending, JSON.encode!(@doc_v1), [], deny)
    refute_received {:change, _, _}
    assert_receive {:timeout, ref, :block_view_save}
    assert ref == pending.timer
  end
end
