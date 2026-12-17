defmodule DemoWeb.PersistenceMediaTest do
  use DemoWeb.ConnCase, async: false
  import Phoenix.LiveViewTest
  import DemoWeb.EditorHelpers
  alias BlockView.{Document, Media.Target}
  alias Demo.Media.Durable
  alias Demo.Persistence
  alias Demo.Persistence.{History, Repo}

  setup do
    slug = Document.new_id()
    Phoenix.PubSub.subscribe(Demo.PubSub, "page:" <> slug)
    %{slug: slug, path: "/persistence?id=#{slug}", asset: upload(slug)}
  end

  defp upload(slug) do
    path = "test/fixtures/media/blue.png"

    {:ok, asset} =
      Durable.upload(
        %{
          path: path,
          name: "blue.png",
          size: File.stat!(path).size,
          mime: "image/png",
          request_id: Document.new_id()
        },
        %{actor: {:author, Document.new_id()}, document_id: slug}
      )

    asset
  end

  defp document(%{source: {:asset, id}}) do
    attrs = Map.put(BlockView.Blocks.Image.defaults(), "asset_id", id)
    %{"version" => 1, "blocks" => [%{"id" => "photo", "type" => "image", "attrs" => attrs}]}
  end

  defp completion(view, asset, intent) do
    assigns = :sys.get_state(view.pid).socket.assigns
    generation = assigns.media.context.generation
    {:ok, target} = Target.capture(assigns.draft.editor, generation, intent)
    {:block_view_media, "main", generation, Document.new_id(), target, asset}
  end

  test "completion applies once, autosaves and old generation cannot change imported draft", %{
    conn: conn,
    path: path,
    slug: slug,
    asset: asset
  } do
    {:ok, view, _} = live(conn, path)
    click(view, "Add block")
    message = completion(view, asset, {:insert_after, nil})
    send(view.pid, message)
    send(view.pid, message)
    assert_receive {:change, doc, 0}
    assert_receive {:save, ^doc, 1}, 2000
    refute_received {:change, _, _}
    assert has_element?(view, "#main img[src^='/media/author/']")
    [block] = doc["blocks"]
    old = completion(view, upload(slug), {:replace, block["id"]})
    render_submit(view, "import", %{"json" => JSON.encode!(doc)})
    click(view, "Edit")
    send(view.pid, old)
    render(view)
    refute_received {:change, _, _}
  end

  test "foreign references cannot be saved, imported, pasted, or assigned", %{
    conn: conn,
    path: path,
    slug: slug,
    asset: asset
  } do
    foreign = upload(Document.new_id())
    doc = document(foreign)
    assert {:error, _} = Persistence.save(slug, doc, 0)
    assert {:ok, 1} = Persistence.save(slug, document(asset), 0)
    {:ok, view, _} = live(conn, path)
    click(view, "Edit")
    block_action(view, "main", "paste", "photo", %{data: doc, after_id: "photo"})
    block_action(view, "main", "update", "photo", %{attrs: hd(doc["blocks"])["attrs"]})
    render_submit(view, "import", %{"json" => JSON.encode!(doc)})
    assert has_element?(view, "[role=alert]", "Import failed")
    refute_received {:change, _, _}
    assert :sys.get_state(view.pid).socket.assigns.draft.timer == nil
  end

  test "restore invalidates pending replacement and keeps published media separate", %{
    conn: conn,
    path: path,
    slug: slug,
    asset: asset
  } do
    a = document(asset)
    b = put_in(a, ["blocks", Access.at(0), "attrs", "caption"], "Draft B")
    {:ok, 1} = Persistence.save(slug, a, 0)
    {:ok, _, head} = Persistence.open_draft(slug)
    {:ok, _, _} = Persistence.transition(slug, head, :publish)
    {:ok, 3} = Persistence.save(slug, b, 2)
    {:ok, view, _} = live(conn, path)
    click(view, "Edit")
    message = completion(view, upload(slug), {:replace, "photo"})
    render_click(view, "preview_version", %{"number" => "1"})
    assert has_element?(view, "#history-1 img[src^='/media/author/']")
    assert {:ok, ^a, 1} = History.published(slug)
    render_click(view, "restore_version", %{"revision" => "3", "number" => "1"})
    click(view, "Edit")
    send(view.pid, message)
    render(view)
    assert :sys.get_state(view.pid).socket.assigns.draft.editor.document == a
    assert {:ok, ^a, 1} = History.published(slug)
    {:ok, _, reader} = live(conn, "/published/#{slug}")
    assert reader =~ "/media/public/"
    refute reader =~ "/media/author/"
  end

  test "stale tab can copy authorized media and copy conflicts roll back grants", %{
    conn: conn,
    path: path,
    slug: slug,
    asset: asset
  } do
    doc = document(asset)
    {:ok, 1} = Persistence.save(slug, doc, 0)
    {:ok, view, _} = live(conn, path)
    click(view, "Edit")
    block_action(view, "main", "update", "photo", %{attrs: %{caption: "local"}})
    {:ok, 2} = Persistence.save(slug, Document.empty(), 1)
    click(view, "Save now")
    assert {:error, :stale} = Persistence.copy(slug, slug, doc)
    render_click(view, "copy_draft", %{})
    {"/persistence?id=" <> target, _} = assert_redirect(view)
    assert {:ok, copy, 1} = Persistence.open(target)
    assert hd(copy["blocks"])["attrs"]["caption"] == "local"
    assert :ok = Durable.validate_refs(copy, %{actor: {:author, "author"}, document_id: target})
    Repo.query!("DELETE FROM media_grants WHERE slug=?", [target])
    {:ok, _, head} = Persistence.open_draft(target)
    assert {:error, _} = Persistence.transition(target, head, :publish)
  end
end
