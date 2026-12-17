defmodule BlockView.ControlsTest do
  use ExUnit.Case, async: true
  import Phoenix.LiveViewTest
  alias BlockView.Controls

  test "menu filters labels case insensitively and preserves insertion point" do
    html =
      render_component(&Controls.menu/1,
        editor_id: "left",
        entries: [{"text", "Text"}, {"image", "Image"}],
        after_id: "a",
        query: "MaG"
      )

    assert html =~ ~s(phx-value-type="image")
    assert html =~ ~s(phx-value-after_id="a")
    refute html =~ ~s(phx-value-type="text")
    assert html =~ ~s(name="editor_id" value="left")
  end

  test "settings select current value and submit scoped attributes" do
    html =
      render_component(&Controls.settings/1,
        editor_id: "left",
        block: %{"id" => "a", "attrs" => %{"size" => "big"}},
        settings: [%{key: "size", label: "Size", options: [{"Small", "small"}, {"Big", "big"}]}]
      )

    assert html =~ ~s(name="attrs[size]")
    assert html =~ ~s(value="big" selected)
    assert html =~ ~s(phx-value-id="a")
  end
end
