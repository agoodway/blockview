defmodule BlockView.Blocks.DividerTest do
  use ExUnit.Case, async: true
  import Phoenix.LiveViewTest
  alias BlockView.Blocks.Divider

  test "accepts only the advertised divider settings" do
    attrs = %{
      "style" => "solid",
      "thickness" => "medium",
      "width" => "wide",
      "spacing" => "medium"
    }

    assert attrs == Divider.defaults()
    assert {:ok, ^attrs} = Divider.validate(attrs)

    for key <- Map.keys(attrs) do
      assert {:error, %{^key => _}} = Divider.validate(Map.put(attrs, key, "0; color: red"))
      assert {:error, %{^key => _}} = Divider.validate(Map.delete(attrs, key))
    end
  end

  test "editing and display use a semantic rule with settings applied separately" do
    attrs = %{
      "style" => "double",
      "thickness" => "large",
      "width" => "narrow",
      "spacing" => "small"
    }

    assert {:ok, ^attrs} = Divider.validate(attrs)

    for editing <- [true, false] do
      html =
        render_component(&Divider.render/1,
          id: "doc-content-a",
          editor_id: "doc",
          block: %{"attrs" => attrs},
          editing: editing
        )

      assert html =~ "<hr"
      assert html =~ ~s(id="doc-content-a")

      for {key, value} <- attrs do
        assert html =~ ~s(data-#{key}="#{value}")
      end

      refute html =~ "<form"
      refute html =~ "<select"
    end
  end
end
