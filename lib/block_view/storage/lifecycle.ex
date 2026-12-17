defmodule BlockView.Storage.Lifecycle do
  @moduledoc """
  Pure transitions for a saved draft and its optional publication.

  The host checks permissions, detects changed documents and verifies snapshots.
  It applies each transition atomically against the expected head. The revision
  is a storage lock, independent of the editor's local revision.
  """

  @type head :: %{
          revision: non_neg_integer(),
          draft_number: non_neg_integer(),
          published_number: pos_integer() | nil
        }

  @type action :: :save | :publish | :unpublish | {:restore, pos_integer()}

  @doc "Describes the publication of a valid saved head, ignoring unsaved edits."
  @spec status(head()) :: :draft_only | :published | :unpublished_changes
  def status(%{published_number: nil}), do: :draft_only
  def status(%{draft_number: number, published_number: number}), do: :published
  def status(%{published_number: _}), do: :unpublished_changes

  @doc """
  Computes the head after a change. Start with both counters at zero and
  no publication. Call with `:save` only for a first or changed draft.
  """
  @spec next(head(), action()) ::
          {:ok, head()} | {:error, :invalid_head | :no_draft | :invalid_target}
  def next(head, action) do
    if valid?(head), do: advance(head, action), else: {:error, :invalid_head}
  end

  defp valid?(%{revision: 0, draft_number: 0, published_number: nil}), do: true

  defp valid?(%{revision: revision, draft_number: draft, published_number: published}) do
    is_integer(revision) and is_integer(draft) and draft >= 1 and draft <= revision and
      (is_nil(published) or (is_integer(published) and published >= 1 and published <= draft))
  end

  defp valid?(_), do: false

  defp advance(head, :save) do
    {:ok, %{head | revision: head.revision + 1, draft_number: head.draft_number + 1}}
  end

  defp advance(head, {:restore, number})
       when is_integer(number) and number >= 1 and number < head.draft_number,
       do: advance(head, :save)

  defp advance(%{draft_number: 0}, :publish), do: {:error, :no_draft}
  defp advance(head, :publish), do: publish(head, head.draft_number)
  defp advance(head, :unpublish), do: publish(head, nil)
  defp advance(_head, _action), do: {:error, :invalid_target}

  defp publish(%{published_number: number} = head, number), do: {:ok, head}

  defp publish(head, number),
    do: {:ok, %{head | revision: head.revision + 1, published_number: number}}
end
