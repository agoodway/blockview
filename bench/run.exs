Code.require_file("support/fixtures.ex", __DIR__)
Code.require_file("support/runner.ex", __DIR__)

for suite <- BlockView.Bench.Runner.suite_names() do
  Code.require_file("suites/#{suite}.exs", __DIR__)
end

alias BlockView.Bench.Runner

config = Runner.parse_args(System.argv())

cond do
  config.help ->
    Runner.print_help()

  config.list ->
    IO.puts("Available suites:")
    Enum.each(Runner.suite_names(), &IO.puts("  - #{&1}"))

  true ->
    suite_modules = %{
      "codec" => BlockView.Bench.Suites.Codec,
      "operations" => BlockView.Bench.Suites.Operations,
      "editor" => BlockView.Bench.Suites.Editor,
      "render" => BlockView.Bench.Suites.Render,
      "storage" => BlockView.Bench.Suites.Storage,
      "writing" => BlockView.Bench.Suites.Writing,
      "catalog" => BlockView.Bench.Suites.Catalog
    }

    entries =
      Enum.flat_map(config.only, fn name ->
        Map.fetch!(suite_modules, name).run(config)
      end)

    Runner.maybe_write_summary(entries, config)
    Runner.maybe_print_comparison(entries, config)
end
