defmodule Demo.Media.Disk do
  @moduledoc "Local editor uploads. Anyone with the generated file link can read it."
  @behaviour BlockView.Media
  alias BlockView.Media.Source

  @extensions %{
    "image/png" => "png",
    "image/jpeg" => "jpg",
    "audio/wav" => "wav",
    "video/mp4" => "mp4",
    "application/pdf" => "pdf"
  }

  def options(_), do: Demo.Media.options()

  def authorize(%{actor: :editor}, :upload, nil), do: :ok

  def authorize(%{actor: :editor, document_id: doc}, action, id)
      when action in [:attach, :read] do
    if available?(scope(doc), id), do: :ok, else: {:error, :invalid}
  end

  def authorize(_, _, _), do: {:error, :forbidden}

  def upload(file, context) do
    entry = %{client_name: file.name, client_type: file.mime, client_size: file.size}

    with :ok <- authorize(context, :upload, nil),
         {:ok, asset} <- Demo.Media.read_asset(file.path, entry),
         ext = Map.fetch!(@extensions, asset.mime),
         id = file.request_id <> "_" <> ext,
         {:ok, path, _} <- location(scope(context.document_id), id),
         :ok <- File.mkdir_p(Path.dirname(path)),
         :ok <- write(path, asset.bytes) do
      {:ok, %{kind: Source.kind(asset.type), source: {:asset, id}}}
    else
      {:error, :forbidden} = error -> error
      {:error, reason} when is_binary(reason) -> {:error, :invalid}
      _ -> {:error, :unavailable}
    end
  end

  defp write(path, bytes) do
    case File.write(path, bytes, [:exclusive]) do
      {:error, :eexist} -> if File.read(path) == {:ok, bytes}, do: :ok, else: {:error, :conflict}
      result -> result
    end
  end

  def urls(document, doc) do
    ids = for {id, _} <- Source.references(document), do: id
    resolve(ids, %{document_id: doc})
  end

  def resolve(ids, %{document_id: doc}) do
    key = scope(doc)
    for id <- ids, available?(key, id), into: %{}, do: {id, "/media/disk/#{key}/#{id}"}
  end

  def fetch(key, id) do
    with {:ok, path, mime} <- location(key, id),
         {:ok, bytes} <- File.read(path) do
      {:ok, %{mime: mime, bytes: bytes}}
    end
  end

  defp available?(key, id) do
    case location(key, id) do
      {:ok, path, _} -> File.regular?(path)
      _ -> false
    end
  end

  defp scope(doc), do: :crypto.hash(:sha256, doc) |> Base.url_encode64(padding: false)

  defp location(key, id) do
    with true <- Regex.match?(~r/\A[A-Za-z0-9_-]{43}\z/, key),
         [_, token, ext] <- Regex.run(~r/\A([A-Za-z0-9_-]{22})_([a-z0-9]+)\z/, id),
         {mime, _} <- Enum.find(@extensions, fn {_, v} -> v == ext end) do
      root = System.get_env("BLOCK_VIEW_UPLOAD_DIR", "tmp/editor-uploads")
      {:ok, Path.join([root, key, token <> "." <> ext]), mime}
    else
      _ -> {:error, :invalid}
    end
  end
end
