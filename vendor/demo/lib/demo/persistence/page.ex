defmodule Demo.Persistence.Page do
  use Ecto.Schema
  import Ecto.Changeset

  @primary_key {:slug, :string, autogenerate: false}
  schema "pages" do
    field(:document, BlockView.Storage.Type,
      registry: &Demo.Catalog.writing_registry/0,
      storage: &__MODULE__.storage/0
    )

    field(:revision, :integer, default: 1)
    field(:draft_number, :integer, default: 1)
    field(:published_number, :integer)
  end

  def changeset(page, document) do
    page
    |> cast(%{document: document}, [:document])
    |> validate_required([:slug, :document])
    |> unique_constraint(:slug)
  end

  def storage do
    {:ok, handlers} =
      BlockView.Block.Migrations.handlers(ExampleCommerce.blocks(), %{"pricing_card" => {1, 2}})

    [
      schema_version: 2,
      migrations: %{1 => %{blocks: Map.put(handlers, "text", &upgrade_text/1)}}
    ]
  end

  defp upgrade_text(%{"body" => body} = attrs) when map_size(attrs) == 1,
    do: {:ok, %{"content" => body}}

  defp upgrade_text(attrs), do: {:ok, attrs}
end
