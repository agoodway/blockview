defmodule DemoWeb.PlaygroundLiveTest do
  use DemoWeb.ConnCase, async: true
  import Phoenix.LiveViewTest

  test "the sandbox exposes the article and its validated JSON through view, edit and reset", %{
    conn: conn
  } do
    {:ok, view, _} = live(conn, "/playground")
    article = Demo.Journal.document()
    assert inspect_json(view) == article
    assert has_element?(view, "#sandbox[data-bv] h1", "Walking above the sea")
    assert {:ok, ^article} = BlockView.Codec.load(article, Demo.Catalog.journal_registry())

    view |> element("#sandbox-toggle") |> render_click()
    refute has_element?(view, "#bv-add-sandbox")
    view |> element("#sandbox-toggle") |> render_click()
    view |> element("#bv-add-sandbox") |> render_click()
    assert has_element?(view, "#sandbox [role=option][phx-value-type=quote]")
    view |> element("#sandbox [role=option][phx-value-type=quote]") |> render_click()
    assert List.last(inspect_json(view)["blocks"])["type"] == "quote"
    view |> element("button[phx-click=reset]") |> render_click()
    assert inspect_json(view) == article
  end

  test "trying a custom block appends the edited example as one undoable action", %{conn: conn} do
    {:ok, view, _} = live(conn, "/playground")
    original = inspect_json(view)
    view |> element("#sandbox-toggle") |> render_click()
    render_patch(view, "/playground/examples?type=byline")

    view
    |> form(".pg-fields form:has(input[name='attrs[name]'])", attrs: %{name: "Ola"})
    |> render_change()

    view |> element("button", "Try in sandbox") |> render_click()
    assert_patch(view, "/playground")

    assert %{"type" => "byline", "attrs" => %{"name" => "Ola"}} =
             List.last(inspect_json(view)["blocks"])

    view |> element("#sandbox .bv-toolbar button", "Undo") |> render_click()
    assert inspect_json(view) == original
  end

  test "every registered type has a valid gallery document", %{conn: conn} do
    registry = Demo.Catalog.registry()
    {:ok, view, _} = live(conn, "/playground/gallery?type=unknown")
    assert has_element?(view, "#result h2")

    for {type, module} <- registry do
      assert has_element?(view, "nav[aria-label=Blocks] a", module.metadata().label)
      render_patch(view, "/playground/gallery?" <> URI.encode_query(%{type: type}))
      document = inspect_json(view)
      assert List.last(BlockView.Document.entries(document)).block["type"] == type
      assert {:ok, ^document} = BlockView.Codec.load(document, registry)
    end
  end

  test "invalid credits and names cannot overwrite the byline", %{conn: conn} do
    {:ok, view, _} = live(conn, "/playground/examples?type=byline")
    original = inspect_json(view)
    [block] = original["blocks"]

    for attrs <- [%{"name" => " "}, %{"name" => String.duplicate("x", 81)}, %{"role" => "admin"}] do
      render_change(view, "block_view:update", %{
        "editor_id" => "specimen",
        "id" => block["id"],
        "attrs" => attrs
      })

      assert has_element?(view, "[role=alert]")
      assert inspect_json(view) == original
    end

    view |> form(".pg-fields form:has(select)", attrs: %{role: "editor"}) |> render_change()

    view
    |> form(".pg-fields form:has(input[name='attrs[name]'])", attrs: %{name: "<em>Ola</em>"})
    |> render_change()

    refute has_element?(view, "[role=alert], #result em")
    assert has_element?(view, "#result strong", "<em>Ola</em>")
    assert has_element?(view, "#result", "Editor")
  end

  test "the lab rejects unsupported sizes and measures the document it mounts", %{conn: conn} do
    {:ok, view, _} = live(conn, "/playground/performance")
    render_hook(view, "profile", %{"size" => "1000000"})
    refute has_element?(view, "#measurements, #lab-document")
    render_hook(view, "profile", %{"size" => "100"})
    assert has_element?(view, "#lab-document [data-block-id=p100]", "Final observation")
    assert has_element?(view, "#measurements [data-metric=json_bytes]", ~r/\d+ B/)
    assert has_element?(view, "#measurements [data-metric=update]", ~r/\d+ µs/)
  end

  defp inspect_json(view) do
    view
    |> render()
    |> LazyHTML.from_fragment()
    |> LazyHTML.query("#document-json")
    |> LazyHTML.text()
    |> Jason.decode!()
  end
end
