defmodule Demo.Persistence.Repo.Migrations.CreateMediaAssets do
  use Ecto.Migration

  def change do
    create table(:media_assets) do
      add(:token, :string, null: false)
      add(:owner, :string, null: false)
      add(:request_id, :string, null: false)
      add(:kind, :string, null: false)
      add(:mime, :string, null: false)
      add(:name, :string, null: false)
      add(:search_name, :string, null: false)
      add(:size, :integer, null: false)
      add(:bytes, :binary, null: false)
      timestamps(type: :utc_datetime_usec, updated_at: false)
    end

    create(unique_index(:media_assets, [:token]))
    create(unique_index(:media_assets, [:owner, :request_id]))

    create table(:media_grants, primary_key: false) do
      add(:slug, :string, null: false)
      add(:token, references(:media_assets, column: :token, type: :string), null: false)
    end

    create(unique_index(:media_grants, [:slug, :token]))
  end
end
