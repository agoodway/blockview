defmodule DemoWeb.TestimonialTest do
  use DemoWeb.ConnCase, async: true
  import Phoenix.LiveViewTest
  import DemoWeb.EditorHelpers

  test "generated forms edit a testimonial and preview its saved values", %{conn: conn} do
    id = BlockView.Document.new_id()
    {:ok, view, _} = live(conn, "/editor/#{id}")
    click(view, "Add block")
    insert(view, "testimonial")
    [block_id] = ids(view)
    content = "form:has(textarea[name='attrs[quote]'])"
    assert has_element?(view, "#{content} input[type=checkbox][checked]")

    view |> form(content, attrs: %{rating: "6"}) |> render_change()
    assert has_element?(view, "[role=alert]", "rating")
    assert has_element?(view, "#save[disabled]")

    view
    |> form(content,
      attrs: %{
        quote: "Try <b>this</b>!",
        author: "Lin",
        portrait: "https://example.org/lin.jpg",
        rating: "4.5",
        show_rating: false,
        source: "partner"
      }
    )
    |> render_change()

    refute has_element?(view, "[role=alert]")
    refute has_element?(view, "#{content} input[type=checkbox][checked]")
    block_action(view, "main", "settings", block_id)

    view
    |> form("form:has(select[name='attrs[alignment]'])", attrs: %{alignment: "center"})
    |> render_submit()

    view |> element("#save") |> render_click()

    assert %{
             "version" => 1,
             "blocks" => [
               %{
                 "id" => ^block_id,
                 "type" => "testimonial",
                 "attrs" => %{"show_rating" => false, "rating" => 4.5, "alignment" => "center"}
               }
             ]
           } =
             Jason.decode!(Demo.Store.get(id))

    {:ok, preview, _} = live(conn, "/preview/#{id}")
    assert has_element?(preview, "figure[data-alignment=center] blockquote", "Try <b>this</b>!")
    assert has_element?(preview, "figure img[src='https://example.org/lin.jpg']")
    assert has_element?(preview, "figcaption", "Lin · Partner")
    refute has_element?(preview, "blockquote b, figcaption span, form, input, textarea, select")
  end
end
