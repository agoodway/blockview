defmodule BlockView.RendererTest do
  use ExUnit.Case, async: true
  import Phoenix.LiveViewTest
  alias BlockView.Test.SampleBlock

  test "Open Margin wraps reader blocks by default and classic renders content directly" do
    args = [
      id: "reader",
      registry: BlockView.builtins(),
      document: %{
        "version" => 1,
        "blocks" => [%{"id" => "intro", "type" => "text", "attrs" => %{"content" => "Intro"}}]
      }
    ]

    margin =
      " > .bv-list > .bv-block[data-block-id=intro][data-block-type=text] > .bv-content > .bv-text#reader-content-intro"

    for {options, selector} <- [
          {[],
           "#reader:not([class])[data-block-view][data-bv][data-bv-theme=light][data-editing=false]" <>
             margin},
          {[theme: "dark"],
           "#reader:not([class])[data-block-view][data-bv][data-bv-theme=dark][data-editing=false]" <>
             margin},
          {[margin: false],
           "#reader:not([class])[data-block-view][data-bv-theme=light][data-editing=false]:not([data-bv]) > .bv-text#reader-content-intro"}
        ] do
      html = render_component(&BlockView.render/1, options ++ args)

      assert html |> LazyHTML.from_fragment() |> LazyHTML.query(selector) |> LazyHTML.text() ==
               "Intro"
    end
  end

  test "bare headless readers omit styling attributes and blank classes" do
    for classes <- [%{}, %{root: "   "}] do
      html =
        render_component(&BlockView.render/1,
          id: "plain",
          document: BlockView.Document.empty(),
          registry: BlockView.builtins(),
          classes: classes,
          headless: true
        )

      assert html =~ ~r/^<div id="plain" data-bv-reader="headless">\s*<\/div>\s*$/
    end
  end

  test "renders in document order, escapes content, and leaves unavailable blocks inert" do
    blocks =
      for {id, type} <- [{"a", "text"}, {"b", "missing"}, {"c", "text"}] do
        %{"id" => id, "type" => type, "attrs" => %{"content" => "<#{id}>"}}
      end

    html =
      render_component(&BlockView.render/1,
        id: "preview",
        registry: %{"text" => SampleBlock},
        document: %{"version" => 1, "blocks" => blocks}
      )

    assert html =~
             ~r/preview-content-a.*&lt;a&gt;.*Unavailable block.*preview-content-c.*&lt;c&gt;/s

    refute html =~ "&lt;b&gt;"
    refute html =~ ~r/<form|<button|phx-hook|phx-click/
  end
end
