defmodule Minimal do
  use Phoenix.Component

  defmodule Note do
    use Phoenix.Component

    def render(assigns) do
      ~H"""
      <aside id={@id}>{@block["attrs"]["content"]}</aside>
      """
    end
  end

  defmodule Book do
    @behaviour BlockView.PublicationTheme

    @impl true
    def theme do
      %{classes: %{root: "book", text: "published-text"}, renderers: %{"text" => Note}}
    end
  end

  def photo(assigns) do
    ~H"""
    <BlockView.render
      id="photo"
      document={@document}
      registry={@registry}
      media_urls={%{"a_1" => "/media/blue.png"}}
    />
    """
  end

  def render(assigns) do
    ~H"""
    <BlockView.editor editor={@editor} margin={false} />
    <BlockView.render id="output" document={@editor.document} registry={@editor.registry} />
    <BlockView.render id="book" document={@editor.document} registry={@editor.registry} theme={Book} />
    <BlockView.render
      id="classic"
      document={@editor.document}
      registry={@editor.registry}
      margin={false}
    />
    <BlockView.render id="plain" document={@editor.document} registry={@editor.registry} headless />
    """
  end
end

alias BlockView.{Codec, Document, Editor, Registry}

false = Code.ensure_loaded?(Ecto)
initial = %{revision: 0, draft_number: 0, published_number: nil}
{:ok, saved} = BlockView.Storage.Lifecycle.next(initial, :save)

{:ok, %{revision: 2, draft_number: 1, published_number: 1}} =
  BlockView.Storage.Lifecycle.next(saved, :publish)

{:ok, %{registry: layouts, assets: []}} = BlockView.Collection.compose([BlockView.Layouts])

column = %{
  "type" => "column",
  "id" => "root",
  "attrs" => %{"align" => "start", "gap" => "medium"}
}

{:error, {0, :forbidden_child}} = Codec.load(%{"version" => 1, "blocks" => [column]}, layouts)
{:ok, _} = Codec.load(%{"version" => 2, "blocks" => []}, Map.take(layouts, ["section"]))
{:ok, registry} = Registry.new(BlockView.builtins())
editor = Editor.new("draft", Document.empty(), registry)
editor = Editor.handle(editor, "block_view:toggle", %{"editor_id" => "draft"})
editor = Editor.handle(editor, "block_view:insert", %{"editor_id" => "draft", "type" => "text"})
%{"version" => 1, "blocks" => [%{"type" => "text"}]} = document = editor.document
{:ok, ^document} = Codec.load(document, registry)

[%{"id" => id}] = document["blocks"]

editor =
  Editor.handle(editor, "block_view:update", %{
    "editor_id" => "draft",
    "id" => id,
    "attrs" => %{"content" => "<coast>"}
  })

{:ok, document} = Codec.load(editor.document, registry)

html =
  Minimal.render(%{editor: editor, __changed__: nil})
  |> Phoenix.HTML.Safe.to_iodata()
  |> IO.iodata_to_binary()

true = String.contains?(html, "<textarea")
true = String.contains?(html, ~s(class="book"))
1 = length(Regex.scan(~r/published-text/, html))
true = String.contains?(html, ~s(class="bv-block published-text"))
true = String.contains?(html, ~s(<aside id="book-content-#{id}">&lt;coast&gt;</aside>))
true = String.contains?(html, ~s(<p id="classic-content-#{id}" class="bv-text">&lt;coast&gt;</p>))
true = String.contains?(html, ~s(data-bv-reader="headless"))
true = String.contains?(html, ~s(<p id="plain-content-#{id}" class="bv-text">&lt;coast&gt;</p>))
false = String.contains?(html, ["<coast>", "phx-hook="])
ids = Regex.scan(~r/\sid="([^"]+)"/, html, capture: :all_but_first)
true = ids == Enum.uniq(ids)
^document = editor.document
attrs = Map.put(BlockView.Blocks.Image.defaults(), "asset_id", "a_1")
image = %{"id" => "square", "type" => "image", "attrs" => attrs}
{:ok, managed} = Codec.load(%{"version" => 1, "blocks" => [image]}, registry)
[{"a_1", :image}] = BlockView.Media.Source.references(managed)

photo =
  Minimal.photo(%{document: managed, registry: registry, __changed__: nil})
  |> Phoenix.HTML.Safe.to_iodata()
  |> IO.iodata_to_binary()

true = String.contains?(photo, ~s(src="/media/blue.png"))
false = String.contains?(photo, ["phx-hook=", "data-bv-media-picker"])
false = Code.ensure_loaded?(Ecto)
IO.puts("Minimal consumer passed without Ecto or hooks")
