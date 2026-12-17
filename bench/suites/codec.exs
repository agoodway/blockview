defmodule BlockView.Bench.Suites.Codec do
  @moduledoc false

  alias BlockView.{Codec, Document}
  alias BlockView.Bench.{Fixtures, Runner}

  def run(config) do
    full_reg = Fixtures.full_registry()

    inputs =
      for size <- config.sizes, into: %{} do
        v1 = Fixtures.flat_mixed_v1(size)
        v2 = Fixtures.nested_v2(size)
        {"#{size} blocks", %{v1: v1, v2: v2, full_reg: full_reg}}
      end

    jobs = %{
      "Codec.load (v1 flat)" => fn %{v1: v1} ->
        {:ok, _} = Codec.load(v1.raw, v1.registry)
      end,
      "Codec.load (v2 nested)" => fn %{v2: v2} ->
        {:ok, _} = Codec.load(v2.raw, v2.registry)
      end,
      "Codec.migrate (v1 -> v2)" => fn %{v1: v1, full_reg: full_reg} ->
        {:ok, _} = Codec.migrate(v1.raw, full_reg)
      end,
      "Document.entries (v2 nested)" => fn %{v2: v2} ->
        Document.entries(v2.document)
      end,
      "Document.locate (v1 last)" => fn %{v1: v1} ->
        Document.locate(v1.document, v1.last_id)
      end,
      "Document.locate (v2 last)" => fn %{v2: v2} ->
        Document.locate(v2.document, v2.last_id)
      end
    }

    Runner.run_suite("codec", jobs, inputs, config)
  end
end
