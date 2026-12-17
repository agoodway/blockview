defmodule Demo.DiskMediaTest do
  use ExUnit.Case, async: false
  alias Demo.Media.Disk

  @tag :tmp_dir
  test "uploads are immutable, scoped to a document and independent of the client filename", %{
    tmp_dir: dir
  } do
    old = System.get_env("BLOCK_VIEW_UPLOAD_DIR")
    System.put_env("BLOCK_VIEW_UPLOAD_DIR", dir)

    on_exit(fn ->
      if old,
        do: System.put_env("BLOCK_VIEW_UPLOAD_DIR", old),
        else: System.delete_env("BLOCK_VIEW_UPLOAD_DIR")
    end)

    context = %{actor: :editor, document_id: "../notes"}
    path = "test/fixtures/media/blue.png"

    file = %{
      path: path,
      name: "../photo.png",
      size: File.stat!(path).size,
      mime: "image/png",
      request_id: BlockView.Document.new_id()
    }

    assert {:error, :forbidden} = Disk.upload(file, %{context | actor: :reader})
    assert {:ok, %{kind: :image, source: {:asset, id}} = asset} = Disk.upload(file, context)
    assert {:ok, ^asset} = Disk.upload(file, context)
    assert [stored] = Path.wildcard(Path.join(dir, "*/*.png"))
    refute String.contains?(stored, "photo.png")
    assert File.read!(stored) == File.read!(path)
    assert %{} == Disk.resolve([id], %{context | document_id: "other"})
    assert %{^id => url} = Disk.resolve([id], context)
    ["media", "disk", key, ^id] = String.split(url, "/", trim: true)
    assert {:ok, %{mime: "image/png"}} = Disk.fetch(key, id)
    assert {:error, :invalid} = Disk.fetch("../", id)
    assert {:error, :invalid} = Disk.fetch(key, "../photo.png")
    File.rm!(stored)
    assert %{} == Disk.resolve([id], context)
  end
end
