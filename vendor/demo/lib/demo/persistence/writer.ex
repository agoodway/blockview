defmodule Demo.Persistence.Writer do
  @moduledoc false

  alias BlockView.{Document, Storage}
  alias BlockView.Storage.Lifecycle
  alias Demo.Catalog
  alias Demo.Media.Durable
  alias Demo.Persistence.{History, Page, PageRevision, Repo}
  alias Ecto.Changeset

  def head(page), do: Map.take(page, [:revision, :draft_number, :published_number])

  def load(slug) do
    if Process.whereis(Repo) do
      page =
        Repo.get(Page, slug) ||
          %Page{slug: slug, document: Document.empty(), revision: 0, draft_number: 0}

      {:ok, page}
    else
      {:error, :unavailable}
    end
  rescue
    _ in [ArgumentError, Jason.DecodeError] -> {:error, :unreadable}
    _ in [Exqlite.Error, DBConnection.ConnectionError] -> {:error, :unavailable}
  end

  def save(slug, document, revision) do
    transact(slug, fn page ->
      with true <- page.revision === revision || {:error, :stale},
           {:ok, next} <- next(page, :save) do
        changeset = Page.changeset(page, document)

        cond do
          not changeset.valid? ->
            {:error, :invalid}

          revision > 0 and not Changeset.changed?(changeset, :document) ->
            with :ok <- Durable.check_scope(slug, page.document), do: {:ok, page}

          true ->
            append(changeset, next, nil)
        end
      end
    end)
  end

  def copy(source, target, document) do
    transact(target, fn page ->
      with true <- page.revision == 0 || {:error, :stale},
           {:ok, next} <- next(page, :save),
           changeset = Page.changeset(page, document),
           true <- changeset.valid? || {:error, :invalid},
           :ok <- Durable.grant_copy(source, target, Changeset.get_field(changeset, :document)) do
        append(changeset, next, nil)
      end
    end)
  end

  def transition(_slug, _expected, :save), do: {:error, :invalid}

  def transition(slug, expected, action) do
    transact(slug, fn page ->
      with true <- head(page) === expected || {:error, :stale},
           {:ok, next} <- next(page, action) do
        apply_action(page, next, action)
      end
    end)
  end

  defp next(page, action) do
    case Lifecycle.next(head(page), action) do
      {:ok, _} = result -> result
      {:error, _} -> {:error, :invalid}
    end
  end

  defp transact(slug, fun) do
    if Process.whereis(Repo) do
      Repo.transact(
        fn ->
          with {:ok, page} <- load(slug), do: fun.(page)
        end,
        mode: :immediate
      )
    else
      {:error, :unavailable}
    end
  rescue
    _ in [Exqlite.Error, DBConnection.ConnectionError, Ecto.ConstraintError] ->
      {:error, :unavailable}
  end

  defp apply_action(page, next, {:restore, source}) do
    with {:ok, document, ^source} <- History.fetch(page.slug, source) do
      append(Page.changeset(page, document), next, source)
    end
  end

  defp apply_action(page, next, :publish) do
    case History.fetch(page.slug, next.draft_number) do
      {:ok, document, _} when document === page.document ->
        with :ok <- Durable.check_scope(page.slug, document), do: point(page, next)

      {:ok, _, _} ->
        {:error, :unreadable}

      {:error, _} = error ->
        error
    end
  end

  defp apply_action(page, next, :unpublish), do: point(page, next)

  defp point(%{revision: revision} = page, %{revision: revision}), do: {:ok, page}

  defp point(page, next), do: write(Changeset.change(page), next)

  defp append(changeset, next, source) do
    document = Changeset.get_field(changeset, :document)
    changeset = Changeset.force_change(changeset, :document, document)

    with :ok <- Durable.check_scope(changeset.data.slug, document),
         {:ok, page} <- write(changeset, next),
         {:ok, envelope} <- envelope(page.document) do
      Repo.insert!(%PageRevision{
        slug: page.slug,
        number: next.draft_number,
        document: envelope,
        kind: if(source, do: "restore", else: "save"),
        restored_from: source
      })

      {:ok, page}
    end
  end

  defp envelope(document) do
    case Storage.dump(document, Catalog.writing_registry(), Page.storage()) do
      {:ok, _} = result -> result
      {:error, _} -> {:error, :invalid}
    end
  end

  defp write(changeset, next) do
    changeset =
      if changeset.data.revision == 0 do
        Changeset.change(changeset, next)
      else
        changeset
        |> Changeset.change(Map.delete(next, :revision))
        |> Changeset.optimistic_lock(:revision, fn _ -> next.revision end)
      end

    case Repo.insert_or_update(changeset, stale_error_field: :revision) do
      {:ok, page} ->
        {:ok, page}

      {:error, changeset} ->
        if changeset.errors[:slug] || changeset.errors[:revision],
          do: {:error, :stale},
          else: {:error, :invalid}
    end
  end
end
