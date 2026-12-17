defmodule BlockView.RegistryTest do
  use ExUnit.Case, async: true
  alias BlockView.Registry
  alias BlockView.Test.SampleBlock

  defmodule MissingRender do
    defdelegate metadata(), to: SampleBlock
    defdelegate defaults(), to: SampleBlock
    defdelegate validate(attrs), to: SampleBlock
  end

  defmodule InvalidDefaults do
    defdelegate metadata(), to: SampleBlock
    def defaults, do: %{"content" => 42}
    defdelegate validate(attrs), to: SampleBlock
    defdelegate render(assigns), to: SampleBlock
  end

  defmodule AtomDefaults do
    defdelegate metadata(), to: SampleBlock
    def defaults, do: %{content: ""}
    def validate(attrs), do: {:ok, attrs}
    defdelegate render(assigns), to: SampleBlock
  end

  defmodule WithAlignment do
    defdelegate metadata(), to: SampleBlock
    def defaults, do: %{"content" => ""}
    def optional_attributes, do: ["alignment"]
    def validate(attrs), do: {:ok, attrs}
    defdelegate render(assigns), to: SampleBlock
  end

  test "optional attributes preserve required keys and reject undeclared attributes" do
    assert {:ok, _} = Registry.new(%{"text" => WithAlignment})
    assert {:ok, _} = Registry.validate(WithAlignment, %{"content" => ""})
    assert {:ok, _} = Registry.validate(WithAlignment, %{"content" => "", "alignment" => "left"})
    assert {:error, _} = Registry.validate(WithAlignment, %{"alignment" => "left"})
    assert {:error, _} = Registry.validate(WithAlignment, %{"content" => "", "extra" => "left"})
  end

  defmodule InvalidSettings do
    defdelegate metadata(), to: SampleBlock
    defdelegate defaults(), to: SampleBlock
    defdelegate validate(attrs), to: SampleBlock
    defdelegate render(assigns), to: SampleBlock
    def settings, do: [%{key: "unknown", label: "Unknown", options: [{"A", "a"}]}]
  end

  test "plain map allows blocks without settings and resolves only configured string keys" do
    entries = %{"text" => SampleBlock}
    assert {:ok, ^entries} = Registry.new(entries)
    assert Registry.fetch(entries, "text") == {:ok, SampleBlock}

    for key <- ["System", "Elixir.BlockView.Test.SampleBlock", :text, nil] do
      assert Registry.fetch(entries, key) == :error
    end
  end

  test "rejects malformed registrations without returning a partial registry" do
    for entries <- [nil, [], %{text: SampleBlock}, %{"" => SampleBlock}, %{"text" => "System"}] do
      assert {:error, _} = Registry.new(entries)
    end

    for module <- [NotAvailable, MissingRender, InvalidDefaults, AtomDefaults, InvalidSettings] do
      assert {:error, _} = Registry.new(%{"text" => SampleBlock, "other" => module})
    end
  end
end
