defmodule BlockView.MetadataTest do
  use ExUnit.Case, async: true
  alias BlockView.{Editor, Metadata, Registry, Writing}

  defmodule Card do
    use BlockView.Block

    block "Pricing card" do
      field(:title, :string)
    end

    @impl true
    def metadata do
      Map.merge(super(), %{
        category: "Commerce",
        description: "Show a plan",
        keywords: ["subscription"],
        icon: "pricing",
        thumbnail: "/images/card.svg",
        private: self()
      })
    end
  end

  defmodule Manual do
    def metadata, do: Process.get(__MODULE__, %{label: "Manual"})
    def defaults, do: %{}
    def validate(attrs), do: {:ok, attrs}
    def render(_), do: ""
  end

  test "projects only public keys, with built-in and custom defaults" do
    assert Metadata.entry("manual", Manual) == %{
             type: "manual",
             label: "Manual",
             category: "Custom",
             description: "Custom block",
             icon: "manual",
             thumbnail: nil,
             keywords: []
           }

    assert Metadata.category("heading") == "Core"
    assert Metadata.description("heading") == "Section title"
    entry = Metadata.entry("pricing_card", Card)

    assert entry == %{
             type: "pricing_card",
             label: "Pricing card",
             category: "Commerce",
             description: "Show a plan",
             keywords: ["subscription"],
             icon: "pricing",
             thumbnail: "/images/card.svg"
           }

    assert JSON.encode!(entry)

    for q <- ["", "  ", "  SUBSCRIPTION   commerce ", "pricing_ PLAN", "card"] do
      assert Metadata.matches?(entry, q)
    end

    refute Metadata.matches?(entry, "card custom")
  end

  test "registry rejects malformed fields" do
    for {key, value} <- [
          label: " ",
          category: "",
          description: nil,
          icon: 3,
          keywords: "word",
          keywords: [" "],
          keywords: ["a" | 1],
          thumbnail: "https://host/icon",
          thumbnail: "//host",
          thumbnail: "/\\host",
          thumbnail: "/\n/host",
          thumbnail: "image.jpg"
        ] do
      Process.put(Manual, Map.put(%{label: "Manual"}, key, value))
      assert Registry.new(%{"manual" => Manual}) == {:error, {:invalid_block, "manual"}}
    end
  end

  test "catalog sorts equal labels by type" do
    types = Enum.map(1..40, &to_string/1)
    registry = Map.new(types, &{&1, Card}) |> Map.put("manual", Manual)
    editor = Editor.new("demo", %{"version" => 1, "blocks" => []}, registry)
    assert Enum.map(Writing.catalog(editor), & &1.type) == ["manual" | Enum.sort(types)]
  end
end
