defmodule Demo.Persistence.History do
  import Ecto.Query
  alias Demo.Catalog
  alias Demo.Persistence.{Page, PageRevision, Repo}

  def fetch(slug, number) when is_integer(number) and number in 1..9_223_372_036_854_775_807 do
    query =
      from(r in PageRevision,
        where: r.slug == ^slug and r.number == ^number,
        select: {r.number, r.document}
      )

    read(fn -> load(Repo.one(query)) end)
  end

  def fetch(_, _), do: {:error, :not_found}

  def published(slug) do
    query =
      from(p in Page,
        left_join: r in PageRevision,
        on: r.slug == p.slug and r.number == p.published_number,
        where: p.slug == ^slug,
        select: {p.published_number, r.document}
      )

    read(fn -> load(Repo.one(query)) end)
  end

  @page_size 20

  def list(slug, before_number \\ nil) do
    query =
      from(r in PageRevision,
        where: r.slug == ^slug,
        order_by: [desc: r.number],
        select: map(r, [:number, :kind, :restored_from, :inserted_at]),
        limit: @page_size + 1
      )

    query = if before_number, do: where(query, [r], r.number < ^before_number), else: query

    read(fn ->
      {entries, extra} = Enum.split(Repo.all(query), @page_size)
      cursor = if extra != [], do: List.last(entries).number
      {:ok, entries, cursor}
    end)
  end

  defp load(nil), do: {:error, :not_found}
  defp load({nil, _}), do: {:error, :not_found}
  defp load({_, nil}), do: {:error, :unreadable}

  defp load({number, data}) do
    case BlockView.Storage.load(data, Catalog.writing_registry(), Page.storage()) do
      {:ok, document} -> {:ok, document, number}
      {:error, _} -> {:error, :unreadable}
    end
  end

  defp read(fun) do
    if Process.whereis(Repo), do: fun.(), else: {:error, :unavailable}
  rescue
    _ in [ArgumentError, Jason.DecodeError] -> {:error, :unreadable}
    _ in [Exqlite.Error, DBConnection.ConnectionError] -> {:error, :unavailable}
  end
end
