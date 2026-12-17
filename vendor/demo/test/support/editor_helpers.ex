defmodule DemoWeb.EditorHelpers do
  import Phoenix.LiveViewTest

  def click(view, label, scope \\ "#sheet-main") do
    view |> element("#{scope} button", ~r/^\s*#{Regex.escape(label)}\s*$/) |> render_click()
  end

  def type_content(view, text, scope \\ "#sheet-main") do
    selector = "#{scope} form[phx-change='block_view:update']"
    view |> form(selector <> ":has(textarea)", attrs: %{content: text}) |> render_change()
  end

  def block_action(view, editor, action, id, params \\ %{}) do
    render_hook(view, "block_view:" <> action, Map.merge(params, %{editor_id: editor, id: id}))
  end

  def insert(view, type) do
    view |> element("[role=option][phx-value-type='#{type}']") |> render_click()
  end

  def ids(view, scope \\ "") do
    view
    |> render()
    |> LazyHTML.from_fragment()
    |> LazyHTML.query(String.trim("#{scope} [data-block-id]"))
    |> LazyHTML.attribute("data-block-id")
  end
end
