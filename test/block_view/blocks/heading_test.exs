defmodule BlockView.Blocks.HeadingTest do
  use ExUnit.Case, async: true
  import Phoenix.LiveViewTest
  alias BlockView.Blocks.Heading

  test "defaults to a left-aligned second-level heading" do
    assert Heading.defaults() == %{"content" => "", "level" => "h2", "alignment" => "left"}
    assert {:ok, _} = Heading.validate(Heading.defaults())
  end

  test "renders only the six heading levels, with escaped content" do
    for tag <- ~w(h1 h2 h3 h4 h5 h6) do
      attrs = %{"level" => tag, "content" => "<b>", "alignment" => "right"}
      assert {:ok, ^attrs} = Heading.validate(attrs)
      html = render_heading(attrs, false)
      assert html =~ "<#{tag} "
      assert html =~ ~s(id="doc-content-a")
      assert html =~ ~s(data-alignment="right")
      assert html =~ "&lt;b&gt;"
      refute html =~ "<input"
    end
  end

  test "rejects unknown settings and malformed content" do
    for {key, value} <- [
          {"level", "h7"},
          {"level", "script"},
          {"alignment", "justify"},
          {"content", []}
        ] do
      assert {:error, %{^key => _}} = Heading.validate(Map.put(Heading.defaults(), key, value))
    end
  end

  test "never emits an arbitrary tag even when called directly" do
    html = render_heading(%{Heading.defaults() | "level" => "script"}, false)
    refute html =~ "<script"
  end

  test "edits just the heading text in the supplied form" do
    html = render_heading(%{Heading.defaults() | "content" => "Title"}, true)
    assert html =~ ~s(<label for="doc-content-a">Heading</label>)
    assert html =~ ~s(<input id="doc-content-a")
    assert html =~ ~s(name="attrs[content]")
    assert html =~ ~s(value="Title")
    refute html =~ "<form"
  end

  defp render_heading(attrs, editing) do
    render_component(&Heading.render/1,
      id: "doc-content-a",
      editor_id: "doc",
      block: %{"attrs" => attrs},
      editing: editing
    )
  end
end
