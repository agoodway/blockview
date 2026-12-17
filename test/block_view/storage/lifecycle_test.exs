defmodule BlockView.Storage.LifecycleTest do
  use ExUnit.Case, async: true

  alias BlockView.Storage.Lifecycle

  test "restoring an older draft keeps the publication pinned" do
    head = %{revision: 4, draft_number: 2, published_number: 2}
    assert {:ok, restored} = Lifecycle.next(head, {:restore, 1})
    assert restored == %{revision: 5, draft_number: 3, published_number: 2}
    assert Lifecycle.status(restored) == :unpublished_changes
    assert {:ok, ^head} = Lifecycle.next(head, :publish)
    assert {:error, :invalid_target} = Lifecycle.next(head, {:restore, 2})
  end

  test "only changed pointers advance the lock, only saves and restores advance the draft" do
    initial = head(0, 0, nil)
    assert Lifecycle.status(initial) == :draft_only
    assert {:error, :no_draft} = Lifecycle.next(initial, :publish)

    steps = [
      {:unpublish, initial, :draft_only},
      {:save, head(1, 1, nil), :draft_only},
      {:publish, head(2, 1, 1), :published},
      {:save, head(3, 2, 1), :unpublished_changes},
      {:publish, head(4, 2, 2), :published},
      {{:restore, 1}, head(5, 3, 2), :unpublished_changes},
      {:publish, head(6, 3, 3), :published},
      {:unpublish, head(7, 3, nil), :draft_only},
      {:unpublish, head(7, 3, nil), :draft_only}
    ]

    Enum.reduce(steps, initial, fn {action, expected, status}, current ->
      assert {:ok, ^expected} = Lifecycle.next(current, action)
      assert Lifecycle.status(expected) == status
      expected
    end)
  end

  test "rejects inconsistent counters and non-integer heads" do
    for invalid <- [
          nil,
          %{},
          head(1, 0, nil),
          head(0, 0, 0),
          head(-1, 1, nil),
          head(1, 2, nil),
          head(2, 1, 0),
          head(2, 1, 2),
          head(1.0, 1, nil),
          head(2, 1.0, nil),
          head(2, 1, 1.0)
        ] do
      assert {:error, :invalid_head} = Lifecycle.next(invalid, :save)
    end
  end

  test "only earlier positive integers can be restored" do
    for action <- [:other, {:restore, 0}, {:restore, 3}, {:restore, "1"}, {:restore, 1.0}] do
      assert {:error, :invalid_target} = Lifecycle.next(head(42, 2, nil), action)
    end
  end

  defp head(revision, draft, published) do
    %{revision: revision, draft_number: draft, published_number: published}
  end
end
