defmodule BlockView.Storage do
  @moduledoc """
  Validated persistence and JSON interchange. The host's schema version is
  independent of the document format and of the row's optimistic lock.

  Options are trusted host configuration. `:schema_version` defaults to 1.
  `:migrations` maps each source version to a map with an optional
  `:document` function and/or `:blocks` map of type to attributes function.
  Each function must return `{:ok, map}` or `{:error, reason}`.
  """

  alias BlockView.{Codec, Storage.Migrations}

  @max_bytes 1_048_576

  @doc "Wrap a current, decoded document for storage."
  def dump(document, registry, opts \\ []) do
    with {:ok, valid} <- Codec.load(document, registry) do
      {:ok, %{"schema_version" => version(opts), "document" => valid}}
    end
  end

  @doc "Upgrade an envelope or a bare document (host schema 1), then validate."
  def load(data, registry, opts \\ [])

  def load(%{"schema_version" => from, "document" => doc} = data, registry, opts)
      when map_size(data) == 2 and is_integer(from) and from > 0 and is_map(doc) do
    with {:ok, upgraded} <-
           Migrations.run(doc, from, version(opts), Keyword.get(opts, :migrations, %{})) do
      Codec.load(upgraded, registry)
    end
  end

  def load(%{"schema_version" => _}, _, _), do: {:error, :invalid_envelope}

  def load(%{"version" => _, "blocks" => _} = doc, registry, opts),
    do: load(%{"schema_version" => 1, "document" => doc}, registry, opts)

  def load(_, _, _), do: {:error, :invalid_document}

  @doc "Encode a validated envelope. Both JSON operations default to a 1 MiB limit."
  def export_json(document, registry, opts \\ []) do
    with {:ok, data} <- dump(document, registry, opts),
         bytes = JSON.encode!(data),
         :ok <- check_size(bytes, opts) do
      {:ok, bytes}
    end
  end

  @doc "Decode a single JSON value, rejecting duplicate keys and excessive nesting."
  def import_json(bytes, registry, opts \\ []) do
    with :ok <- check_size(bytes, opts),
         {:ok, data} <- decode_json(bytes) do
      load(data, registry, opts)
    end
  end

  defp version(opts), do: Keyword.get(opts, :schema_version, 1)

  defp check_size(bytes, opts) when is_binary(bytes) do
    if byte_size(bytes) <= Keyword.get(opts, :max_bytes, @max_bytes),
      do: :ok,
      else: {:error, :too_large}
  end

  defp check_size(_, _), do: {:error, :invalid_json}

  @doc false
  def decode_json(bytes) do
    case JSON.decode(bytes, {0, nil},
           object_start: &start(&1, %{}),
           object_push: &put_key/3,
           object_finish: fn {_, map}, parent -> {map, parent} end,
           array_start: &start(&1, []),
           array_push: fn item, {depth, list} -> {depth, [item | list]} end,
           array_finish: fn {_, list}, parent -> {:lists.reverse(list), parent} end
         ) do
      {value, _, ""} -> {:ok, value}
      _ -> {:error, :invalid_json}
    end
  rescue
    ArgumentError -> {:error, :invalid_json}
  catch
    :invalid_json -> {:error, :invalid_json}
  end

  defp start({64, _}, _), do: throw(:invalid_json)
  defp start({depth, _}, empty), do: {depth + 1, empty}

  defp put_key(key, value, {depth, map}) do
    if Map.has_key?(map, key), do: throw(:invalid_json)
    {depth, Map.put(map, key, value)}
  end
end
