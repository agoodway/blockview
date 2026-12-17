Mix.ensure_application!(:tools)
Code.require_file("support/fixtures.ex", __DIR__)

defmodule BlockView.Bench.Profile do
  @moduledoc false

  alias BlockView.{Codec, Document, Operations, Storage, Writing}
  alias BlockView.Bench.Fixtures

  @scenarios [
    {"codec_load_v1", "Codec.load/2 on flat mixed v1 document"},
    {"codec_load_v2", "Codec.load/2 on nested v2 document"},
    {"doc_locate_v2", "Document.locate/2 for the last block in a nested v2 tree"},
    {"op_update_v1", "Operations.apply/3 update on last v1 block"},
    {"op_update_v2", "Operations.apply/3 update on last v2 nested block"},
    {"op_move_to_v2", "Operations.apply/3 cross-slot move_to in v2 tree"},
    {"op_reorder_v1", "Operations.apply/3 full reorder in v1"},
    {"editor_insert_v2", "Editor.handle/3 block_view:insert in v2"},
    {"editor_transform_v2", "Editor.handle/3 block_view:transform in v2"},
    {"editor_paste_v2", "Editor.handle/3 block_view:paste (5 blocks) in v2"},
    {"editor_catalog_v2", "Writing.catalog/1 for selected nested v2 block"},
    {"render_editor_v1", "BlockView.editor/1 Open Margin HTML render (v1)"},
    {"render_editor_v2", "BlockView.editor/1 Open Margin HTML render (v2)"},
    {"render_reader_v2", "BlockView.render/1 Open Margin HTML render (v2)"},
    {"storage_import_v2", "Storage.import_json/2 on nested v2 JSON"},
    {"storage_export_v2", "Storage.export_json/2 on nested v2 document"},
    {"writing_validate", "Writing.validate/2 on 1,000 formatted text runs"}
  ]

  def main(argv) do
    {opts, rest, invalid} =
      OptionParser.parse(argv,
        strict: [
          mode: :string,
          size: :integer,
          iterations: :integer,
          top: :integer,
          only_app: :boolean,
          list: :boolean,
          help: :boolean
        ],
        aliases: [m: :mode, s: :size, n: :iterations, t: :top, h: :help]
      )

    if invalid != [] do
      bad = Enum.map_join(invalid, ", ", &elem(&1, 0))
      Mix.raise("Unknown profile options: #{bad}. Pass --help for usage.")
    end

    cond do
      Keyword.get(opts, :help, false) ->
        print_help()

      Keyword.get(opts, :list, false) ->
        print_list()

      true ->
        scenario =
          List.first(rest) || Mix.raise("Missing scenario name. Pass --list to see options.")

        run(scenario, opts)
    end
  end

  defp print_help do
    IO.puts("""
    Usage: mix bench.profile SCENARIO [options]

    Options:
      -m, --mode MODE        Profiling mode: time (default), memory, calls
      -s, --size INT         Document size in blocks (default: 1000)
      -n, --iterations INT   Repetitions per profile run (default: 5)
      -t, --top INT          Number of top functions to display (default: 30)
          --only-app         Filter output to Elixir.BlockView* modules only
          --list             List available profiling scenarios
      -h, --help             Show this help message

    Examples:
      mix bench.profile codec_load_v2
      mix bench.profile render_editor_v2 --mode memory --top 25
      mix bench.profile editor_transform_v2 --only-app
    """)
  end

  defp print_list do
    IO.puts("Available profiling scenarios:")
    width = @scenarios |> Enum.map(&String.length(elem(&1, 0))) |> Enum.max()

    for {name, desc} <- @scenarios do
      IO.puts("  #{String.pad_trailing(name, width + 2)}#{desc}")
    end
  end

  defp run(name, opts) do
    size = Keyword.get(opts, :size, 1000)
    iterations = Keyword.get(opts, :iterations, 5)
    top = Keyword.get(opts, :top, 30)
    only_app = Keyword.get(opts, :only_app, false)

    type =
      case Keyword.get(opts, :mode, "time") do
        "time" -> :call_time
        "memory" -> :call_memory
        "calls" -> :call_count
        other -> Mix.raise("Invalid --mode #{inspect(other)}. Use time, memory, or calls.")
      end

    fun = build_scenario(name, size)

    # Warm up once before profiling so code loading and caches are settled.
    fun.()

    IO.puts("Profiling #{name} (size=#{size}, iterations=#{iterations}, mode=#{type})...\n")

    {_result, raw} =
      :tprof.profile(
        fn ->
          for _ <- 1..iterations, do: fun.()
          :ok
        end,
        %{type: type, report: :return}
      )

    rows =
      raw
      |> :tprof.inspect(:total, :measurement)
      |> extract_rows()
      |> maybe_filter_app(only_app)
      |> Enum.sort_by(fn {_, _, measurement, _} -> measurement end, :desc)
      |> Enum.take(top)

    print_table(rows, type)
  end

  defp extract_rows({_, _total, list}) when is_list(list) do
    for {mod, {fun, arity}, calls, measurement, _per_call, pct} <- list do
      {{mod, fun, arity}, calls, measurement, pct}
    end
  end

  defp extract_rows(map) when is_map(map) do
    map
    |> Map.values()
    |> Enum.flat_map(&extract_rows/1)
  end

  defp maybe_filter_app(rows, false), do: rows

  defp maybe_filter_app(rows, true) do
    Enum.filter(rows, fn {{mod, _, _}, _, _, _} ->
      mod |> Atom.to_string() |> String.starts_with?("Elixir.BlockView")
    end)
  end

  defp print_table(rows, :call_count) do
    formatted =
      Enum.map(rows, fn {{m, f, a}, calls, _measurement, pct} ->
        {"#{inspect(m)}.#{f}/#{a}", Integer.to_string(calls),
         :io_lib.format("~.2f%", [pct * 1.0]) |> IO.iodata_to_binary()}
      end)

    name_w =
      formatted
      |> Enum.map(&String.length(elem(&1, 0)))
      |> Enum.max(fn -> 20 end)
      |> max(20)

    header =
      String.pad_trailing("Function", name_w) <>
        " | " <> String.pad_leading("Calls", 10) <> " | " <> String.pad_leading("Share", 8)

    IO.puts(header)
    IO.puts(String.duplicate("-", String.length(header)))

    for {name, calls, pct} <- formatted do
      IO.puts(
        String.pad_trailing(name, name_w) <>
          " | " <> String.pad_leading(calls, 10) <> " | " <> String.pad_leading(pct, 8)
      )
    end
  end

  defp print_table(rows, type) do
    unit =
      case type do
        :call_time -> "Time (µs)"
        :call_memory -> "Words"
      end

    formatted =
      Enum.map(rows, fn {{m, f, a}, calls, measurement, pct} ->
        {"#{inspect(m)}.#{f}/#{a}", Integer.to_string(calls), Integer.to_string(measurement),
         :io_lib.format("~.2f%", [pct * 1.0]) |> IO.iodata_to_binary()}
      end)

    name_w =
      formatted
      |> Enum.map(&String.length(elem(&1, 0)))
      |> Enum.max(fn -> 20 end)
      |> max(20)

    header =
      String.pad_trailing("Function", name_w) <>
        " | " <>
        String.pad_leading("Calls", 10) <>
        " | " <> String.pad_leading(unit, 12) <> " | " <> String.pad_leading("Share", 8)

    IO.puts(header)
    IO.puts(String.duplicate("-", String.length(header)))

    for {name, calls, meas, pct} <- formatted do
      IO.puts(
        String.pad_trailing(name, name_w) <>
          " | " <>
          String.pad_leading(calls, 10) <>
          " | " <> String.pad_leading(meas, 12) <> " | " <> String.pad_leading(pct, 8)
      )
    end
  end

  defp build_scenario("codec_load_v1", size) do
    v1 = Fixtures.flat_mixed_v1(size)
    fn -> {:ok, _} = Codec.load(v1.raw, v1.registry) end
  end

  defp build_scenario("codec_load_v2", size) do
    v2 = Fixtures.nested_v2(size)
    fn -> {:ok, _} = Codec.load(v2.raw, v2.registry) end
  end

  defp build_scenario("doc_locate_v2", size) do
    v2 = Fixtures.nested_v2(size)
    fn -> Document.locate(v2.document, v2.last_id) end
  end

  defp build_scenario("op_update_v1", size) do
    v1 = Fixtures.flat_text_v1(size)

    fn ->
      {:ok, _} =
        Operations.apply(
          v1.document,
          {:update, v1.last_id, %{"content" => "Edited"}},
          v1.registry
        )
    end
  end

  defp build_scenario("op_update_v2", size) do
    v2 = Fixtures.nested_v2(size)

    fn ->
      {:ok, _} =
        Operations.apply(
          v2.document,
          {:update, v2.last_text_id, %{"content" => "Edited"}},
          v2.registry
        )
    end
  end

  defp build_scenario("op_move_to_v2", size) do
    v2 = Fixtures.nested_v2(size)

    fn ->
      {:ok, _} =
        Operations.apply(
          v2.document,
          {:move_to, v2.last_text_id, {v2.first_column_id, "content"}, 0},
          v2.registry
        )
    end
  end

  defp build_scenario("op_reorder_v1", size) do
    v1 = Fixtures.flat_text_v1(size)
    ids = Enum.reverse(v1.ids)
    fn -> {:ok, _} = Operations.apply(v1.document, {:reorder, ids}, v1.registry) end
  end

  defp build_scenario("editor_insert_v2", size) do
    v2 = Fixtures.nested_v2(size)
    ed = Fixtures.editor(v2.document, v2.registry, selected_id: v2.last_text_id)
    fn -> Fixtures.dispatch(ed, "insert", %{"type" => "text", "after_id" => v2.last_text_id}) end
  end

  defp build_scenario("editor_transform_v2", size) do
    v2 = Fixtures.nested_v2(size)
    ed = Fixtures.editor(v2.document, v2.registry, selected_id: v2.last_text_id)

    fn ->
      Fixtures.dispatch(ed, "transform", %{
        "id" => v2.last_text_id,
        "type" => "heading",
        "attrs" => %{"level" => "h2"}
      })
    end
  end

  defp build_scenario("editor_paste_v2", size) do
    v2 = Fixtures.nested_v2(size)
    clip = Fixtures.paste_fragment(5, v2.registry)
    ed = Fixtures.editor(v2.document, v2.registry, selected_id: v2.last_text_id, clipboard: clip)
    fn -> Fixtures.dispatch(ed, "paste", %{"data" => clip, "after_id" => v2.last_text_id}) end
  end

  defp build_scenario("editor_catalog_v2", size) do
    v2 = Fixtures.nested_v2(size)
    ed = Fixtures.editor(v2.document, v2.registry, selected_id: v2.last_text_id)
    fn -> Writing.catalog(ed) end
  end

  defp build_scenario("render_editor_v1", size) do
    v1 = Fixtures.flat_text_v1(size)
    ed = Fixtures.editor(v1.document, v1.registry, selected_id: v1.last_id)
    fn -> Fixtures.render_editor_html(ed, margin: true) end
  end

  defp build_scenario("render_editor_v2", size) do
    v2 = Fixtures.nested_v2(size)
    ed = Fixtures.editor(v2.document, v2.registry, selected_id: v2.last_text_id)
    fn -> Fixtures.render_editor_html(ed, margin: true) end
  end

  defp build_scenario("render_reader_v2", size) do
    v2 = Fixtures.nested_v2(size)
    fn -> Fixtures.render_reader_html(v2.document, v2.registry, margin: true) end
  end

  defp build_scenario("storage_import_v2", size) do
    v2 = Fixtures.nested_v2(size)
    {:ok, json} = Storage.export_json(v2.document, v2.registry)
    fn -> {:ok, _} = Storage.import_json(json, v2.registry) end
  end

  defp build_scenario("storage_export_v2", size) do
    v2 = Fixtures.nested_v2(size)
    fn -> {:ok, _} = Storage.export_json(v2.document, v2.registry) end
  end

  defp build_scenario("writing_validate", size) do
    attrs = %{"content" => Fixtures.rich_runs(size)}
    fn -> {:ok, _} = Writing.validate(BlockView.Blocks.Text, attrs) end
  end

  defp build_scenario(unknown, _size) do
    Mix.raise("Unknown profiling scenario #{inspect(unknown)}. Pass --list to see options.")
  end
end

BlockView.Bench.Profile.main(System.argv())
