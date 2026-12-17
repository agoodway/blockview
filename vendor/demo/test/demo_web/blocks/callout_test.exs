defmodule DemoWeb.Blocks.CalloutTest do
  use ExUnit.Case, async: true
  import Phoenix.LiveViewTest
  alias DemoWeb.Blocks.Callout

  test "only plain text and known tones are accepted" do
    assert Callout.defaults() == %{"content" => "", "tone" => "info"}

    for tone <- ~w(info warning) do
      attrs = %{"content" => "Look", "tone" => tone}
      assert {:ok, ^attrs} = Callout.validate(attrs)
    end

    assert {:error, %{"tone" => _}} = Callout.validate(%{"tone" => "urgent", "content" => ""})
    assert {:error, %{"content" => _}} = Callout.validate(%{"tone" => "info", "content" => 0})
  end

  test "escaped text in display and an inline field in edit mode" do
    assigns = %{
      id: "main-a",
      editor_id: "main",
      editing: false,
      block: %{
        "id" => "a",
        "type" => "callout",
        "attrs" => %{"content" => "<script>", "tone" => "warning"}
      }
    }

    html = render_component(&Callout.render/1, assigns)
    assert html =~ "&lt;script&gt;"
    assert html =~ "warning"
    refute html =~ "<textarea"
    edit = render_component(&Callout.render/1, %{assigns | editing: true})
    assert edit =~ ~s(name="attrs[content]")
    refute edit =~ "<form"
  end
end
