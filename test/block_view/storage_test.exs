defmodule BlockView.StorageTest do
  use ExUnit.Case, async: true

  alias BlockView.Storage

  @doc_v1 JSON.decode!(File.read!("test/fixtures/document_v1.json"))

  test "JSON envelope round trips and bare documents stay valid" do
    registry = BlockView.builtins()
    assert {:ok, bytes} = Storage.export_json(@doc_v1, registry)
    assert JSON.decode!(bytes) == %{"schema_version" => 1, "document" => @doc_v1}
    assert {:ok, @doc_v1} = Storage.import_json(bytes, registry)
    assert {:ok, @doc_v1} = Storage.import_json(JSON.encode!(@doc_v1), registry)
    assert {:error, :too_large} = Storage.import_json(bytes, registry, max_bytes: 4)
    assert {:error, :too_large} = Storage.export_json(@doc_v1, registry, max_bytes: 4)
    assert {:error, {0, :unknown_type}} = Storage.export_json(@doc_v1, %{})
  end

  test "rejects ambiguous, malformed, oversized depth and untrusted input" do
    for json <- [
          nil,
          <<255>>,
          "[",
          "null",
          "{}{}",
          JSON.encode!(@doc_v1) <> "x",
          ~s({"version":2,"version":1,"blocks":[]}),
          ~s({"version":1,"blocks":[],"revision":1}),
          ~s({"schema_version":1,"document":{"version":1,"blocks":[]},"id":2}),
          ~s({"schema_version":0,"document":{"version":1,"blocks":[]}}),
          ~s({"version":1,"blocks":[{"type":"Elixir.System","id":"a","attrs":{}}]})
        ] do
      assert {:error, _} = Storage.import_json(json, BlockView.builtins())
    end
  end

  defmodule Nested do
    def defaults, do: %{"data" => nil}
    def validate(attrs), do: {:ok, attrs}
  end

  test "JSON import accepts 64 containers but rejects a 65th before validation" do
    registry = %{"nested" => Nested}

    bytes = fn depth ->
      data = Enum.reduce(1..depth, "leaf", fn _, child -> [child] end)

      JSON.encode!(%{
        "version" => 1,
        "blocks" => [%{"id" => "x", "type" => "nested", "attrs" => %{"data" => data}}]
      })
    end

    assert {:ok, _} = Storage.import_json(bytes.(60), registry)
    assert {:error, :invalid_json} = Storage.import_json(bytes.(61), registry)
  end

  test "host document steps precede block upgrades, each version runs once" do
    old = %{
      "version" => 1,
      "blocks" => [%{"id" => "a", "type" => "paragraph", "attrs" => %{"body" => "hello"}}]
    }

    opts = [
      schema_version: 3,
      migrations: %{
        1 => %{
          document: fn doc -> {:ok, put_in(doc, ["blocks", Access.at(0), "type"], "text")} end,
          blocks: %{"text" => fn %{"body" => text} -> {:ok, %{"content" => text}} end}
        },
        2 => %{
          blocks: %{
            "text" => fn attrs -> {:ok, Map.update!(attrs, "content", &String.capitalize/1)} end
          }
        }
      }
    ]

    registry = BlockView.builtins()
    assert {:ok, @doc_v1} = Storage.load(old, registry, opts)
    assert {:ok, %{"schema_version" => 3} = data} = Storage.dump(@doc_v1, registry, opts)
    assert {:ok, @doc_v1} = Storage.load(data, registry, schema_version: 3)
    assert {:error, :future_schema} = Storage.load(data, registry)
    assert {:error, {:missing_migration, 1}} = Storage.load(old, registry, schema_version: 2)
  end

  test "migration errors and invalid final documents are rejected" do
    for callback <- [fn _ -> {:error, :bad} end, fn _ -> raise "bad" end, fn _ -> nil end] do
      assert {:error, {:migration, 1, _}} =
               Storage.load(@doc_v1, %{},
                 schema_version: 2,
                 migrations: %{1 => %{document: callback}}
               )
    end

    steps = %{1 => %{blocks: %{"text" => fn _ -> {:ok, %{}} end}}}

    assert {:error, {0, :invalid_attributes}} =
             Storage.load(@doc_v1, BlockView.builtins(), schema_version: 2, migrations: steps)
  end

  test "block steps reach nested slots without changing identities or order" do
    doc = %{
      "version" => 2,
      "blocks" => [
        %{
          "id" => "c",
          "type" => "container",
          "attrs" => BlockView.Layouts.Container.defaults(),
          "slots" => %{
            "content" =>
              @doc_v1["blocks"] ++
                [%{"id" => "b", "type" => "text", "attrs" => %{"content" => "Second"}}]
          }
        }
      ]
    }

    steps = %{
      1 => %{
        blocks: %{
          "text" => fn attrs -> {:ok, Map.update!(attrs, "content", &String.upcase/1)} end
        }
      }
    }

    registry = Map.merge(BlockView.builtins(), BlockView.Layouts.blocks())
    assert {:ok, upgraded} = Storage.load(doc, registry, schema_version: 2, migrations: steps)

    expected =
      doc
      |> put_in(
        ["blocks", Access.at(0), "slots", "content", Access.at(0), "attrs", "content"],
        "HELLO"
      )
      |> put_in(
        ["blocks", Access.at(0), "slots", "content", Access.at(1), "attrs", "content"],
        "SECOND"
      )

    assert upgraded == expected
  end
end
