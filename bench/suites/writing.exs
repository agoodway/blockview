defmodule BlockView.Bench.Suites.Writing do
  @moduledoc false

  alias BlockView.Writing
  alias BlockView.Bench.{Fixtures, Runner}

  def run(config) do
    inputs =
      for count <- [10, 100, 1000], into: %{} do
        runs = Fixtures.rich_runs(count)
        plain = Writing.plain(runs)
        mid = div(byte_size(plain), 2)
        left = binary_part(plain, 0, mid)
        right = binary_part(plain, mid, byte_size(plain) - mid)

        {"#{count} runs",
         %{
           runs: runs,
           attrs: %{"content" => runs},
           left: left,
           right: right
         }}
      end

    jobs = %{
      "Writing.validate (runs)" => fn %{attrs: attrs} ->
        {:ok, _} = Writing.validate(BlockView.Blocks.Text, attrs)
      end,
      "Writing.plain (runs)" => fn %{runs: runs} ->
        Writing.plain(runs)
      end,
      "Writing.split_content (runs)" => fn %{runs: runs, left: left, right: right} ->
        {:ok, _, _} = Writing.split_content(runs, left, right)
      end
    }

    Runner.run_suite("writing", jobs, inputs, config)
  end
end
