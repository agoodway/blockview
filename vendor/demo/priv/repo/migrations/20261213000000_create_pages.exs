defmodule Demo.Persistence.Repo.Migrations.CreatePages do
  use Ecto.Migration

  def change do
    create table(:pages, primary_key: false) do
      add(:slug, :string, primary_key: true)
      add(:document, :map, null: false)
      add(:revision, :integer, null: false, default: 1)
    end
  end
end
