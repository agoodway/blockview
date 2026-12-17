defmodule DemoWeb.MediaControllerTest do
  use DemoWeb.ConnCase, async: false
  alias Demo.Media.Durable
  alias Demo.Persistence
  alias BlockView.Document

  test "author URLs require the same authorized session and public URLs follow publication", %{
    conn: conn
  } do
    slug = Document.new_id()
    nonce = Document.new_id()
    context = %{document_id: slug, actor: {:author, nonce}}
    path = "test/fixtures/media/blue.png"

    file = %{
      path: path,
      name: "blue.png",
      size: File.stat!(path).size,
      mime: "image/png",
      request_id: Document.new_id()
    }

    {:ok, %{source: {:asset, id}}} = Durable.upload(file, context)
    %{^id => url} = Durable.resolve([id], context)
    assert response(get(conn, url), 404) == ""

    assert response(
             get(init_test_session(conn, %{media_nonce: nonce, can_edit: false}), url),
             404
           ) == ""

    author = init_test_session(conn, %{media_nonce: nonce})
    assert response(get(author, url), 200) == File.read!(path)
    public = "/media/public/#{slug}/#{id}"
    assert response(get(conn, public), 404) == ""
    attrs = Map.put(BlockView.Blocks.Image.defaults(), "asset_id", id)
    doc = %{"version" => 1, "blocks" => [%{"id" => "photo", "type" => "image", "attrs" => attrs}]}
    assert {:ok, 1} = Persistence.save(slug, doc, 0)
    {:ok, _, head} = Persistence.open_draft(slug)
    {:ok, _, published} = Persistence.transition(slug, head, :publish)
    result = conn |> put_req_header("range", "bytes=1-2") |> get(public)
    assert response(result, 206) == binary_part(File.read!(path), 1, 2)
    assert get_resp_header(result, "cache-control") == ["private, no-store"]
    {:ok, _, _} = Persistence.transition(slug, published, :unpublish)
    assert response(get(conn, public), 404) == ""
    assert response(get(author, url), 200) == File.read!(path)
  end
end
