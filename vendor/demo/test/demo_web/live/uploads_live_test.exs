defmodule DemoWeb.UploadsLiveTest do
  use DemoWeb.ConnCase, async: true
  import Phoenix.LiveViewTest

  test "uploads native media and downloads, serves typed bytes and revokes on reset", %{
    conn: conn
  } do
    {:ok, view, _} = live(conn, "/uploads")

    for {name, mime, selector, attr} <- [
          {"blue.png", "image/png", "img", "src"},
          {"tone.wav", "audio/wav", "audio", "src"},
          {"blue.mp4", "video/mp4", "video", "src"},
          {"report.pdf", "application/pdf", "a[download]", "href"}
        ] do
      bytes = fixture(name)
      upload(view, name, mime, bytes)
      [url] = urls(view, selector, attr)
      assert url =~ ~r|\A/uploads/files/[a-zA-Z0-9_-]{22}\z|
      served = get(conn, url)
      assert response(served, 200) == bytes
      assert get_resp_header(served, "content-type") == [mime]
      assert get_resp_header(served, "x-content-type-options") == ["nosniff"]
      assert get_resp_header(served, "cache-control") == ["private, no-store"]

      if mime == "application/pdf" do
        assert get_resp_header(served, "content-disposition") == [
                 ~s(attachment; filename="document.pdf")
               ]
      else
        assert get_resp_header(served, "content-disposition") == ["inline"]
      end

      partial = conn |> put_req_header("range", "bytes=1-4") |> get(url)
      assert response(partial, 206) == binary_part(bytes, 1, 4)
      assert get_resp_header(partial, "content-range") == ["bytes 1-4/#{byte_size(bytes)}"]
      assert conn |> put_req_header("range", "bytes=99999-") |> get(url) |> response(416) == ""

      view |> element("button[phx-click=reset]") |> render_click()
      refute has_element?(view, "[data-block-id]")
      assert response(get(conn, url), 404) == ""
    end

    assert response(get(conn, "/uploads/files/report.pdf"), 404) == ""
  end

  test "multiple image uploads populate a single gallery, including alt text edits", %{conn: conn} do
    {:ok, view, _} = live(conn, "/uploads")
    upload(view, "blue.jpg", "image/jpeg", fixture("blue.jpg"), true)
    upload(view, "blue.png", "image/png", fixture("blue.png"), true)
    [first, second] = urls(view, "li img", "src")
    assert first != second
    view |> form("#media form", attrs: %{items: %{"0" => %{"alt" => "Sea"}}}) |> render_change()
    assert has_element?(view, "li img[alt=Sea]")
    assert [first, second] == urls(view, "li img", "src")
    assert [_] = DemoWeb.EditorHelpers.ids(view)
  end

  test "bad bytes, mismatched MIME and incompatible destination retain the document", %{
    conn: conn
  } do
    {:ok, view, _} = live(conn, "/uploads")
    upload(view, "blue.jpg", "image/jpeg", fixture("blue.jpg"))
    original = DemoWeb.EditorHelpers.ids(view)
    assert upload(view, "fake.png", "image/png", "<script>") =~ "did not match"
    assert upload(view, "fake.png", "image/jpeg", fixture("blue.png")) =~ "did not match"
    assert upload(view, "tone.wav", "audio/wav", fixture("tone.wav"), true) =~ "Only images"
    assert original == DemoWeb.EditorHelpers.ids(view)
  end

  test "LiveView preflight rejects oversized and unsupported uploads", %{conn: conn} do
    for {name, mime, size, reason} <- [
          {"huge.png", "image/png", 5 * 1024 * 1024 + 1, :too_large},
          {"script.html", "text/html", 5, :not_accepted}
        ] do
      {:ok, view, _} = live(conn, "/uploads")

      input =
        file_input(view, "#upload", :media, [
          %{name: name, type: mime, content: :binary.copy("x", size)}
        ])

      assert {:error, [[_, ^reason]]} = render_upload(input, name)
      assert has_element?(view, "[role=alert]")
      refute has_element?(view, "[data-block-id]")
    end
  end

  test "cancel, premature submit and a read-only session cannot insert", %{conn: conn} do
    {:ok, view, _} = live(conn, "/uploads")

    input =
      file_input(view, "#upload", :media, [
        %{name: "blue.png", type: "image/png", content: fixture("blue.png")}
      ])

    render_upload(input, "blue.png", 50)
    assert render_submit(view, "insert") =~ "Choose one valid file"
    view |> element("button[phx-click=cancel]") |> render_click()
    refute has_element?(view, "progress")
    refute has_element?(view, "[data-block-id]")

    {:ok, reader, _} = conn |> init_test_session(%{"can_edit" => false}) |> live("/uploads")
    refute has_element?(reader, "form")
    render_click(reader, "block_view:insert", %{"editor_id" => "media", "type" => "video"})
    assert render_submit(reader, "insert") =~ "require edit access"
    refute has_element?(reader, "[data-block-id]")
  end

  test "cleanup is scoped to the uploader and runs on LiveView exit", %{conn: conn} do
    {:ok, view, _} = live(conn, "/uploads")
    upload(view, "blue.png", "image/png", fixture("blue.png"))
    [url] = urls(view, "img", "src")
    Demo.Media.Store.clear()
    assert response(get(conn, url), 200) == fixture("blue.png")
    GenServer.stop(view.pid)
    assert response(get(conn, url), 404) == ""
  end

  test "URL insertion applies image policy, including the exact sample path", %{conn: conn} do
    {:ok, view, _} = live(conn, "/uploads")

    for url <- ["", "/images/other.png", "http://example.org/a.png", "/uploads/files/invalid"] do
      render_click(view, "insert_url", %{"url" => url})
      assert has_element?(view, "#upload [role=alert]")
      refute has_element?(view, "[data-block-id]")
    end

    render_click(view, "insert_url", %{"url" => "/images/kalsoy.png"})
    render_click(view, "insert_url", %{"url" => "https://example.org/a.png"})
    assert urls(view, "#media img", "src") == ["/images/kalsoy.png", "https://example.org/a.png"]
  end

  test "replacement keeps the block, description and undoable old asset", %{conn: conn} do
    {:ok, view, _} = live(conn, "/uploads")
    upload(view, "blue.png", "image/png", fixture("blue.png"))
    [id] = DemoWeb.EditorHelpers.ids(view)
    [original] = urls(view, "#media img", "src")
    view |> form("#media form", attrs: %{alt: "Sea", caption: "Coast"}) |> render_change()
    render_click(view, "replace", %{"id" => id})
    assert upload(view, "fake.png", "image/png", "invalid") =~ "did not match"
    assert urls(view, "#media img", "src") == [original]
    assert upload(view, "tone.wav", "audio/wav", fixture("tone.wav")) =~ "Choose a PNG"
    assert urls(view, "#media img", "src") == [original]

    upload(view, "blue.jpg", "image/jpeg", fixture("blue.jpg"))
    assert [^id] = DemoWeb.EditorHelpers.ids(view)
    [replacement] = urls(view, "#media img[alt=Sea]", "src")
    assert original != replacement
    assert has_element?(view, ".bv-image-caption input[value=Coast]")
    render_click(view, "block_view:undo", %{"editor_id" => "media"})
    assert urls(view, "#media img[alt=Sea]", "src") == [original]
    assert response(get(conn, original), 200) == fixture("blue.png")
  end

  test "a stale upload cannot replace a changed source", %{conn: conn} do
    {:ok, view, _} = live(conn, "/uploads")
    render_click(view, "insert_url", %{"url" => "/images/kalsoy.png"})
    [id] = DemoWeb.EditorHelpers.ids(view)
    render_click(view, "replace", %{"id" => id})

    input =
      file_input(view, "#upload", :media, [
        %{name: "blue.png", type: "image/png", content: fixture("blue.png")}
      ])

    render_upload(input, "blue.png", 50)
    assert has_element?(view, "progress[value='50']")
    assert has_element?(view, "#upload img[alt='Selected image preview']")

    render_click(view, "block_view:update", %{
      "editor_id" => "media",
      "id" => id,
      "attrs" => %{"url" => "https://example.org/new.png"}
    })

    refute has_element?(view, "progress")
    render_submit(view, "insert", %{"replace_id" => id})
    assert urls(view, "#media img", "src") == ["https://example.org/new.png"]
  end

  defp upload(view, name, type, content, gallery \\ false) do
    input = file_input(view, "#upload", :media, [%{name: name, type: type, content: content}])
    assert is_binary(render_upload(input, name))
    view |> form("#upload", if(gallery, do: [gallery: true], else: [])) |> render_submit()
  end

  defp fixture("report.pdf"), do: "%PDF-1.7\n%%EOF"
  defp fixture(name), do: File.read!(Path.join([__DIR__, "../../fixtures/media", name]))

  defp urls(view, selector, attr) do
    view
    |> render()
    |> LazyHTML.from_fragment()
    |> LazyHTML.query(selector)
    |> LazyHTML.attribute(attr)
  end
end
