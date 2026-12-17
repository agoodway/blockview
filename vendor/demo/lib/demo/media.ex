defmodule Demo.Media do
  @moduledoc "Example host adapter from a LiveView temp file to a validated editor change."
  alias BlockView.{Document, Editor}
  alias Demo.Media.Store

  @max_size 5 * 1024 * 1024

  def options do
    [accept: ~w(.png .jpg .jpeg .wav .mp4 .pdf), max_entries: 1, max_file_size: @max_size]
  end

  def insert(editor, path, entry, gallery?) do
    token = Document.new_id()
    url = "/uploads/files/" <> token

    with {:ok, asset} <- read_asset(path, entry),
         {:ok, next} <- change(editor, asset, url, gallery?),
         :ok <- Store.put(token, asset) do
      {:ok, next}
    end
  end

  def read_asset(path, entry) do
    with {:ok, %{size: size}} when size in 1..@max_size and size == entry.client_size <-
           File.stat(path),
         {:ok, bytes} when byte_size(bytes) == size <- File.read(path),
         {type, mime, extensions} <- identify(bytes),
         true <-
           is_binary(entry.client_name) and
             String.downcase(Path.extname(entry.client_name)) in extensions,
         true <-
           entry.client_type == mime or (type == "audio" and entry.client_type == "audio/x-wav") do
      {:ok, %{type: type, mime: mime, bytes: bytes}}
    else
      _ -> {:error, "File size, extension, type or contents did not match."}
    end
  end

  defp identify(
         <<137, "PNG\r\n", 26, "\n", 13::32, "IHDR", width::32, height::32, _::binary-size(9),
           rest::binary>>
       )
       when width > 0 and height > 0 and width * height <= 40_000_000 do
    if String.ends_with?(rest, <<"IEND", 174, 66, 96, 130>>), do: {"image", "image/png", [".png"]}
  end

  defp identify(<<255, 216, 255, _::binary-size(8), rest::binary>>) do
    if String.ends_with?(rest, <<255, 217>>), do: {"image", "image/jpeg", [".jpg", ".jpeg"]}
  end

  defp identify(<<"RIFF", size::little-32, "WAVEfmt ", _::binary-size(20), rest::binary>>)
       when size == byte_size(rest) + 28,
       do: {"audio", "audio/wav", [".wav"]}

  defp identify(<<size::32, "ftyp", brand::binary-size(4), _::32, rest::binary>>)
       when size >= 16 and size < byte_size(rest) + 16 and brand in ~w(isom iso2 mp41 mp42 avc1),
       do: {"video", "video/mp4", [".mp4"]}

  defp identify(<<"%PDF-", version, ".", minor, rest::binary>>)
       when version in ?1..?2 and minor in ?0..?9 do
    if Regex.match?(~r/%%EOF[\r\n ]*\z/, rest), do: {"file", "application/pdf", [".pdf"]}
  end

  defp identify(_), do: :unknown

  defp change(%{mode: :edit, errors: errors} = editor, %{type: type}, url, gallery?)
       when map_size(errors) == 0 do
    case {type, gallery?} do
      {"image", true} -> add_image(editor, %{"url" => url, "alt" => ""})
      {_, true} -> {:error, "Only images can go in a gallery."}
      {"file", false} -> append(editor, type, %{"url" => url, "label" => "Download PDF"})
      _ -> append(editor, type, %{"url" => url})
    end
  end

  defp change(_, _, _, _), do: {:error, "Resolve editor errors and switch to edit mode first."}

  defp add_image(editor, image) do
    case Enum.find(editor.document["blocks"], &(&1["id"] == editor.selected_id)) do
      %{"type" => "gallery", "attrs" => %{"items" => items}} ->
        patch(editor, %{"items" => items ++ [image]})

      _ ->
        append(editor, "gallery", %{"items" => [image]})
    end
  end

  defp append(editor, type, attrs) do
    next = Editor.transact(editor, [{:insert, type, nil, attrs}])
    if next.errors == %{}, do: {:ok, next}, else: {:error, "Cannot insert this block."}
  end

  defp patch(editor, attrs) do
    next = Editor.transact(editor, [{:update, editor.selected_id, attrs}])

    if next.errors == %{},
      do: {:ok, next},
      else: {:error, "Cannot update this block. Check the gallery limit."}
  end
end
