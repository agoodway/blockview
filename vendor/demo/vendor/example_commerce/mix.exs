defmodule ExampleCommerce.MixProject do
  use Mix.Project

  def project do
    [
      app: :example_commerce,
      version: "0.1.0",
      elixir: "~> 1.20",
      description: "Example pricing card collection for BlockView",
      package: [
        files: ~w(lib priv/static mix.exs README.md),
        licenses: ["MIT"],
        links: %{"Source" => "https://github.com/agoodway/blockview"}
      ],
      deps: [block_view()]
    ]
  end

  defp block_view do
    case System.get_env("BLOCK_VIEW_PATH") do
      nil -> {:block_view, "~> 0.1.0"}
      path -> {:block_view, path: path}
    end
  end
end
