defmodule Demo.Publications do
  defmodule Editorial do
    @behaviour BlockView.PublicationTheme
    @impl true
    def theme, do: %{classes: %{root: "book-reader", heading: "book-title"}}
  end

  defmodule Documentation do
    @behaviour BlockView.PublicationTheme
    @impl true
    def theme, do: %{classes: %{root: "docs-reader", code: "code-sample"}}
  end

  defmodule Marketing do
    @behaviour BlockView.PublicationTheme
    @impl true
    def theme, do: %{classes: %{root: "marketing-reader", image: "illustration"}}
  end

  defmodule Minimal do
    @behaviour BlockView.PublicationTheme
    @impl true
    def theme, do: %{classes: %{root: "minimal-reader"}}
  end

  @spec all() :: [%{key: String.t(), label: String.t(), options: map()}]
  def all do
    [
      %{key: "open", label: "Open Margin", options: %{}},
      %{key: "editorial", label: "Editorial", options: %{theme: Editorial}},
      %{key: "docs", label: "Documentation", options: %{theme: Documentation}},
      %{key: "marketing", label: "Marketing", options: %{theme: Marketing}},
      %{key: "minimal", label: "Minimal", options: %{theme: Minimal}},
      %{
        key: "app",
        label: "Application-defined",
        options: %{
          classes: %{root: "app-reader", heading: "feature-title"},
          renderers: %{"image" => DemoWeb.Blocks.PublicationFigure}
        }
      },
      %{key: "headless", label: "Headless", options: %{headless: true}}
    ]
  end
end
