defmodule Demo.PersistenceHistoryTest do
  use ExUnit.Case, async: false

  alias BlockView.Document
  alias Demo.Persistence.{History, Repo}

  test "published reads are slug scoped and independent of the draft body" do
    north = text("North")
    south = text("South")
    a = page(2, 1)
    b = page(1, 1)
    snapshot(a, 1, envelope(north))
    snapshot(a, 2, envelope(text("Private")))
    snapshot(b, 1, envelope(south))
    Repo.query!("UPDATE pages SET document = '{' WHERE slug = ?", [a])

    assert {:ok, ^north, 1} = History.published(a)
    assert {:ok, ^south, 1} = History.published(b)
    assert {:ok, ^north, 1} = History.fetch(a, 1)
    assert {:error, :not_found} = History.fetch(b, 2)
    assert {:error, :not_found} = History.fetch(a, 99)
  end

  test "fetch migrates nested legacy blocks in memory without rewriting bytes" do
    slug = page(1, nil)
    attrs = %{"title" => "Basic", "amount" => 19, "alignment" => "left", "accent" => "#225588"}
    card = %{"id" => "offer", "type" => "pricing_card", "attrs" => attrs}

    section = %{
      "id" => "plans",
      "type" => "section",
      "attrs" => BlockView.Layouts.Section.defaults(),
      "slots" => %{"content" => [card]}
    }

    bytes = JSON.encode!(%{"version" => 2, "blocks" => [section]})
    snapshot(slug, 1, bytes)

    assert {:ok, doc, 1} = History.fetch(slug, 1)
    assert %{"attrs" => %{"price" => 19}} = Document.find(doc, "offer")

    assert %{rows: [[^bytes]]} =
             Repo.query!("SELECT document FROM page_revisions WHERE slug = ?", [slug])
  end

  test "fetch rejects malformed and unsupported snapshots" do
    slug = page(3, nil)
    snapshot(slug, 1, "{")
    snapshot(slug, 2, envelope(put_in(text("x"), ["blocks", Access.at(0), "type"], "missing")))
    snapshot(slug, 3, "null")

    for n <- 1..3, do: assert({:error, :unreadable} = History.fetch(slug, n))
  end

  test "fetch loads saved documents larger than the JSON interchange limit" do
    slug = page(1, nil)
    [block] = text(String.duplicate("x", 10_000))["blocks"]
    doc = %{"version" => 1, "blocks" => Enum.map(1..105, &Map.put(block, "id", "text-#{&1}"))}
    bytes = envelope(doc)
    assert byte_size(bytes) > 1_048_576
    snapshot(slug, 1, bytes)
    assert {:ok, ^doc, 1} = History.fetch(slug, 1)
  end

  test "publication distinguishes offline pages from broken pointers and unreadable snapshots" do
    assert {:error, :not_found} = History.published(Document.new_id())
    offline = page(1, nil)
    snapshot(offline, 1, envelope(text("Private")))
    assert {:error, :not_found} = History.published(offline)
    slug = page(2, 1)
    snapshot(slug, 2, envelope(text("Private")))
    assert {:error, :unreadable} = History.published(slug)
    snapshot(slug, 1, "{")
    assert {:error, :unreadable} = History.published(slug)
  end

  test "history lists only metadata with a stable exclusive cursor across newer saves" do
    slug = page(21, nil)
    snapshot(slug, 1, "{")
    for n <- 2..21, do: snapshot(slug, n, envelope(text("v#{n}")))

    Repo.query!(
      "UPDATE page_revisions SET kind='restore',restored_from=2 WHERE slug=? AND number=21",
      [slug]
    )

    assert {:ok, entries, 2} = History.list(slug)
    assert Enum.map(entries, & &1.number) == Enum.to_list(21..2//-1)

    assert hd(entries) == %{
             number: 21,
             kind: "restore",
             restored_from: 2,
             inserted_at: ~U[2026-12-16 02:03:04.000000Z]
           }

    snapshot(slug, 22, envelope(text("New")))
    assert {:ok, [%{number: 1, kind: "save", restored_from: nil}], nil} = History.list(slug, 2)
    assert {:ok, entries, nil} = History.list(slug, 21)
    assert length(entries) == 20
    assert {:ok, [], nil} = History.list(Document.new_id())
  end

  defp page(draft, published) do
    slug = Document.new_id()

    Repo.query!(
      "INSERT INTO pages(slug,document,revision,draft_number,published_number) VALUES (?,?,?,?,?)",
      [slug, envelope(Document.empty()), draft + 1, draft, published]
    )

    slug
  end

  defp snapshot(slug, n, bytes) do
    Repo.query!(
      "INSERT INTO page_revisions(slug,number,document,kind,inserted_at) VALUES (?,?,?,'save',?)",
      [slug, n, bytes, "2026-12-16T02:03:04.000000Z"]
    )
  end

  defp text(content) do
    %{
      "version" => 1,
      "blocks" => [%{"id" => "a", "type" => "text", "attrs" => %{"content" => content}}]
    }
  end

  defp envelope(doc), do: JSON.encode!(%{"schema_version" => 2, "document" => doc})
end
