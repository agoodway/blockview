defmodule BlockView.OperationsTest do
  use ExUnit.Case, async: true
  alias BlockView.{Operations, Registry}
  alias BlockView.Test.SampleBlock

  defmodule Styled do
    defdelegate metadata(), to: SampleBlock
    defdelegate render(assigns), to: SampleBlock
    def defaults, do: %{"content" => " default ", "style" => "plain"}

    def validate(%{"content" => text, "style" => style} = attrs)
        when is_binary(text) and style in ["plain", "bold"] do
      {:ok, %{attrs | "content" => String.trim(text)}}
    end

    def validate(_), do: {:error, %{"style" => "Invalid style"}}
  end

  @a %{"id" => "a", "type" => "styled", "attrs" => %{"content" => "A", "style" => "bold"}}
  @b %{"id" => "b", "type" => "text", "attrs" => %{"content" => "B"}}
  @doc_v1 %{"version" => 1, "blocks" => [@a, @b]}

  defp run(command) do
    {:ok, registry} = Registry.new(%{"text" => SampleBlock, "styled" => Styled})
    Operations.apply(@doc_v1, command, registry)
  end

  test "inserts normalized defaults after the anchor, or appends without one" do
    assert {:ok, %{"blocks" => [@a, new, @b]}} = run({:insert, "styled", "a"})
    assert new["type"] == "styled"
    assert new["attrs"] == %{"content" => "default", "style" => "plain"}
    assert new["id"] =~ ~r/\A[A-Za-z0-9_-]+\z/
    refute new["id"] in ["a", "b"]
    assert {:ok, %{"blocks" => [@a, @b, last]}} = run({:insert, "text", nil})
    assert last["attrs"] == %{"content" => ""}
    refute last["id"] == new["id"]
  end

  test "duplicate copies every field except id directly after its source" do
    assert {:ok, %{"blocks" => [@a, copy, @b]}} = run({:duplicate, "a"})
    refute copy["id"] in ["a", "b"]
    assert Map.put(copy, "id", "a") == @a
  end

  test "validates merged attrs, normalizes edits and preserves settings" do
    assert {:ok, %{"blocks" => [updated, @b]}} = run({:update, "a", %{"content" => " hello "}})
    assert updated == put_in(@a, ["attrs", "content"], "hello")
    assert {:error, %{"style" => "Invalid style"}} = run({:update, "a", %{"style" => "bad"}})
  end

  test "deletes only the target" do
    assert {:ok, %{"version" => 1, "blocks" => [@a]}} = run({:delete, "b"})
  end

  test "moves one position or leaves boundary blocks in place" do
    assert {:ok, %{"blocks" => [@b, @a]}} = run({:move, "a", :down})
    assert {:ok, %{"blocks" => [@b, @a]}} = run({:move, "b", :up})
    assert {:ok, @doc_v1} = run({:move, "a", :up})
    assert {:ok, @doc_v1} = run({:move, "b", :down})
  end

  test "reorder accepts only a permutation and preserves exact blocks" do
    assert {:ok, %{"blocks" => [@b, @a]}} = run({:reorder, ["b", "a"]})
    assert {:ok, @doc_v1} = run({:reorder, ["a", "b"]})

    for ids <- [[], ["a"], ["a", "a"], ["a", "c"], ["a", "b", "a"], [1, 2], "ab", %{}, nil] do
      assert {:error, _} = run({:reorder, ids})
    end
  end

  test "rejects stale targets, unknown types, invalid patches and malformed commands" do
    for command <- [
          {:insert, "System", nil},
          {:insert, "text", "gone"},
          {:duplicate, "gone"},
          {:delete, "gone"},
          {:move, "gone", :up},
          {:update, "gone", %{}},
          {:move, "a", "up"},
          {:update, "b", %{"other" => "x"}},
          {:update, "b", %{content: "x"}},
          {:update, "b", nil},
          {:update, "b", %{"content" => 1}},
          :bogus
        ] do
      assert {:error, _} = run(command)
    end
  end
end
