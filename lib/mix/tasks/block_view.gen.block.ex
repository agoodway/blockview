defmodule Mix.Tasks.BlockView.Gen.Block do
  use Mix.Task

  @shortdoc "Generates a BlockView block and its test"
  @moduledoc """
  Run `mix block_view.gen.block PricingCard` inside a host app.
  Use `--web-module ShopWeb` to override the web namespace.
  """

  @impl true
  def run(args) do
    if Mix.Project.umbrella?(), do: Mix.raise("Run this task in the target umbrella child app")

    {opts, names, invalid} = OptionParser.parse(args, strict: [web_module: :string])
    app = Mix.Project.config() |> Keyword.fetch!(:app) |> Atom.to_string()
    web = Keyword.get(opts, :web_module, Macro.camelize(app) <> "Web")

    unless invalid == [] and match?([_], names) and
             Regex.match?(~r/\A[A-Z][a-zA-Z0-9]*\z/, hd(names)) and
             Regex.match?(~r/\A[A-Z][a-zA-Z0-9_]*(\.[A-Z][a-zA-Z0-9_]*)*\z/, web),
           do: Mix.raise("Usage: mix block_view.gen.block PricingCard [--web-module ShopWeb]")

    [name] = names
    type = Macro.underscore(name)
    module = "#{web}.Blocks.#{name}"
    base = "#{Macro.underscore(web)}/blocks/#{type}"
    source = "lib/#{base}.ex"
    test = "test/#{base}_test.exs"

    for path <- [source, test] do
      if File.lstat(path) != {:error, :enoent}, do: Mix.raise("Cannot create #{path}")
    end

    label = Phoenix.Naming.humanize(type)
    block = format(block_source(module, label))
    spec = format(test_source(module, type, label))
    File.mkdir_p!(Path.dirname(source))
    File.mkdir_p!(Path.dirname(test))
    create!(source, block)

    try do
      create!(test, spec)
    rescue
      error ->
        File.rm(source)
        reraise error, __STACKTRACE__
    end

    Mix.shell().info("""
    Created #{source} and #{test}
    Add this entry to your block registry:
      "#{type}" => #{module}
    Run mix test #{test}
    In a host with the demo gallery, visit /playground/gallery?type=#{type}
    """)
  end

  defp create!(path, contents) do
    case File.write(path, contents, [:exclusive]) do
      :ok -> :ok
      {:error, reason} -> Mix.raise("Cannot create #{path}: #{:file.format_error(reason)}")
    end
  end

  defp format(code), do: [Code.format_string!(code), "\n"]

  defp block_source(module, label) do
    """
    defmodule #{module} do
      use BlockView.Block

      block "#{label}" do
        field(:title, :string, default: "#{label}")
      end

      def display(assigns) do
        ~H\"\"\"
        <h2 id={@id}>{@attrs["title"]}</h2>
        \"\"\"
      end
    end
    """
  end

  defp test_source(module, type, label) do
    """
    defmodule #{module}Test do
      use ExUnit.Case, async: true
      import Phoenix.LiveViewTest
      alias BlockView.{Document, Operations, Registry}

      test "inserts and renders the default title" do
        assert {:ok, registry} = Registry.new(%{"#{type}" => #{module}})
        assert {:ok, document} = Operations.apply(Document.empty(), {:insert, "#{type}", nil}, registry)
        html = render_component(&BlockView.render/1, id: "preview", registry: registry, document: document)
        assert html =~ "#{label}"
      end
    end
    """
  end
end
