defmodule Demo.Persistence.PageRevision do
  use Ecto.Schema

  @primary_key false
  schema "page_revisions" do
    field(:slug, :string, primary_key: true)
    field(:number, :integer, primary_key: true)
    field(:document, :map)
    field(:kind, :string)
    field(:restored_from, :integer)
    timestamps(type: :utc_datetime_usec, updated_at: false)
  end
end
