defmodule Minimal.MixProject do
  use Mix.Project

  def project do
    [
      app: :minimal,
      version: "0.1.0",
      deps: [{:block_view, path: System.fetch_env!("BLOCK_VIEW_PATH")}, {:jason, "~> 1.4"}]
    ]
  end
end
