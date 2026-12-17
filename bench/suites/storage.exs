defmodule BlockView.Bench.Suites.Storage do
  @moduledoc false

  alias BlockView.Storage
  alias BlockView.Bench.{Fixtures, Runner}

  def run(config) do
    migrations = %{
      1 => %{
        blocks: %{
          "heading" => fn attrs -> {:ok, Map.put_new(attrs, "alignment", "left")} end,
          "callout" => fn attrs -> {:ok, Map.put_new(attrs, "tone", "info")} end
        }
      }
    }

    inputs =
      for size <- config.sizes, into: %{} do
        v1 = Fixtures.flat_mixed_v1(size)
        v2 = Fixtures.nested_v2(size)

        {:ok, v1_json} = Storage.export_json(v1.document, v1.registry)
        {:ok, v2_json} = Storage.export_json(v2.document, v2.registry)
        {:ok, v2_envelope} = Storage.dump(v2.document, v2.registry, schema_version: 1)

        {"#{size} blocks",
         %{
           v1: v1,
           v2: v2,
           v1_json: v1_json,
           v2_json: v2_json,
           v2_envelope: v2_envelope,
           migrations: migrations
         }}
      end

    jobs = %{
      "Storage.export_json (v1)" => fn %{v1: v1} ->
        {:ok, _} = Storage.export_json(v1.document, v1.registry)
      end,
      "Storage.export_json (v2)" => fn %{v2: v2} ->
        {:ok, _} = Storage.export_json(v2.document, v2.registry)
      end,
      "Storage.import_json (v1)" => fn %{v1: v1, v1_json: json} ->
        {:ok, _} = Storage.import_json(json, v1.registry)
      end,
      "Storage.import_json (v2)" => fn %{v2: v2, v2_json: json} ->
        {:ok, _} = Storage.import_json(json, v2.registry)
      end,
      "Storage.load + migrate (v2)" => fn %{v2: v2, v2_envelope: env, migrations: migrations} ->
        {:ok, _} =
          Storage.load(env, v2.registry, schema_version: 2, migrations: migrations)
      end
    }

    Runner.run_suite("storage", jobs, inputs, config)
  end
end
