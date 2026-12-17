defmodule Demo.PersistenceWriterTest do
  use DemoWeb.ConnCase, async: false
  import Phoenix.LiveViewTest
  import DemoWeb.EditorHelpers

  alias BlockView.Document
  alias Demo.{Documents, Persistence}
  alias Demo.Persistence.{History, Repo}

  setup do
    %{slug: Document.new_id(), north: document("North"), south: document("South")}
  end

  test "failed append rolls back the draft and its lock", %{
    slug: slug,
    north: north,
    south: south
  } do
    assert {:ok, 1} = Persistence.save(slug, north, 0)
    fail_next_snapshot(slug)
    assert {:error, :unavailable} = Persistence.save(slug, south, 1)
    assert {:ok, ^north, 1} = Persistence.open(slug)
    assert {:ok, [%{number: 1}], nil} = History.list(slug)
  end

  test "only changed drafts and deliberate restores add immutable snapshots", %{
    slug: slug,
    north: north,
    south: south
  } do
    new = draft_head(0, 0, nil)
    empty = Document.empty()
    assert {:ok, ^empty, ^new} = Persistence.open_draft(slug)
    assert {:error, :invalid} = Persistence.transition(slug, new, :publish)
    assert {:ok, ^empty, ^new} = Persistence.transition(slug, new, :unpublish)
    assert {:ok, [], nil} = History.list(slug)
    assert {:error, :not_found} = History.published(slug)

    assert {:ok, 1} = Persistence.save(slug, north, 0)
    assert {:ok, 1} = Persistence.save(slug, north, 1)
    assert {:ok, north, draft_head(1, 1, nil)} == Persistence.open_draft(slug)
    assert {:error, :not_found} = History.published(slug)
    first = snapshots(slug)

    assert {:ok, north, draft_head(2, 1, 1)} ==
             Persistence.transition(slug, draft_head(1, 1, nil), :publish)

    assert {:ok, north, draft_head(2, 1, 1)} ==
             Persistence.transition(slug, draft_head(2, 1, 1), :publish)

    assert {:ok, ^north, 1} = History.published(slug)

    assert {:ok, 3} = Persistence.save(slug, south, 2)
    assert {:ok, south, draft_head(3, 2, 1)} == Persistence.open_draft(slug)
    assert {:ok, ^north, 1} = History.published(slug)
    second = snapshots(slug)

    assert {:ok, south, draft_head(4, 2, 2)} ==
             Persistence.transition(slug, draft_head(3, 2, 1), :publish)

    assert {:ok, ^south, 2} = History.published(slug)

    assert {:ok, north, draft_head(5, 3, 2)} ==
             Persistence.transition(slug, draft_head(4, 2, 2), {:restore, 1})

    assert {:ok, ^south, 2} = History.published(slug)
    third = snapshots(slug)

    assert {:ok, north, draft_head(6, 3, 3)} ==
             Persistence.transition(slug, draft_head(5, 3, 2), :publish)

    assert {:ok, ^north, 3} = History.published(slug)

    assert {:ok, north, draft_head(7, 3, nil)} ==
             Persistence.transition(slug, draft_head(6, 3, 3), :unpublish)

    assert {:ok, north, draft_head(7, 3, nil)} ==
             Persistence.transition(slug, draft_head(7, 3, nil), :unpublish)

    assert {:error, :not_found} = History.published(slug)

    assert {:ok,
            [
              %{number: 3, kind: "restore", restored_from: 1},
              %{number: 2, kind: "save"},
              %{number: 1, kind: "save"}
            ], nil} = History.list(slug)

    assert first == Enum.take(second, 1)
    assert second == Enum.take(third, 2)
    assert third == snapshots(slug)

    assert {:ok, north, draft_head(8, 4, nil)} ==
             Persistence.transition(slug, draft_head(7, 3, nil), {:restore, 1})

    assert {:ok, ^north, 4} = History.fetch(slug, 4)
  end

  test "a deliberate first save can persist a blank draft", %{slug: slug} do
    empty = Document.empty()
    assert {:ok, 1} = Persistence.save(slug, empty, 0)
    assert {:ok, ^empty, 1} = History.fetch(slug, 1)
  end

  test "compares the full expected head and rejects stale no-ops", %{slug: slug, north: north} do
    assert {:ok, 1} = Persistence.save(slug, north, 0)
    assert {:ok, _, _} = Persistence.transition(slug, draft_head(1, 1, nil), :publish)
    assert {:error, :stale} = Persistence.save(slug, north, 1)

    for stale <- [draft_head(1, 1, nil), draft_head(2, 2, 1), draft_head(2, 1, nil)] do
      assert {:error, :stale} = Persistence.transition(slug, stale, :publish)
    end

    for invalid <- [:save, :unknown, {:restore, 1}] do
      assert {:error, :invalid} = Persistence.transition(slug, draft_head(2, 1, 1), invalid)
    end

    assert {:ok, north, draft_head(2, 1, 1)} == Persistence.open_draft(slug)
  end

  test "mismatched and unreadable snapshots cannot replace a publication", %{
    slug: slug,
    north: north,
    south: south
  } do
    assert {:ok, 1} = Persistence.save(slug, north, 0)
    assert {:ok, _, _} = Persistence.transition(slug, draft_head(1, 1, nil), :publish)
    assert {:ok, 3} = Persistence.save(slug, south, 2)
    current = draft_head(3, 2, 1)

    for bytes <- [JSON.encode!(north), "{}", "{"] do
      Repo.query!("UPDATE page_revisions SET document=? WHERE slug=? AND number=2", [bytes, slug])
      assert {:error, :unreadable} = Persistence.transition(slug, current, :publish)
      assert {:ok, ^north, 1} = History.published(slug)
      assert {:ok, ^south, ^current} = Persistence.open_draft(slug)
    end

    assert {:ok, 4} = Persistence.save(slug, north, 3)

    assert {:error, :unreadable} =
             Persistence.transition(slug, draft_head(4, 3, 1), {:restore, 2})

    fail_next_snapshot(slug)

    assert {:error, :unavailable} =
             Persistence.transition(slug, draft_head(4, 3, 1), {:restore, 1})

    assert {:ok, north, draft_head(4, 3, 1)} == Persistence.open_draft(slug)
    assert {:ok, ^north, 1} = History.published(slug)
  end

  test "malformed changes cannot be mistaken for an unchanged draft", %{slug: slug, north: north} do
    assert {:ok, 1} = Persistence.save(slug, north, 0)

    for invalid <- [
          nil,
          "",
          [],
          %{},
          %{"version" => 1, "blocks" => [%{}]},
          document(String.duplicate("x", 10_001))
        ] do
      assert {:error, :invalid} = Persistence.save(slug, invalid, 1)
    end

    assert {:ok, ^north, 1} = Persistence.open(slug)
    assert {:ok, [%{number: 1}], nil} = History.list(slug)
  end

  test "unreadable drafts cannot be overwritten or published", %{slug: slug, north: north} do
    assert {:ok, 1} = Persistence.save(slug, north, 0)

    for bytes <- ["null", "{}", "{", "[]"] do
      Repo.query!("UPDATE pages SET document=? WHERE slug=?", [bytes, slug])
      assert {:error, :unreadable} = Persistence.open_draft(slug)
      assert {:error, :unreadable} = Persistence.save(slug, north, 1)
      assert {:error, :unreadable} = Persistence.transition(slug, draft_head(1, 1, nil), :publish)
      assert {:error, :not_found} = History.published(slug)
    end
  end

  test "a save and publish at the same lock have one winner", %{
    slug: slug,
    north: north,
    south: south
  } do
    assert {:ok, 1} = Persistence.save(slug, north, 0)

    race(fn -> Persistence.save(slug, south, 1) end, fn ->
      Persistence.transition(slug, draft_head(1, 1, nil), :publish)
    end)

    assert Persistence.open_draft(slug) in [
             {:ok, south, draft_head(2, 2, nil)},
             {:ok, north, draft_head(2, 1, 1)}
           ]
  end

  test "a restore and unpublish at the same lock have one winner", %{
    slug: slug,
    north: north,
    south: south
  } do
    assert {:ok, 1} = Persistence.save(slug, north, 0)
    assert {:ok, _, _} = Persistence.transition(slug, draft_head(1, 1, nil), :publish)
    assert {:ok, 3} = Persistence.save(slug, south, 2)
    current = draft_head(3, 2, 1)

    race(fn -> Persistence.transition(slug, current, {:restore, 1}) end, fn ->
      Persistence.transition(slug, current, :unpublish)
    end)

    assert Persistence.open_draft(slug) in [
             {:ok, north, draft_head(4, 3, 1)},
             {:ok, south, draft_head(4, 2, nil)}
           ]
  end

  test "two simultaneous publishes of the same draft have one winner", %{slug: slug, north: north} do
    assert {:ok, 1} = Persistence.save(slug, north, 0)
    publish = fn -> Persistence.transition(slug, draft_head(1, 1, nil), :publish) end
    race(publish, publish)
    assert {:ok, north, draft_head(2, 1, 1)} == Persistence.open_draft(slug)
  end

  test "Save my copy leaves the original draft, snapshots and publication untouched", %{
    conn: conn,
    slug: slug,
    north: north,
    south: south
  } do
    assert {:ok, 1} = Persistence.save(slug, north, 0)
    assert {:ok, _, _} = Persistence.transition(slug, draft_head(1, 1, nil), :publish)
    {:ok, view, _} = live(conn, "/persistence?id=#{slug}")
    assert {:ok, 3} = Persistence.save(slug, south, 2)
    original = snapshots(slug)

    click(view, "Edit")
    block_action(view, "main", "select", "a")
    type_content(view, "West")
    click(view, "Save now")
    click(view, "Save my copy")

    {"/persistence?id=" <> copy, _} = assert_redirect(view)
    assert {:ok, document("West"), draft_head(1, 1, nil)} == Persistence.open_draft(copy)
    assert {:ok, document("West"), 1} == History.fetch(copy, 1)
    assert {:error, :not_found} = History.published(copy)
    assert original == snapshots(slug)
    assert {:ok, south, draft_head(3, 2, 1)} == Persistence.open_draft(slug)
    assert {:ok, ^north, 1} = History.published(slug)
  end

  defp race(left, right) do
    results = [left, right] |> Enum.map(&Task.async/1) |> Task.await_many()
    assert {:error, :stale} in results
    assert Enum.any?(results, &(elem(&1, 0) == :ok))
  end

  defp snapshots(slug),
    do: Repo.query!("SELECT * FROM page_revisions WHERE slug=? ORDER BY number", [slug]).rows

  defp draft_head(revision, draft_number, published_number),
    do: %{revision: revision, draft_number: draft_number, published_number: published_number}

  defp document(content),
    do: put_in(Documents.seed(), ["blocks", Access.at(0), "attrs", "content"], content)

  defp fail_next_snapshot(slug) do
    Repo.query!("""
    CREATE TRIGGER fail_append BEFORE INSERT ON page_revisions
    WHEN NEW.slug = '#{slug}'
    BEGIN SELECT RAISE(ABORT, 'failed append'); END
    """)

    on_exit(fn -> Repo.query!("DROP TRIGGER fail_append") end)
  end
end
