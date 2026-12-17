defmodule Demo.PersistenceMigrationTest do
  use ExUnit.Case, async: false

  defmodule UpgradeRepo do
    use Ecto.Repo, otp_app: :demo, adapter: Ecto.Adapters.SQLite3
  end

  alias Demo.Persistence.Repo.Migrations

  @migrations [
    {20_261_213_000_000, Migrations.CreatePages},
    {20_261_216_000_000, Migrations.AddPageRevisions}
  ]
  @moduletag :tmp_dir

  setup %{tmp_dir: dir} do
    start_supervised!(
      {UpgradeRepo,
       database: Path.join(dir, "upgrade.sqlite3"), journal_mode: :delete, pool_size: 2}
    )

    :ok
  end

  test "upgrade preserves bytes and lock without publishing" do
    Ecto.Migrator.run(UpgradeRepo, @migrations, :up, to: 20_261_213_000_000, log: false)
    bytes = ~s({ "version":1, "blocks":[] })

    UpgradeRepo.query!(
      "INSERT INTO pages(slug,document,revision) VALUES ('old',?,42),('broken','{',7)",
      [bytes]
    )

    migrate()

    assert [[42, 1, nil, ^bytes]] =
             rows(
               "SELECT revision,draft_number,published_number,document FROM pages WHERE slug='old'"
             )

    assert [[7, 1, nil, "{"]] =
             rows(
               "SELECT revision,draft_number,published_number,document FROM pages WHERE slug='broken'"
             )

    assert [["broken", 1, "initial", "{"], ["old", 1, "initial", ^bytes]] =
             rows("SELECT slug,number,kind,document FROM page_revisions ORDER BY slug")

    initial = UpgradeRepo.get_by!(Demo.Persistence.PageRevision, slug: "old", number: 1)
    assert %DateTime{time_zone: "Etc/UTC", microsecond: {_, 6}} = initial.inserted_at
    assert initial.restored_from == nil

    assert {:error, %Exqlite.Error{message: message}} =
             UpgradeRepo.query("INSERT INTO page_revisions SELECT * FROM page_revisions")

    assert message =~ "UNIQUE"

    Ecto.Migrator.run(UpgradeRepo, @migrations, :down, step: 1, log: false)
    assert [["broken", "{", 7], ["old", ^bytes, 42]] = rows("SELECT * FROM pages ORDER BY slug")
  end

  test "fresh installation starts with no snapshots" do
    migrate()
    assert [] = rows("SELECT * FROM page_revisions")
  end

  defp migrate, do: Ecto.Migrator.run(UpgradeRepo, @migrations, :up, all: true, log: false)
  defp rows(sql), do: UpgradeRepo.query!(sql).rows
end
