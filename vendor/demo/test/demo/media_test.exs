defmodule Demo.MediaTest do
  use ExUnit.Case, async: false
  alias BlockView.{Document, Editor, Registry}
  alias Demo.Media

  test "storage failure leaves the editor unchanged and reset permits retry" do
    {:ok, registry} = Registry.new(BlockView.Collections.Media.blocks())

    editor =
      Editor.new("media", Document.empty(), registry)
      |> Editor.handle("block_view:toggle", %{"editor_id" => "media"})

    path = Path.expand("../fixtures/media/tone.wav", __DIR__)

    entry = %{
      client_name: "tone.wav",
      client_size: File.stat!(path).size,
      client_type: "audio/wav"
    }

    assert {:error, _} = Media.insert(editor, path, %{entry | client_size: 1}, false)
    assert {:error, _} = Media.insert(editor, path, %{entry | client_name: "tone.pdf"}, false)
    for n <- 1..128, do: assert(:ok == Media.Store.put("test-#{n}", %{bytes: "x"}))
    assert {:error, "Upload storage is full." <> _} = Media.insert(editor, path, entry, false)

    assert {:error, reason} =
             Task.async(fn -> Media.Store.put("other", %{bytes: "x"}) end) |> Task.await()

    assert reason =~ "shared"
    refute reason =~ "Reset"
    Media.Store.clear()
    assert {:ok, updated} = Media.insert(editor, path, entry, false)
    assert [%{"type" => "audio"}] = updated.document["blocks"]
  end
end
