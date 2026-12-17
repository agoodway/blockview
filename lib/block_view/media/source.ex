defmodule BlockView.Media.Source do
  @moduledoc "Conversion between adapter sources, document references and authorized display URLs."
  alias BlockView.{Document, Media}

  @kinds %{"image" => :image, "audio" => :audio, "video" => :video, "file" => :file}
  def kind(type), do: @kinds[type]

  @spec attrs(Media.source()) :: {:ok, map()} | {:error, :invalid}
  def attrs({:asset, id}) do
    if valid_id?(id), do: {:ok, %{"url" => "", "asset_id" => id}}, else: {:error, :invalid}
  end

  def attrs({:url, url}) do
    if https?(url), do: {:ok, %{"url" => url}}, else: {:error, :invalid}
  end

  def attrs(_), do: {:error, :invalid}

  defp valid_id?(id), do: is_binary(id) and Regex.match?(~r/\A[A-Za-z0-9_-]{1,128}\z/, id)

  def valid_reference?(%{"asset_id" => id} = attrs), do: attrs["url"] == "" and valid_id?(id)
  def valid_reference?(_), do: true

  def display_url(%{"asset_id" => id}, urls) do
    url = urls[id]
    if valid_display_url?(url), do: url, else: ""
  end

  def display_url(%{"url" => url}, _), do: url
  def display_url(_, _), do: ""

  def valid_display_url?("/" <> path) do
    path
    |> String.split("/")
    |> Enum.all?(&Regex.match?(~r/\A[A-Za-z0-9_-][A-Za-z0-9_.-]*\z/, &1))
  end

  def valid_display_url?(url), do: https?(url)

  defp https?(value) when is_binary(value) do
    case URI.new(value) do
      {:ok, %URI{scheme: "https", host: host, userinfo: nil, port: port}}
      when is_binary(host) and port in 1..65535 ->
        Regex.match?(~r/\A[a-zA-Z0-9][a-zA-Z0-9.-]*\z/, host)

      _ ->
        false
    end
  end

  defp https?(_), do: false

  @doc "Distinct references from a validated document in document order."
  @spec references(Document.t()) :: [{String.t(), Media.kind()}]
  def references(document) do
    for %{block: %{"type" => type, "attrs" => attrs}} <- Document.entries(document),
        {row, kind} <- sources(type, attrs),
        %{"asset_id" => id} <- [row],
        uniq: true,
        do: {id, kind}
  end

  defp sources("gallery", %{"items" => items}), do: Enum.map(items, &{&1, :image})
  defp sources(type, attrs) when is_map_key(@kinds, type), do: [{attrs, kind(type)}]
  defp sources(_, _), do: []
end
