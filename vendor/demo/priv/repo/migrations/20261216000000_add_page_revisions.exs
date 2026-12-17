defmodule Demo.Persistence.Repo.Migrations.AddPageRevisions do
  @moduledoc """
  Stop writers before migrating and restart them on the new code together.
  Back up the database before rollback. Rolling back deletes history and
  publication pointers, retaining only the latest draft and its lock.
  """
  use Ecto.Migration

  def up do
    alter table(:pages) do
      add(:draft_number, :integer, null: false, default: 1)
      add(:published_number, :integer)
    end

    create table(:page_revisions, primary_key: false) do
      add(:slug, references(:pages, column: :slug, type: :string), primary_key: true, null: false)
      add(:number, :integer, primary_key: true, null: false)
      add(:document, :map, null: false)
      add(:kind, :string, null: false)
      add(:restored_from, :integer)
      add(:inserted_at, :utc_datetime_usec, null: false)
    end

    execute("""
    INSERT INTO page_revisions (slug, number, document, kind, inserted_at)
    SELECT slug, 1, document, 'initial', strftime('%Y-%m-%dT%H:%M:%f000Z', 'now')
    FROM pages
    """)
  end

  def down do
    drop(table(:page_revisions))

    alter table(:pages) do
      remove(:published_number)
      remove(:draft_number)
    end
  end
end
