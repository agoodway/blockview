defmodule BlockView.Metadata do
  @moduledoc "Public, JSON-compatible metadata for block catalogs."

  @groups [
    {"Core", ~w(text heading image divider)},
    {"Writing", ~w(quote list checklist code callout)},
    {"Media", ~w(video audio gallery file)},
    {"Layout", ~w(section container columns column grid spacer)},
    {"Marketing", ~w(hero button testimonial pricing)},
    {"Interactive", ~w(form accordion tabs live_component)}
  ]
  @descriptions %{
    "text" => "Plain paragraph",
    "heading" => "Section title",
    "image" => "Add a photo",
    "divider" => "Separate sections",
    "quote" => "Pull out a passage",
    "list" => "Ordered or bulleted",
    "checklist" => "Track tasks",
    "code" => "Source snippet",
    "callout" => "Emphasize a note",
    "video" => "Embed a clip",
    "audio" => "Play a recording",
    "gallery" => "Arrange photos",
    "file" => "Attach a download",
    "section" => "Group page content",
    "container" => "Constrain width",
    "columns" => "Split a row",
    "column" => "Nest content",
    "grid" => "Repeat cells",
    "spacer" => "Add space",
    "hero" => "Lead a page",
    "button" => "Link to an action",
    "testimonial" => "Reader feedback",
    "pricing" => "Compare plans",
    "form" => "Collect responses",
    "accordion" => "Reveal details",
    "tabs" => "Switch panels",
    "live_component" => "Embed LiveView"
  }

  def description(type), do: Map.get(@descriptions, type, "Custom block")

  @categories for {category, types} <- @groups, type <- types, into: %{}, do: {type, category}
  def category(type), do: Map.get(@categories, type, "Custom")

  @category_order @groups |> Enum.map(&elem(&1, 0)) |> Enum.with_index() |> Map.new()
  @type_order @groups |> Enum.flat_map(&elem(&1, 1)) |> Enum.with_index() |> Map.new()

  @doc false
  def picker_groups(entries) do
    entries
    |> Enum.sort_by(fn entry ->
      {Map.get(@type_order, entry.type, map_size(@type_order)), entry.label, entry.type}
    end)
    |> Enum.group_by(& &1.category)
    |> Enum.sort_by(fn {category, _} ->
      {Map.get(@category_order, category, map_size(@category_order)), category}
    end)
  end

  def entry(type, module) do
    metadata = module.metadata()

    %{
      type: type,
      label: metadata.label,
      category: Map.get(metadata, :category, category(type)),
      description: Map.get(metadata, :description, description(type)),
      icon: Map.get(metadata, :icon, type),
      keywords: Map.get(metadata, :keywords, []),
      thumbnail: Map.get(metadata, :thumbnail)
    }
  end

  def matches?(entry, query) do
    case query |> String.downcase() |> String.split() do
      [] ->
        true

      tokens ->
        text =
          [entry.type, entry.label, entry.category, entry.description | entry.keywords]
          |> Enum.join(" ")
          |> String.downcase()

        Enum.all?(tokens, &String.contains?(text, &1))
    end
  end

  @doc false
  def valid?(%{label: label} = metadata) do
    text?(label) and
      Enum.all?([:category, :description, :icon], fn key ->
        not Map.has_key?(metadata, key) or text?(Map.fetch!(metadata, key))
      end) and keywords?(Map.get(metadata, :keywords, [])) and
      thumbnail?(Map.get(metadata, :thumbnail))
  end

  def valid?(_), do: false

  defp text?(s), do: is_binary(s) and String.valid?(s) and String.trim(s) != ""
  defp keywords?([]), do: true
  defp keywords?([word | rest]), do: text?(word) and keywords?(rest)
  defp keywords?(_), do: false
  defp thumbnail?(nil), do: true

  defp thumbnail?("/" <> path),
    do:
      text?(path) and not String.starts_with?(path, "/") and
        not Regex.match?(~r/[\\\x00-\x20]/, path)

  defp thumbnail?(_), do: false
end
