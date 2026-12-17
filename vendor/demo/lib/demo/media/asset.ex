defmodule Demo.Media.Asset do
  use Ecto.Schema

  schema "media_assets" do
    field(:token, :string)
    field(:owner, :string)
    field(:request_id, :string)
    field(:kind, Ecto.Enum, values: [:image, :audio, :video, :file])
    field(:mime, :string)
    field(:name, :string)
    field(:search_name, :string)
    field(:size, :integer)
    field(:bytes, :binary)
    timestamps(type: :utc_datetime_usec, updated_at: false)
  end
end
