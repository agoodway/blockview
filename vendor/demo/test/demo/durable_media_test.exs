defmodule Demo.DurableMediaTest do
  use ExUnit.Case, async: false
  alias Demo.Media.Durable
  alias BlockView.Document

  setup do
    path = "test/fixtures/media/blue.png"

    %{
      context: %{actor: {:author, Document.new_id()}, document_id: Document.new_id()},
      upload: %{
        path: path,
        name: "Blue.png",
        size: File.stat!(path).size,
        mime: "image/png",
        request_id: Document.new_id()
      }
    }
  end

  test "inspection and permission precede storage", %{context: context, upload: file} do
    assert {:error, :invalid} = Durable.upload(%{file | mime: "audio/wav"}, context)
    assert {:error, :too_large} = Durable.upload(%{file | size: 6_000_000}, context)
    assert {:error, :forbidden} = Durable.upload(file, %{context | actor: :reader})
    assert {:ok, [], nil} = Durable.list("", nil, context)
  end

  test "Unicode search uses the same normalization on both sides", %{
    context: context,
    upload: file
  } do
    {:ok, _} = Durable.upload(%{file | name: "Été.png"}, context)
    assert {:ok, [%{label: "Été.png"}], nil} = Durable.list("été", nil, context)
  end

  test "delivery URLs must not be saved as independent sources" do
    for path <- ["/media/public/page/token", "/media/author/page/token/signature"] do
      assert {:error, _} = Demo.Catalog.File.validate(%{"url" => path, "label" => "File"})

      assert {:error, _} =
               Demo.Catalog.Gallery.validate(%{"items" => [%{"url" => path, "alt" => ""}]})
    end
  end

  test "idempotent upload and scoped search with stable pages", %{context: context, upload: file} do
    assert {:ok, %{source: {:asset, id}} = asset} = Durable.upload(file, context)
    assert {:ok, ^asset} = Durable.upload(file, context)

    for i <- 1..20 do
      assert {:ok, _} =
               Durable.upload(
                 %{file | request_id: Document.new_id(), name: "Blue#{i}.png"},
                 context
               )
    end

    assert {:ok, page, cursor} = Durable.list("BLUE", nil, context)
    assert length(page) == 20
    assert {:ok, [%{source: {:asset, ^id}}], nil} = Durable.list("blue", cursor, context)
    assert {:ok, [], nil} = Durable.list("", nil, %{context | document_id: Document.new_id()})
    assert {:error, :forbidden} = Durable.authorize(%{context | actor: :reader}, :attach, id)
  end

  test "wrong scope and kind are rejected, grants reuse bytes", %{context: context, upload: file} do
    {:ok, %{source: {:asset, id}}} = Durable.upload(file, context)
    target = %{context | document_id: Document.new_id()}

    doc = %{
      "version" => 1,
      "blocks" => [
        %{
          "id" => "photo",
          "type" => "image",
          "attrs" => Map.put(BlockView.Blocks.Image.defaults(), "asset_id", id)
        }
      ]
    }

    assert {:error, :forbidden} = Durable.validate_refs(doc, target)
    assert {:error, :forbidden} = Durable.validate_pairs([{id, :video}], context)
    assert :ok = Durable.grant_copy(context.document_id, target.document_id, doc)
    assert :ok = Durable.validate_refs(doc, target)
    assert %{^id => _} = Durable.resolve([id], target)
  end

  defmodule UpgradeRepo do
    use Ecto.Repo, otp_app: :demo, adapter: Ecto.Adapters.SQLite3
  end

  @tag :tmp_dir
  test "adding media leaves old drafts and publications intact", %{tmp_dir: dir} do
    start_supervised!(
      {UpgradeRepo,
       database: Path.join(dir, "upgrade.sqlite3"), journal_mode: :delete, pool_size: 2}
    )

    alias Demo.Persistence.Repo.Migrations

    migrations = [
      {20_261_213_000_000, Migrations.CreatePages},
      {20_261_216_000_000, Migrations.AddPageRevisions},
      {20_261_216_000_001, Migrations.CreateMediaAssets}
    ]

    Ecto.Migrator.run(UpgradeRepo, migrations, :up, to: 20_261_213_000_000, log: false)

    UpgradeRepo.query!(
      "INSERT INTO pages(slug,document,revision) VALUES ('old',?,5),('other',?,9)",
      [JSON.encode!(Document.empty()), "{}"]
    )

    Ecto.Migrator.run(UpgradeRepo, migrations, :up, to: 20_261_216_000_000, log: false)
    UpgradeRepo.query!("UPDATE pages SET published_number=1 WHERE slug='old'")

    snapshot = fn ->
      for table <- ~w(pages page_revisions),
          do: UpgradeRepo.query!("SELECT * FROM #{table} ORDER BY slug").rows
    end

    before = snapshot.()
    assert [_] = Ecto.Migrator.run(UpgradeRepo, migrations, :up, all: true, log: false)
    assert snapshot.() == before
  end
end
