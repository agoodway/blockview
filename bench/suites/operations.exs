defmodule BlockView.Bench.Suites.Operations do
  @moduledoc false

  alias BlockView.Operations
  alias BlockView.Bench.{Fixtures, Runner}

  def run(config) do
    inputs =
      for size <- config.sizes, into: %{} do
        v1 = Fixtures.flat_text_v1(size)
        v2 = Fixtures.nested_v2(size)

        {"#{size} blocks",
         %{
           v1: v1,
           v2: v2,
           v1_reversed_ids: Enum.reverse(v1.ids)
         }}
      end

    jobs = %{
      "update (v1 last)" => fn %{v1: v1} ->
        {:ok, _} =
          Operations.apply(
            v1.document,
            {:update, v1.last_id, %{"content" => "Updated last block"}},
            v1.registry
          )
      end,
      "update (v2 last)" => fn %{v2: v2} ->
        {:ok, _} =
          Operations.apply(
            v2.document,
            {:update, v2.last_text_id, %{"content" => "Updated nested block"}},
            v2.registry
          )
      end,
      "insert (v1 append)" => fn %{v1: v1} ->
        {:ok, _} = Operations.apply(v1.document, {:insert, "text", nil}, v1.registry)
      end,
      "insert_into (v2 column)" => fn %{v2: v2} ->
        {:ok, _} =
          Operations.apply(
            v2.document,
            {:insert_into, "text", {v2.last_column_id, "content"}},
            v2.registry
          )
      end,
      "duplicate (v2 leaf)" => fn %{v2: v2} ->
        {:ok, _} = Operations.apply(v2.document, {:duplicate, v2.last_text_id}, v2.registry)
      end,
      "delete (v2 last)" => fn %{v2: v2} ->
        {:ok, _} = Operations.apply(v2.document, {:delete, v2.last_text_id}, v2.registry)
      end,
      "move_to (v2 cross-slot)" => fn %{v2: v2} ->
        {:ok, _} =
          Operations.apply(
            v2.document,
            {:move_to, v2.last_text_id, {v2.first_column_id, "content"}, 0},
            v2.registry
          )
      end,
      "reorder (v1 all)" => fn %{v1: v1, v1_reversed_ids: ids} ->
        {:ok, _} = Operations.apply(v1.document, {:reorder, ids}, v1.registry)
      end
    }

    Runner.run_suite("operations", jobs, inputs, config)
  end
end
