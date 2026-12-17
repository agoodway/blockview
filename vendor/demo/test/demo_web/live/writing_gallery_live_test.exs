defmodule DemoWeb.WritingGalleryLiveTest do
  use DemoWeb.ConnCase, async: true
  import Phoenix.LiveViewTest
  import DemoWeb.EditorHelpers

  test "gallery examples use both collections without replacing the host callout" do
    assert Demo.Catalog.registry()["callout"] == DemoWeb.Blocks.Callout
    refute Map.has_key?(Demo.WritingGallery.blocks(), "callout")

    assert Demo.WritingGallery.blocks()["writing_callout"] ==
             BlockView.Collections.Writing.Callout

    doc = Demo.WritingGallery.document()

    assert Enum.sort(Enum.map(doc["blocks"], & &1["type"])) ==
             Enum.sort(Map.keys(Demo.WritingGallery.blocks()))

    assert {:ok, ^doc} =
             BlockView.Codec.load(Jason.decode!(Jason.encode!(doc)), Demo.WritingGallery.blocks())
  end

  test "editing each example and its settings updates the read-only page", %{conn: conn} do
    {:ok, view, _} = live(conn, "/writing-blocks")
    click(view, "Edit", "#writing")

    examples = [
      {"quote", %{content: "Quoted", attribution: "Robin"}, %{alignment: "center"},
       "figure[data-alignment=center] figcaption", "Robin"},
      {"list", %{items: "First\nSecond"}, %{style: "bulleted"}, "ul li", "Second"},
      {"checklist", %{"items" => %{"0" => %{"text" => "Sign up"}}}, %{completed: "keep"},
       "ul[data-completed=keep] li", "Sign up"},
      {"code", %{content: "<script>"}, %{language: "elixir", wrap: "on"},
       "figure[data-wrap=on] code", "<script>"},
      {"writing_callout", %{content: "Check dates"}, %{tone: "warning"},
       "aside[data-tone=warning]", "Check dates"},
      {"hero", %{title: "Workshop", content: "Introduction"}, %{level: "h3", alignment: "right"},
       "div[data-alignment=right] h3", "Workshop"},
      {"button", %{label: "Read", url: "https://example.org/read"},
       %{alignment: "left", style: "solid"},
       "div[data-style=solid] a[href='https://example.org/read']", "Read"},
      {"marketing_testimonial", %{name: "Lee", role: "Editor", content: "A great day"},
       %{alignment: "center"}, "figure[data-alignment=center] figcaption", "Lee"},
      {"pricing", %{plan: "Basic", price: "$75", period: "annually", features: "Help\nAccess"},
       %{style: "standard"}, "article[data-style=standard] li", "Access"}
    ]

    for {id, fields, settings, _, _} <- examples do
      block_action(view, "writing", "select", id)
      view |> form("#writing-form-#{id}", attrs: fields) |> render_change()
      block_action(view, "writing", "settings", id)
      view |> form("#writing-settings-#{id} form", attrs: settings) |> render_submit()
      refute has_element?(view, "[role=alert]")
    end

    click(view, "View", "#writing")
    refute has_element?(view, "#writing form")

    for {id, _, _, selector, text} <- examples do
      assert has_element?(view, "[data-block-id='#{id}'] #{selector}", text)
    end
  end
end
