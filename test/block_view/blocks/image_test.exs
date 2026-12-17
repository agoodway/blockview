defmodule BlockView.Blocks.ImageTest do
  use ExUnit.Case, async: true
  import Phoenix.LiveViewTest
  alias BlockView.Blocks.Image

  test "a new image has a centered placeholder without a broken src" do
    attrs = %{
      "url" => "",
      "alt" => "",
      "caption" => "",
      "alignment" => "center",
      "size" => "medium"
    }

    assert Image.defaults() == attrs
    assert {:ok, ^attrs} = Image.validate(attrs)
    html = render_image(attrs, false)
    assert html =~ ~s(id="doc-content-a")
    refute html =~ "<img"
    refute html =~ "<input"
  end

  test "image tools are opt-in and absent from preview" do
    attrs = %{Image.defaults() | "url" => "https://example.org/coast.png", "caption" => "Kalsoy"}
    assert {:ok, ^attrs} = Image.validate(attrs)
    preview = render_image(attrs, false)
    assert preview =~ ~s(src="https://example.org/coast.png")
    assert preview =~ "<figcaption>Kalsoy</figcaption>"
    refute preview =~ "phx-hook"
    refute preview =~ "data-resize"

    refute render_image(attrs, true) =~ "phx-hook"
    edit = render_image(attrs, true, true)
    assert edit =~ ~s(phx-hook="BVImage")
    assert edit =~ ~s(data-resize="left")
    assert edit =~ ~s(data-resize="right")
    assert edit =~ ~s(aria-valuenow="75")
  end

  test "other sources must be HTTPS with a host" do
    for url <- [
          "/images/kalsoy.png?large",
          "/images/other.png",
          "/uploads/files/123",
          "/images/../images/kalsoy.png",
          "http://a",
          "javascript:alert(1)",
          "data:image/png;base64,a",
          "//example.com",
          "https:///file",
          "https://bad host",
          nil,
          <<255>>
        ] do
      assert {:error, %{"url" => _}} = Image.validate(%{Image.defaults() | "url" => url})
    end
  end

  test "rejects invalid text and settings" do
    for {key, value} <- [
          {"caption", 42},
          {"alt", nil},
          {"size", "100vw"},
          {"alignment", "bottom"}
        ] do
      assert {:error, %{^key => _}} = Image.validate(Map.put(Image.defaults(), key, value))
    end
  end

  test "renders a sized, aligned figure with escaped alt and caption" do
    attrs = %{
      "url" => "https://example.org/x.png",
      "alt" => ~s(" onload="bad),
      "caption" => "<b>Hi</b>",
      "alignment" => "right",
      "size" => "small"
    }

    assert {:ok, ^attrs} = Image.validate(attrs)
    html = render_image(attrs, false)
    assert html =~ ~s(src="https://example.org/x.png")
    assert html =~ ~s(alt="&quot; onload=&quot;bad")
    assert html =~ "&lt;b&gt;Hi&lt;/b&gt;"
    assert html =~ ~s(data-alignment="right")
    assert html =~ ~s(data-size="small")
    refute html =~ "<input"
  end

  test "edits all three fields with labeled inputs" do
    html = render_image(Image.defaults(), true)
    refute html =~ "<form"

    for {field, label} <- [{"url", "Image URL"}, {"alt", "Alt text"}, {"caption", "Caption"}] do
      assert html =~ ~s(for="doc-image-#{field}-a">#{label}</label>)
      assert html =~ ~s(id="doc-image-#{field}-a")
      assert html =~ ~s(name="attrs[#{field}]")
    end
  end

  defp render_image(attrs, editing, margin \\ false) do
    render_component(&Image.render/1,
      id: "doc-content-a",
      editor_id: "doc",
      block: %{"id" => "a", "attrs" => attrs},
      margin: margin,
      editing: editing
    )
  end
end
