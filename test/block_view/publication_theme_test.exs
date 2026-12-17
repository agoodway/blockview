defmodule BlockView.PublicationThemeTest do
  use ExUnit.Case, async: true
  alias BlockView.PublicationTheme

  defmodule Figure do
    def render(_assigns), do: ""
  end

  defmodule Book do
    def theme do
      send(self(), :resolved)

      %{
        base: "dark",
        classes: %{root: "book", heading: "title"},
        renderers: %{"image" => Figure}
      }
    end
  end

  defmodule Custom do
    def theme, do: Process.get(__MODULE__, %{})
  end

  test "defaults to light Open Margin, allowing classic and headless overrides" do
    expected = %{mode: :margin, base: "light", root_class: nil, classes: %{}, renderers: %{}}
    assert PublicationTheme.resolve!(%{}, %{}) == expected
    assert PublicationTheme.resolve!(%{theme: Custom}, %{}) == expected

    assert PublicationTheme.resolve!(%{margin: false, theme: "dark"}, %{}) ==
             %{expected | mode: :classic, base: "dark"}

    for margin <- [true, false] do
      assert PublicationTheme.resolve!(%{margin: margin, headless: true}, %{}).mode == :headless
    end
  end

  test "a single theme call supplies defaults for the reader" do
    options = %{theme: Book, classes: %{"heading" => "leading-tight"}, headless: true}
    result = PublicationTheme.resolve!(options, BlockView.builtins())
    assert_received :resolved
    refute_received :resolved
    assert result.mode == :headless
    assert result.base == "dark"
    assert result.root_class == "book"
    assert result.classes == %{"heading" => "leading-tight"}
    assert result.renderers == %{"image" => Figure}
  end

  test "root class and renderer overrides preserve unrelated classes and the literal root block" do
    registry = Map.put(BlockView.builtins(), "root", BlockView.Blocks.Text)

    options = %{
      theme: Book,
      classes: %{"root" => "tree", root: "page"},
      renderers: %{"image" => BlockView.Blocks.Image}
    }

    result = PublicationTheme.resolve!(options, registry)
    assert result.root_class == "page"
    assert result.classes == %{"heading" => "title", "root" => "tree"}
    assert result.renderers == %{"image" => BlockView.Blocks.Image}
  end

  test "rejects invalid configuration even on an empty registry" do
    for {key, value} <- [
          theme: "Elixir.Book",
          theme: Figure,
          theme: NotLoaded,
          margin: :yes,
          headless: nil,
          classes: [],
          classes: %{root: false},
          classes: %{"heading" => "title"},
          renderers: [],
          renderers: %{"image" => Figure}
        ] do
      assert_raise ArgumentError, ~r/#{key}/, fn ->
        PublicationTheme.resolve!(%{key => value}, %{})
      end
    end
  end

  test "validates both sources before merging aliases" do
    for {key, value} <- [
          classes: %{"heading" => "title", heading: "chapter"},
          classes: %{123 => "title"},
          classes: %{heading: nil},
          classes: %{heading: <<255>>},
          renderers: %{image: Figure},
          renderers: %{"image" => Book},
          renderers: %{"image" => "Elixir.Figure"}
        ] do
      Process.put(Custom, %{key => value})

      for options <- [
            %{key => value},
            %{theme: Custom, classes: %{heading: "ok"}, renderers: %{"image" => Figure}}
          ] do
        assert_raise ArgumentError, ~r/#{key}/, fn ->
          PublicationTheme.resolve!(options, BlockView.builtins())
        end
      end
    end
  end

  test "rejects malformed callback results and unknown theme options" do
    for {config, error} <- [
          {[], ~r/theme/},
          {%{base: :dark}, ~r/base/},
          {%{margin: false}, ~r/margin/}
        ] do
      Process.put(Custom, config)

      assert_raise ArgumentError, error, fn ->
        PublicationTheme.resolve!(%{theme: Custom}, %{})
      end
    end
  end
end
