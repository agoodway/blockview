defmodule BlockView.Bench.Suites.Catalog do
  @moduledoc false

  alias BlockView.{Collections, Layouts, Metadata, Registry, Writing}
  alias BlockView.Bench.Runner

  def run(config) do
    builtins = BlockView.builtins()

    full =
      builtins
      |> Map.merge(Writing.blocks())
      |> Map.merge(Layouts.blocks())
      |> Map.merge(Collections.Writing.blocks())
      |> Map.merge(Collections.Marketing.blocks())
      |> Map.merge(Collections.Media.blocks())
      |> Map.merge(Collections.Interactive.blocks())

    entries =
      for {type, module} <- full do
        Metadata.entry(type, module)
      end

    inputs = %{
      "catalog" => %{
        builtins: builtins,
        full: full,
        entries: entries
      }
    }

    jobs = %{
      "Registry.new (builtins: 4)" => fn %{builtins: map} ->
        {:ok, _} = Registry.new(map)
      end,
      "Registry.new (full: 27)" => fn %{full: map} ->
        {:ok, _} = Registry.new(map)
      end,
      "Metadata.picker_groups (27)" => fn %{entries: list} ->
        Metadata.picker_groups(list)
      end,
      "Metadata.matches? filter (27)" => fn %{entries: list} ->
        Enum.filter(list, &Metadata.matches?(&1, "section heading"))
      end
    }

    Runner.run_suite("catalog", jobs, inputs, config)
  end
end
