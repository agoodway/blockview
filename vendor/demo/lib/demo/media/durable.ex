defmodule Demo.Media.Durable do
  @moduledoc "Immutable SQLite media scoped to a demo document."
  @behaviour BlockView.Media
  import Ecto.Query
  alias BlockView.{Document, Media.Source}
  alias Demo.Media.Asset
  alias Demo.Persistence.{History, Repo}

  @impl true
  def options(_), do: Demo.Media.options()

  @impl true
  def authorize(%{actor: {:author, nonce}, document_id: slug}, action, id)
      when is_binary(nonce) and is_binary(slug) do
    case action do
      action when action in [:upload, :list] ->
        :ok

      action when action in [:attach, :read] and is_binary(id) ->
        database(fn ->
          if Repo.exists?(where(scoped(slug), [a], a.token == ^id)),
            do: :ok,
            else: {:error, :forbidden}
        end)

      _ ->
        {:error, :forbidden}
    end
  end

  def authorize(_, _, _), do: {:error, :forbidden}

  @impl true
  def upload(file, context) do
    with :ok <- authorize(context, :upload, nil),
         true <- file.size <= options(context)[:max_file_size],
         {:ok, media} <-
           Demo.Media.read_asset(file.path, %{
             client_name: file.name,
             client_size: file.size,
             client_type: file.mime
           }) do
      asset = %Asset{
        token: Document.new_id(),
        owner: context.document_id,
        request_id: file.request_id,
        kind: Source.kind(media.type),
        mime: media.mime,
        bytes: media.bytes,
        size: byte_size(media.bytes),
        name:
          file.name
          |> Path.basename()
          |> String.replace(~r/[^\p{L}\p{N} ._-]/u, "_")
          |> String.slice(0, 160)
      }

      database(fn -> Repo.transact(fn -> store(asset) end, mode: :immediate) end)
    else
      false -> {:error, :too_large}
      {:error, :forbidden} = error -> error
      _ -> {:error, :invalid}
    end
  end

  defp store(asset) do
    case Repo.one(
           from(a in Asset,
             where: a.owner == ^asset.owner and a.request_id == ^asset.request_id,
             select: map(a, [:token, :kind])
           )
         ) do
      nil ->
        Repo.insert!(%{asset | search_name: String.downcase(asset.name)})
        Repo.insert_all("media_grants", [%{slug: asset.owner, token: asset.token}])
        {:ok, reference(asset)}

      existing ->
        {:ok, reference(existing)}
    end
  end

  defp reference(asset), do: %{kind: asset.kind, source: {:asset, asset.token}}

  defp scoped(slug) do
    from(a in Asset, join: g in "media_grants", on: g.token == a.token, where: g.slug == ^slug)
  end

  @impl true
  def list(query, cursor, context) when is_nil(cursor) or is_integer(cursor) do
    with :ok <- authorize(context, :list, nil) do
      database(fn ->
        rows =
          from(a in scoped(context.document_id),
            where: fragment("instr(?, ?)", a.search_name, ^String.downcase(query)) > 0,
            order_by: [desc: a.id],
            limit: 21,
            select: map(a, [:token, :name, :kind, :id])
          )

        rows = if cursor, do: where(rows, [a], a.id < ^cursor), else: rows
        {items, extra} = Enum.split(Repo.all(rows), 20)
        {:ok, Enum.map(items, &item(&1, context)), if(extra != [], do: List.last(items).id)}
      end)
    end
  end

  def list(_, _, _), do: {:error, :invalid}

  defp item(asset, context) do
    item = Map.put(reference(asset), :label, asset.name)

    if asset.kind == :image,
      do: Map.put(item, :thumbnail_url, url(context, asset.token)),
      else: item
  end

  def validate_refs(document, context), do: validate_pairs(Source.references(document), context)

  def validate_pairs(pairs, context) do
    with :ok <- authorize(context, :list, nil), do: validate_scope(pairs, context.document_id)
  end

  defp validate_scope(pairs, slug) do
    with rows when is_list(rows) <- lookup(slug, Enum.map(pairs, &elem(&1, 0))) do
      if MapSet.subset?(MapSet.new(pairs), MapSet.new(rows)), do: :ok, else: {:error, :forbidden}
    end
  end

  def check_scope(slug, document), do: validate_scope(Source.references(document), slug)

  def document_urls(document, context) do
    document |> Source.references() |> Enum.map(&elem(&1, 0)) |> resolve(context)
  end

  def grant_copy(source, target, document) do
    pairs = Source.references(document)

    with :ok <- validate_scope(pairs, source) do
      rows = for {token, _} <- pairs, do: %{token: token, slug: target}
      Repo.insert_all("media_grants", rows)
      :ok
    end
  end

  defp lookup(_, []), do: []

  defp lookup(slug, ids) do
    database(fn ->
      Repo.all(from(a in scoped(slug), where: a.token in ^ids, select: {a.token, a.kind}))
    end)
  end

  @impl true
  def resolve(ids, %{actor: {:author, nonce}, document_id: slug} = context)
      when is_binary(nonce) do
    urls(lookup(slug, ids), context)
  end

  def resolve(ids, %{actor: :reader, document_id: slug} = context) do
    with {:ok, doc, _} <- History.published(slug),
         pairs when is_list(pairs) <- lookup(slug, ids) do
      visible = MapSet.new(Source.references(doc))
      urls(Enum.filter(pairs, &MapSet.member?(visible, &1)), context)
    else
      _ -> %{}
    end
  end

  def resolve(_, _), do: %{}

  defp urls(rows, context) when is_list(rows),
    do: Map.new(rows, fn {id, _} -> {id, url(context, id)} end)

  defp urls(_, _), do: %{}

  defp url(%{actor: :reader, document_id: slug}, id), do: "/media/public/#{slug}/#{id}"

  defp url(%{actor: {:author, nonce}, document_id: slug}, id) do
    signature = signature(nonce, slug, id)
    "/media/author/#{slug}/#{id}/#{signature}"
  end

  def signature(nonce, slug, id),
    do: :crypto.mac(:hmac, :sha256, nonce, slug <> "/" <> id) |> Base.url_encode64(padding: false)

  def fetch(slug, id, actor) do
    database(fn ->
      with %Asset{} = asset <- Repo.one(where(scoped(slug), [a], a.token == ^id)),
           true <- visible?(asset, slug, actor) do
        {:ok, asset}
      else
        _ -> {:error, :forbidden}
      end
    end)
  end

  defp visible?(asset, slug, :reader) do
    case History.published(slug) do
      {:ok, doc, _} -> {asset.token, asset.kind} in Source.references(doc)
      _ -> false
    end
  end

  defp visible?(_, _, {:author, nonce}) when is_binary(nonce), do: true
  defp visible?(_, _, _), do: false

  defp database(fun) do
    if Process.whereis(Repo), do: fun.(), else: {:error, :unavailable}
  rescue
    _ in [Exqlite.Error, DBConnection.ConnectionError, Ecto.ConstraintError] ->
      {:error, :unavailable}
  end
end
