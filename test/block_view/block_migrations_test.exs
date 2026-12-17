defmodule BlockView.Block.MigrationsTest do
  use ExUnit.Case, async: true
  alias BlockView.Block.Migrations
  alias BlockView.{Codec, Layouts, Storage}

  defmodule Card do
    use BlockView.Block
    @behaviour BlockView.Block.Migrations

    block "Card" do
      field(:title, :string)
      field(:cents, :number)
      field(:accent, :string)
      setting(:alignment, options: ~w(left center right))
    end

    @impl true
    def schema_version, do: 3
    @impl true
    def migrations, do: %{1 => &rename/1, 2 => &convert/1}
    defp rename(%{"price" => _}), do: {:error, :ambiguous}

    defp rename(%{"amount" => n} = attrs),
      do: {:ok, Map.put(Map.delete(attrs, "amount"), "price", n)}

    defp rename(_), do: {:ok, nil}

    defp convert(%{"price" => n} = attrs),
      do: {:ok, Map.put(Map.delete(attrs, "price"), "cents", n * 100)}
  end

  defmodule Gap do
    def schema_version, do: 3
    def migrations, do: %{1 => &Function.identity/1}
  end

  @legacy %{
    "title" => "Professional",
    "amount" => 29,
    "accent" => "#225588",
    "alignment" => "left"
  }
  @current Map.put(Map.delete(@legacy, "amount"), "cents", 2900)
  @registry Map.put(Layouts.blocks(), "pricing_card", Card)

  defp handlers(range) do
    assert {:ok, handlers} = Migrations.handlers(@registry, %{"pricing_card" => range})
    handlers
  end

  test "pinned transitions apply only the selected steps in order" do
    assert {:ok, updated} = handlers({1, 2})["pricing_card"].(@legacy)
    assert updated == Map.put(Map.delete(@legacy, "amount"), "price", 29)
    assert {:ok, @current} = handlers({1, 3})["pricing_card"].(@legacy)
  end

  test "the first error or malformed result stops the chain" do
    step = handlers({1, 3})["pricing_card"]
    assert {:error, :ambiguous} = step.(Map.put(@legacy, "price", 99))
    assert {:error, :invalid_result} = step.(%{})
    assert {:error, :callback_failed} = step.(%{"amount" => nil})
  end

  test "rejects invalid configuration before loading" do
    for range <- [{1, 1}, {2, 1}, {1, 4}, {0, 2}, {1.0, 2}, nil] do
      assert {:error, {"pricing_card", _}} =
               Migrations.handlers(@registry, %{"pricing_card" => range})
    end

    for type <- ["unknown", "section"] do
      assert {:error, {^type, _}} = Migrations.handlers(@registry, %{type => {1, 2}})
    end

    assert {:error, {"gap", {:missing_migration, 2}}} =
             Migrations.handlers(%{"gap" => Gap}, %{"gap" => {1, 3}})
  end

  test "host upgrades nested and root cards before validation, preserving siblings and IDs" do
    card = %{"type" => "pricing_card", "id" => "a", "attrs" => @legacy}
    sibling = %{"type" => "spacer", "id" => "b", "attrs" => Layouts.Spacer.defaults()}

    section = %{
      "type" => "section",
      "id" => "c",
      "attrs" => Layouts.Section.defaults(),
      "slots" => %{"content" => [sibling, card]}
    }

    old = %{"version" => 2, "blocks" => [section, %{card | "id" => "d"}]}
    expected = put_in(section, ["slots", "content"], [sibling, %{card | "attrs" => @current}])

    opts = [
      schema_version: 5,
      migrations: %{3 => %{blocks: handlers({1, 2})}, 4 => %{blocks: handlers({2, 3})}}
    ]

    assert {:error, _} = Codec.load(old, @registry)
    assert {:ok, doc} = Storage.load(%{"schema_version" => 3, "document" => old}, @registry, opts)
    assert doc == %{old | "blocks" => [expected, %{card | "attrs" => @current, "id" => "d"}]}
    assert {:ok, envelope} = Storage.dump(doc, @registry, opts)
    assert {:ok, ^doc} = Storage.load(envelope, @registry, opts)
  end
end
