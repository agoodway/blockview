defmodule Demo.Catalog do
  @examples %{
    "callout" => DemoWeb.Blocks.Callout,
    "byline" => DemoWeb.Blocks.Byline,
    "testimonial" => DemoWeb.Blocks.Testimonial
  }
  @collections [
    Demo.WritingGallery,
    ExampleCommerce,
    BlockView.Collections.Media,
    BlockView.Collections.Interactive,
    BlockView.Layouts
  ]

  for {type, block} <- BlockView.Collections.Media.blocks() do
    defmodule Module.concat(__MODULE__, Macro.camelize(type)) do
      @behaviour BlockView.Block
      @block block
      defdelegate metadata(), to: @block
      defdelegate optional_attributes(), to: @block
      defdelegate defaults(), to: @block
      defdelegate render(assigns), to: @block

      def validate(attrs) do
        with {:ok, normalized} <- @block.validate(attrs) do
          Demo.Catalog.check_media(normalized)
        end
      end
    end
  end

  def check_media(attrs) do
    case delivery_field(attrs) do
      nil ->
        {:ok, attrs}

      key ->
        {:error, %{key => "Use a permanent URL or choose an item from the media library."}}
    end
  end

  defp delivery_field(%{"items" => items}) do
    if Enum.any?(items, &delivery_field/1), do: "items"
  end

  defp delivery_field(attrs),
    do: Enum.find(~w(url captions), &delivery_path?(attrs[&1]))

  defp delivery_path?(path) when is_binary(path),
    do: String.starts_with?(path, ["/uploads/files/", "/media/author/", "/media/public/"])

  defp delivery_path?(_), do: false

  def examples, do: @examples

  def writing_registry do
    {:ok, registry} = BlockView.Registry.new(Map.merge(registry(), BlockView.Writing.blocks()))
    registry
  end

  def journal_registry do
    {:ok, registry} =
      BlockView.Registry.new(
        writing_registry()
        |> Map.replace!("byline", DemoWeb.Blocks.JournalByline)
        |> Map.replace!("image", DemoWeb.Blocks.JournalImage)
        |> Map.replace!("columns", BlockView.Layouts.ResizableColumns)
      )

    registry
  end

  def registry do
    {:ok, %{registry: blocks}} =
      BlockView.Collection.compose([BlockView.builtins(), @examples | @collections])

    blocks =
      Enum.reduce(BlockView.Collections.Media.blocks(), blocks, fn {type, _}, registry ->
        Map.replace!(registry, type, Module.concat(__MODULE__, Macro.camelize(type)))
      end)

    {:ok, registry} =
      BlockView.Registry.new(
        Map.replace!(blocks, "live_component", DemoWeb.InteractiveLive.Widgets)
      )

    registry
  end
end
