defmodule Demo.Profile do
  import Phoenix.Component, only: [sigil_H: 2]
  alias BlockView.{Codec, Document, Editor}
  @sizes [100, 500, 1000]
  def sizes, do: @sizes

  def run(size, registry) when size in @sizes do
    blocks =
      for index <- 1..size do
        %{
          "id" => "p#{index}",
          "type" => "text",
          "attrs" => %{"content" => "Observation #{index} — Low tide along the creek."}
        }
      end

    raw = %{"version" => 1, "blocks" => blocks}
    {load, {:ok, document}} = :timer.tc(fn -> Codec.load(raw, registry) end)
    editor = Demo.Playground.editing("lab-" <> Document.new_id(), document, registry)

    params = %{
      "editor_id" => editor.id,
      "id" => "p#{size}",
      "attrs" => %{"content" => "Final observation — High tide."}
    }

    {update, changed} = :timer.tc(fn -> Editor.handle(editor, "block_view:update", params) end)

    {render, html} =
      :timer.tc(fn ->
        editor_html(%{editor: changed})
        |> Phoenix.HTML.Safe.to_iodata()
        |> IO.iodata_to_binary()
      end)

    {changed,
     %{
       size: size,
       load: load,
       update: update,
       render: render,
       json_bytes: byte_size(Jason.encode!(changed.document)),
       html_bytes: byte_size(html)
     }}
  end

  defp editor_html(assigns) do
    ~H"""
    <BlockView.editor editor={@editor} sortable={true} />
    """
  end
end
