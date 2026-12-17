defmodule BlockView.Bench.Runner do
  @moduledoc """
  CLI option parser, Benchee runner, baseline persistence and cross-suite diffing.
  """

  @results_dir Path.expand("../results", __DIR__)
  @default_sizes [100, 1000]

  @suite_order ~w(codec operations editor render storage writing catalog)

  def suite_names, do: @suite_order

  def parse_args(argv) do
    {opts, rest, invalid} =
      OptionParser.parse(argv,
        strict: [
          only: :string,
          sizes: :string,
          quick: :boolean,
          warmup: :float,
          time: :float,
          memory_time: :float,
          reduction_time: :float,
          reductions: :boolean,
          save: :string,
          compare: :string,
          list: :boolean,
          help: :boolean
        ],
        aliases: [
          o: :only,
          s: :sizes,
          q: :quick,
          h: :help
        ]
      )

    if invalid != [] do
      bad = Enum.map_join(invalid, ", ", &elem(&1, 0))
      Mix.raise("Unknown benchmark options: #{bad}. Pass --help for usage.")
    end

    if rest != [] do
      Mix.raise(
        "Unexpected positional arguments: #{Enum.join(rest, " ")}. Pass --help for usage."
      )
    end

    quick = Keyword.get(opts, :quick, false)
    reductions = Keyword.get(opts, :reductions, false)

    %{
      only: parse_suites(Keyword.get(opts, :only)),
      sizes: parse_sizes(Keyword.get(opts, :sizes)),
      quick: quick,
      warmup: Keyword.get(opts, :warmup, if(quick, do: 0.2, else: 1.0)),
      time: Keyword.get(opts, :time, if(quick, do: 0.5, else: 2.0)),
      memory_time: Keyword.get(opts, :memory_time, if(quick, do: 0.2, else: 0.5)),
      reduction_time: Keyword.get(opts, :reduction_time, if(reductions, do: 0.5, else: 0.0)),
      save: Keyword.get(opts, :save),
      compare: Keyword.get(opts, :compare),
      list: Keyword.get(opts, :list, false),
      help: Keyword.get(opts, :help, false)
    }
  end

  defp parse_suites(nil), do: @suite_order

  defp parse_suites(raw) do
    selected =
      raw
      |> String.split(",", trim: true)
      |> Enum.map(&String.trim/1)
      |> Enum.uniq()

    unknown = selected -- @suite_order

    if unknown != [] do
      Mix.raise(
        "Unknown suite(s): #{Enum.join(unknown, ", ")}. Available: #{Enum.join(@suite_order, ", ")}"
      )
    end

    selected
  end

  defp parse_sizes(nil), do: @default_sizes

  defp parse_sizes(raw) do
    sizes =
      raw
      |> String.split(",", trim: true)
      |> Enum.map(fn token ->
        case Integer.parse(String.trim(token)) do
          {n, ""} when n >= 20 -> n
          _ -> Mix.raise("Invalid size #{inspect(token)}. Sizes must be integers >= 20.")
        end
      end)
      |> Enum.uniq()
      |> Enum.sort()

    if sizes == [], do: @default_sizes, else: sizes
  end

  def print_help do
    IO.puts("""
    Usage: mix bench [options]

    Options:
      -o, --only SUITES       Comma-separated suites to run
                              Available: #{Enum.join(@suite_order, ", ")}
      -s, --sizes SIZES       Comma-separated document sizes (default: 100,1000)
      -q, --quick             Fast iteration mode (warmup 0.2s, time 0.5s, memory 0.2s)
          --warmup FLOAT      Warmup duration in seconds (default: 1.0)
          --time FLOAT        Measurement duration in seconds (default: 2.0)
          --memory-time FLOAT Memory measurement duration in seconds (default: 0.5; 0 disables)
          --reductions        Enable BEAM reduction counting (0.5s)
          --reduction-time F  BEAM reduction measurement duration in seconds (default: 0.0)
          --save TAG          Save Benchee snapshots & summary JSON under bench/results/TAG
          --compare TAG       Compare current run against saved TAG under bench/results/TAG
          --list              List available suites and exit
      -h, --help              Show this help message

    Examples:
      mix bench --quick --only codec
      mix bench --save baseline
      mix bench --compare baseline --only codec,operations
      mix bench --sizes 100,500,1000 --only render --reductions
    """)
  end

  @doc "Run a single named Benchee suite using the parsed CLI config."
  def run_suite(suite_name, jobs, inputs, config) do
    IO.puts("\n" <> String.duplicate("=", 76))
    IO.puts("Suite: #{suite_name} (sizes: #{Enum.join(config.sizes, ", ")})")
    IO.puts(String.duplicate("=", 76))

    benchee_opts =
      [
        inputs: inputs,
        warmup: config.warmup,
        time: config.time,
        memory_time: config.memory_time,
        reduction_time: config.reduction_time,
        formatters: [
          {Benchee.Formatters.Console, extended_statistics: true}
        ]
      ]
      |> maybe_put_save(suite_name, config.save)
      |> maybe_put_load(suite_name, config.compare)

    suite = Benchee.run(jobs, benchee_opts)
    extract_summary(suite_name, suite)
  end

  defp maybe_put_save(opts, _suite_name, nil), do: opts

  defp maybe_put_save(opts, suite_name, tag) do
    dir = Path.join(@results_dir, tag)
    File.mkdir_p!(dir)
    path = Path.join(dir, "#{suite_name}.benchee")
    Keyword.put(opts, :save, path: path, tag: tag)
  end

  defp maybe_put_load(opts, _suite_name, nil), do: opts

  defp maybe_put_load(opts, suite_name, tag) do
    path = Path.join([@results_dir, tag, "#{suite_name}.benchee"])

    if File.exists?(path) do
      Keyword.put(opts, :load, path)
    else
      IO.puts(:stderr, "Note: no saved snapshot at #{path}; running without Benchee load.")
      opts
    end
  end

  defp extract_summary(suite_name, %Benchee.Suite{scenarios: scenarios}) do
    # Only record scenarios from the current run (tag == nil or current save tag).
    scenarios
    |> Enum.filter(&is_nil(&1.tag))
    |> Enum.map(fn scenario ->
      rt = scenario.run_time_data.statistics
      mem = scenario.memory_usage_data.statistics
      red = scenario.reductions_data.statistics

      %{
        "suite" => suite_name,
        "job" => scenario.job_name,
        "input" => scenario.input_name,
        "median_us" => ns_to_us(rt && rt.median),
        "average_us" => ns_to_us(rt && rt.average),
        "p99_us" => ns_to_us(rt && rt.percentiles && Map.get(rt.percentiles, 99)),
        "ips" => round_num(rt && rt.ips),
        "memory_bytes" => round_num(mem && mem.median),
        "reductions" => round_num(red && red.median)
      }
    end)
  end

  defp ns_to_us(nil), do: nil
  defp ns_to_us(ns), do: Float.round(ns / 1_000.0, 2)

  defp round_num(nil), do: nil
  defp round_num(n) when is_integer(n), do: n
  defp round_num(n) when is_float(n), do: Float.round(n, 2)

  @doc "Persist JSON summary when `--save TAG` is given."
  def maybe_write_summary(_entries, %{save: nil}), do: :ok

  def maybe_write_summary(entries, %{save: tag} = config) do
    dir = Path.join(@results_dir, tag)
    File.mkdir_p!(dir)
    path = Path.join(dir, "summary.json")

    payload = %{
      "tag" => tag,
      "recorded_at" => DateTime.utc_now() |> DateTime.to_iso8601(),
      "elixir" => System.version(),
      "otp" => System.otp_release(),
      "schedulers" => System.schedulers_online(),
      "sizes" => config.sizes,
      "entries" => merge_existing_entries(path, entries)
    }

    File.write!(path, JSON.encode!(payload) <> "\n")
    IO.puts("\nSaved summary to #{Path.relative_to_cwd(path)}")
  end

  defp merge_existing_entries(path, new_entries) do
    if File.exists?(path) do
      case JSON.decode(File.read!(path)) do
        {:ok, %{"entries" => existing}} when is_list(existing) ->
          new_keys = MapSet.new(new_entries, &{&1["suite"], &1["job"], &1["input"]})

          kept =
            Enum.reject(existing, fn e ->
              MapSet.member?(new_keys, {e["suite"], e["job"], e["input"]})
            end)

          kept ++ new_entries

        _ ->
          new_entries
      end
    else
      new_entries
    end
  end

  @doc "Print a concise cross-suite comparison table against `--compare TAG`."
  def maybe_print_comparison(_entries, %{compare: nil}), do: :ok

  def maybe_print_comparison(entries, %{compare: tag}) do
    path = Path.join([@results_dir, tag, "summary.json"])

    if File.exists?(path) do
      case JSON.decode(File.read!(path)) do
        {:ok, %{"entries" => baseline}} ->
          print_diff_table(tag, baseline, entries)

        _ ->
          :ok
      end
    else
      :ok
    end
  end

  defp print_diff_table(tag, baseline, current) do
    base_map = Map.new(baseline, &{{&1["suite"], &1["job"], &1["input"]}, &1})

    rows =
      for entry <- current,
          base = Map.get(base_map, {entry["suite"], entry["job"], entry["input"]}),
          not is_nil(base),
          not is_nil(base["median_us"]),
          not is_nil(entry["median_us"]) do
        time_delta = pct_change(base["median_us"], entry["median_us"])
        mem_delta = pct_change(base["memory_bytes"], entry["memory_bytes"])

        {
          "#{entry["suite"]} / #{entry["job"]} [#{entry["input"]}]",
          format_us(base["median_us"]),
          format_us(entry["median_us"]),
          format_delta(time_delta),
          format_delta(mem_delta)
        }
      end

    if rows != [] do
      IO.puts("\n" <> String.duplicate("=", 96))
      IO.puts("Comparison Summary vs #{tag} (negative % = faster / less memory)")
      IO.puts(String.duplicate("=", 96))

      name_width =
        rows
        |> Enum.map(&String.length(elem(&1, 0)))
        |> Enum.max()
        |> max(24)

      header =
        String.pad_trailing("Benchmark", name_width) <>
          " | " <>
          String.pad_leading("Base", 11) <>
          " | " <>
          String.pad_leading("Now", 11) <>
          " | " <>
          String.pad_leading("Time Δ", 9) <>
          " | " <> String.pad_leading("Mem Δ", 9)

      IO.puts(header)
      IO.puts(String.duplicate("-", String.length(header)))

      for {name, b, c, td, md} <- rows do
        IO.puts(
          String.pad_trailing(name, name_width) <>
            " | " <>
            String.pad_leading(b, 11) <>
            " | " <>
            String.pad_leading(c, 11) <>
            " | " <>
            String.pad_leading(td, 9) <>
            " | " <> String.pad_leading(md, 9)
        )
      end
    end
  end

  defp pct_change(nil, _), do: nil
  defp pct_change(_, nil), do: nil
  defp pct_change(base, _) when base == 0, do: nil
  defp pct_change(base, curr), do: Float.round((curr - base) / base * 100.0, 1)

  defp format_us(us) when us >= 1_000.0, do: "#{Float.round(us / 1_000.0, 2)} ms"
  defp format_us(us), do: "#{us} µs"

  defp format_delta(nil), do: "n/a"
  defp format_delta(d) when d > 0, do: "+#{d}%"
  defp format_delta(d), do: "#{d}%"
end
