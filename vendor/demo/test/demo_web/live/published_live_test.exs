defmodule DemoWeb.PublishedLiveTest do
  use DemoWeb.ConnCase, async: false
  import Phoenix.LiveViewTest

  alias BlockView.Document
  alias Demo.Persistence.{Page, PageRevision, Repo}

  test "the public route never falls through to a newer draft", %{conn: conn} do
    slug = seed(document("North"), document("Private South"))
    other = seed(document("West"), document("East"))
    path = "/published/#{slug}"

    html = conn |> get(path) |> html_response(200)
    assert html =~ "North"
    refute html =~ "Private South"
    refute html =~ "West"
    assert build_conn() |> get("/published/#{other}") |> html_response(200) =~ "West"

    publish(slug, nil)
    {404, _, body} = assert_error_sent 404, fn -> get(build_conn(), path) end
    refute body =~ "Private South"
    refute body =~ "North"
  end

  test "missing and malformed slugs return 404", %{conn: conn} do
    assert_error_sent 404, fn -> get(conn, "/published/#{Document.new_id()}") end

    for slug <- ["bad.id", String.duplicate("a", 81)] do
      seed(document("Published"), document("Private"), slug)
      assert_error_sent 404, fn -> get(conn, "/published/#{slug}") end
    end
  end

  test "a broken publication returns a generic 503 without revealing the draft", %{conn: conn} do
    slug = seed(document("North"), document("Private South"))
    Repo.query!("UPDATE page_revisions SET document = '{' WHERE slug=? AND number=1", [slug])
    {503, _, body} = assert_error_sent 503, fn -> get(conn, "/published/#{slug}") end
    refute body =~ "Private South"
    publish(slug, 3)
    assert_error_sent 503, fn -> get(conn, "/published/#{slug}") end
  end

  test "disabled SQLite returns 503", %{conn: conn} do
    :ok = Supervisor.terminate_child(Demo.Supervisor, Repo)
    on_exit(fn -> {:ok, _} = Supervisor.restart_child(Demo.Supervisor, Repo) end)
    assert_error_sent 503, fn -> get(conn, "/published/notes") end
  end

  test "a connected mount rechecks the publication after the HTTP request", %{conn: conn} do
    slug = seed(document("North"), document("South"))
    conn = get(conn, "/published/#{slug}")
    assert html_response(conn, 200) =~ "North"
    publish(slug, 2)
    assert {:ok, view, _} = live(conn)
    assert has_element?(view, "#published", "South")
    refute has_element?(view, "#published", "North")
  end

  test "only forms on the displayed, still published version can receive responses", %{conn: conn} do
    slug = seed(document("North", ["public"]), document("South", ["public", "private"]))
    {:ok, view, _} = live(conn, "/published/#{slug}")
    refute has_element?(view, "#published-content-private")
    view |> form("#published-content-public", answer: "Hi") |> render_submit()
    assert has_element?(view, "[role=status]", "Response received")

    params = %{"scope" => "published", "block_id" => "public", "answer" => "Hello"}

    for forged <- [%{params | "scope" => "main"}, %{params | "block_id" => "private"}] do
      render_submit(view, "block_view_response", forged)
      assert has_element?(view, "[role=status]", "Please check")
    end

    render_click(view, "publish", %{"number" => "2", "revision" => "3"})
    render_submit(view, "block_view_response", params)
    assert has_element?(view, "[role=status]", "Response received")

    publish(slug, 2)
    render_submit(view, "block_view_response", params)
    assert has_element?(view, "[role=status]", "Please check")

    {:ok, current, _} = live(build_conn(), "/published/#{slug}")
    render_submit(current, "block_view_response", params)
    assert has_element?(current, "[role=status]", "Response received")

    publish(slug, nil)
    render_submit(current, "block_view_response", params)
    assert has_element?(current, "[role=status]", "Please check")
  end

  defp document(text, forms \\ []) do
    paragraph = %{"id" => "title", "type" => "text", "attrs" => %{"content" => text}}

    questions =
      for id <- forms do
        %{
          "id" => id,
          "type" => "form",
          "attrs" => BlockView.Collections.Interactive.Form.defaults()
        }
      end

    %{"version" => 1, "blocks" => [paragraph | questions]}
  end

  defp seed(first, second, slug \\ Document.new_id()) do
    Repo.insert!(%Page{
      slug: slug,
      document: second,
      revision: 3,
      draft_number: 2,
      published_number: 1
    })

    for {doc, n} <- [{first, 1}, {second, 2}] do
      Repo.insert!(%PageRevision{
        slug: slug,
        number: n,
        kind: "save",
        document: %{"schema_version" => 2, "document" => doc}
      })
    end

    slug
  end

  defp publish(slug, number) do
    Repo.query!("UPDATE pages SET published_number=? WHERE slug=?", [number, slug])
  end
end
