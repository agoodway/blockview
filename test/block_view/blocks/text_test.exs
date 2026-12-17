defmodule BlockView.Blocks.TextTest do
  use ExUnit.Case, async: true
  import Phoenix.LiveViewTest
  alias BlockView.Blocks.Text

  test "accepts up to 10,000 graphemes and rejects non-text" do
    assert Text.defaults() == %{"content" => ""}
    content = String.duplicate("é", 10_000)
    attrs = %{"content" => content}
    assert {:ok, ^attrs} = Text.validate(attrs)

    for bad <- [content <> "a", nil, 42, <<255>>] do
      assert {:error, %{"content" => _}} = Text.validate(%{"content" => bad})
    end
  end

  test "display escapes markup and retains line breaks" do
    html = render_text("<em>one</em>\ntwo", false)
    assert html =~ ~s(id="doc-content-a")
    assert html =~ "&lt;em&gt;one&lt;/em&gt;\ntwo"
    refute html =~ "<textarea"
  end

  test "the Text label targets the scoped textarea inside the host form" do
    html = render_text("</textarea>", true)
    assert html =~ ~s(<label for="doc-content-a">Text</label>)
    assert html =~ ~s(<textarea id="doc-content-a")
    assert html =~ ~s(name="attrs[content]")
    assert html =~ "&lt;/textarea&gt;"
    refute html =~ "<form"
  end

  defp render_text(content, editing) do
    render_component(&Text.render/1,
      id: "doc-content-a",
      editor_id: "doc",
      block: %{"attrs" => %{"content" => content}},
      editing: editing
    )
  end
end
