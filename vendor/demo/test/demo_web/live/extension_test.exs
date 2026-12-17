defmodule DemoWeb.ExtensionTest do
  use DemoWeb.ConnCase, async: false
  import Phoenix.LiveViewTest
  import DemoWeb.EditorHelpers
  alias Demo.Persistence.Repo

  test "a registered card edits through the host and rejects invalid fields", %{conn: conn} do
    registry = Demo.Catalog.registry()
    assert registry["pricing_card"] == ExampleCommerce.PricingCard
    assert registry["pricing"] == BlockView.Collections.Marketing.Pricing
    {:ok, view, _} = live(conn, "/editor/" <> BlockView.Document.new_id())
    click(view, "Add block")
    insert(view, "pricing_card")
    [id] = ids(view)
    assert has_element?(view, "input[name='attrs[accent]'][type=color]")

    update = fn accent ->
      render_change(view, "block_view:update", %{
        "editor_id" => "main",
        "id" => id,
        "attrs" => %{"accent" => accent}
      })
    end

    update.("#ABCDEF")
    update.("oops")
    assert has_element?(view, "[role=alert]", "six-digit")
    assert has_element?(view, "#save[disabled]")
    click(view, "View")
    assert has_element?(view, ".commerce-card[style*='#abcdef']")
  end

  test "a previous card migrates only in memory until save and reopens at the current schema", %{
    conn: conn
  } do
    slug = BlockView.Document.new_id()
    path = "/persistence?id=#{slug}"
    attrs = %{"title" => "Personal", "amount" => 19, "alignment" => "left", "accent" => "#225588"}

    card = %{"id" => "card", "type" => "pricing_card", "attrs" => attrs}
    copy = %{"id" => "copy", "type" => "text", "attrs" => %{"body" => "Details"}}

    section = %{
      "id" => "plans",
      "type" => "section",
      "attrs" => BlockView.Layouts.Section.defaults(),
      "slots" => %{"content" => [card, copy]}
    }

    legacy = %{"version" => 2, "blocks" => [section]}

    bytes = JSON.encode!(legacy)
    Repo.query!("INSERT INTO pages(slug, document) VALUES (?, ?)", [slug, bytes])

    Repo.query!(
      """
      INSERT INTO page_revisions(slug, number, document, kind, inserted_at)
      VALUES (?, 1, ?, 'initial', '2026-12-16 00:00:00.000000Z')
      """,
      [slug, bytes]
    )

    {:ok, view, _} = live(conn, path)
    assert has_element?(view, ".commerce-card", "Personal")
    assert has_element?(view, ".commerce-card strong", "$19")
    assert ids(view) == ["plans", "card", "copy"]
    assert stored(slug) == bytes

    ambiguous =
      put_in(
        legacy,
        ["blocks", Access.at(0), "slots", "content", Access.at(0), "attrs", "price"],
        49
      )

    view |> form("#import", json: JSON.encode!(ambiguous)) |> render_submit()
    assert has_element?(view, "[role=alert]", "Import failed")
    assert has_element?(view, ".commerce-card strong", "$19")
    assert stored(slug) == bytes
    click(view, "Edit")
    block_action(view, "main", "select", "card")
    view |> form("form:has(input[name='attrs[price]'])", attrs: %{price: "39"}) |> render_change()
    click(view, "Save now")

    upgraded_card = %{card | "attrs" => Map.put(Map.delete(attrs, "amount"), "price", 39)}
    upgraded_copy = %{copy | "attrs" => %{"content" => "Details"}}
    upgraded = put_in(section, ["slots", "content"], [upgraded_card, upgraded_copy])

    assert JSON.decode!(stored(slug)) == %{
             "schema_version" => 2,
             "document" => %{"version" => 2, "blocks" => [upgraded]}
           }

    {:ok, reopened, _} = live(conn, path)
    assert has_element?(reopened, ".commerce-card strong", "$39")

    assert {:ok, _, head} = Demo.Persistence.open_draft(slug)

    assert {:ok, restored, %{draft_number: 3}} =
             Demo.Persistence.transition(slug, head, {:restore, 1})

    assert %{"attrs" => %{"price" => 19}} = BlockView.Document.find(restored, "card")
    assert %{"schema_version" => 2, "document" => ^restored} = JSON.decode!(stored(slug))

    assert %{rows: [[^bytes], [_], [snapshot]]} =
             Repo.query!("SELECT document FROM page_revisions WHERE slug = ? ORDER BY number", [
               slug
             ])

    assert %{"schema_version" => 2, "document" => ^restored} = JSON.decode!(snapshot)
  end

  defp stored(slug) do
    %{rows: [[bytes]]} = Repo.query!("SELECT document FROM pages WHERE slug = ?", [slug])
    bytes
  end
end
