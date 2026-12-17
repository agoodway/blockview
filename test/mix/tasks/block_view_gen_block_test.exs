defmodule BlockView.GenBlockTest do
  use ExUnit.Case, async: false
  import ExUnit.CaptureIO

  @source "lib/shop_web/blocks/pricing_card.ex"
  @test_path "test/shop_web/blocks/pricing_card_test.exs"

  setup do
    dir =
      Path.join(
        System.tmp_dir!(),
        "block_view_" <> Base.url_encode64(:crypto.strong_rand_bytes(12))
      )

    File.mkdir!(dir)
    on_exit(fn -> File.rm_rf!(dir) end)

    File.write!(Path.join(dir, "mix.exs"), """
    defmodule Shop.MixProject do
      use Mix.Project
      def project, do: [app: :shop, version: "0.1.0"]
    end
    """)

    [tmp_dir: dir]
  end

  defp generate(dir, args) do
    capture_io(fn ->
      Mix.Project.in_project(:shop, dir, fn _ ->
        Mix.Task.rerun("block_view.gen.block", args)
      end)
    end)
  end

  test "creates formatted files and a passing test in a host project", %{tmp_dir: dir} do
    output = generate(dir, ["PricingCard"])
    assert output =~ ~s("pricing_card" => ShopWeb.Blocks.PricingCard)
    assert output =~ "/playground/gallery?type=pricing_card"

    for path <- [@source, @test_path] do
      code = File.read!(Path.join(dir, path))
      assert IO.iodata_to_binary(Code.format_string!(code)) <> "\n" == code
    end

    paths = Path.join(Mix.Project.build_path(), "lib/*/ebin")

    run_test = """
    ExUnit.start(autorun: false)
    Code.require_file("#{@test_path}")
    %{total: 1, failures: 0, skipped: 0, excluded: 0} = ExUnit.run()
    """

    args = ["-pa", paths, "-r", @source, "-e", run_test]
    {log, result} = System.cmd("elixir", args, cd: dir, stderr_to_stdout: true)
    assert result == 0, log
  end

  test "accepts a web namespace", %{tmp_dir: dir} do
    assert generate(dir, ["PricingCard", "--web-module", "Store.Web"]) =~
             "Store.Web.Blocks.PricingCard"

    assert File.exists?(Path.join(dir, "lib/store/web/blocks/pricing_card.ex"))
  end

  test "invalid arguments create nothing", %{tmp_dir: dir} do
    for args <- [
          [],
          ["lower"],
          ["../Card"],
          ["One.Two"],
          ["Card", "--web-module", "bad/path"],
          ["Card", "--force"]
        ] do
      assert_raise Mix.Error, fn -> generate(dir, args) end
    end

    assert File.ls!(dir) == ["mix.exs"]
  end

  for {present, absent} <- [{@source, @test_path}, {@test_path, @source}] do
    test "preserves #{present} and writes nothing else", %{tmp_dir: dir} do
      path = Path.join(dir, unquote(present))
      File.mkdir_p!(Path.dirname(path))
      File.write!(path, "edited")
      assert_raise Mix.Error, fn -> generate(dir, ["PricingCard"]) end
      assert File.read!(path) == "edited"
      refute File.exists?(Path.join(dir, unquote(absent)))
    end
  end
end
