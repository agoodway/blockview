defmodule BlockView.EditorViewTest do
  use ExUnit.Case, async: true
  import Phoenix.LiveViewTest
  alias BlockView.Test.SampleBlock

  defp editor do
    %BlockView.Editor{
      id: "first",
      registry: %{"text" => SampleBlock},
      selected_id: "a",
      panel: nil,
      errors: %{},
      mode: :edit,
      query: "",
      document: Jason.decode!(File.read!("test/fixtures/document_v1.json"))
    }
  end

  test "classic controls scope actions to editor, suppress unsupported settings and keep drag optional" do
    html = render_component(&BlockView.editor/1, editor: editor(), margin: false)
    assert html =~ ~s(phx-value-editor_id="first")
    assert html =~ ~s(phx-value-id="a")
    assert html =~ "Move up"
    refute html =~ "Settings"
    refute html =~ "phx-hook"
    refute html =~ "data-block-handle"

    assert render_component(&BlockView.editor/1, editor: editor(), sortable: true) =~
             "BlockViewSortable"
  end

  test "switch to display removes controls except the mode toggle" do
    html =
      render_component(&BlockView.editor/1, editor: %{editor() | mode: :view}, sortable: true)

    assert html =~ "Hello"
    refute html =~ "Delete"
    refute html =~ "<form"
    refute html =~ "data-block-handle"
  end

  test "custom registry without text can still insert other blocks" do
    state = %{
      editor()
      | panel: :menu,
        selected_id: nil,
        registry: %{"sample" => SampleBlock},
        document: BlockView.Document.empty()
    }

    html = render_component(&BlockView.editor/1, editor: state)
    refute html =~ "Add text"
    assert html =~ ~s(phx-value-type="sample")
  end

  test "block ids cannot collide with another block's form" do
    state = editor()
    [a] = state.document["blocks"]
    doc = %{state.document | "blocks" => [a, %{a | "id" => "a-form"}]}
    html = render_component(&BlockView.editor/1, editor: %{state | document: doc})
    ids = html |> LazyHTML.from_fragment() |> LazyHTML.query("[id]") |> LazyHTML.attribute("id")
    assert ids == Enum.uniq(ids)
  end
end
