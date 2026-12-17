defmodule BlockView.Collections.Media.Gallery do
  @moduledoc "An ordered gallery of up to twelve images with individual alt text."
  use Phoenix.Component
  @behaviour BlockView.Block
  alias BlockView.Collections.Media.Fields

  @limit 12
  @fields [{"url", "Image URL", :url}, {"alt", "Alternative text", :text}]
  @blank %{"url" => "", "alt" => ""}

  def optional_attributes, do: []
  def metadata, do: %{label: "Gallery"}
  def defaults, do: %{"items" => []}

  def validate(%{"items" => items} = attrs)
      when map_size(attrs) == 1 and is_map(items) and map_size(items) in 1..@limit do
    rows = items |> indexed_rows() |> Enum.reject(&(&1 == @blank))
    validate(%{"items" => rows})
  end

  def validate(%{"items" => items} = attrs)
      when map_size(attrs) == 1 and is_list(items) and length(items) <= @limit do
    case Enum.find_index(items, &(not match?({:ok, _}, Fields.validate(&1, @fields)))) do
      nil -> {:ok, attrs}
      i -> {:error, %{"items" => "Check the URL and alternative text for image #{i + 1}"}}
    end
  end

  def validate(_), do: {:error, %{"items" => "Expected up to twelve gallery images"}}

  defp indexed_rows(items) do
    for i <- 0..(map_size(items) - 1), do: items[Integer.to_string(i)]
  end

  def render(assigns) do
    items =
      case validate(assigns.block["attrs"]) do
        {:ok, %{"items" => items}} -> items
        _ -> []
      end

    assigns =
      assign(assigns,
        headless_reader: match?(%{mode: :headless}, assigns[:publication]),
        fields: @fields,
        item_count: length(items),
        limit_value: @limit,
        rows: Enum.take(items ++ [@blank], @limit),
        items: items,
        images:
          for(
            row <- items,
            row["url"] != "" || row["asset_id"],
            do:
              {row["alt"], !!row["asset_id"],
               BlockView.Media.Source.display_url(row, assigns[:media_urls] || %{})}
          )
      )

    ~H"""
    <div id={@id} class="bv-media-gallery">
      <div :if={@editing}>
        <button
          :if={assigns[:media] && @item_count < @limit_value}
          type="button"
          data-bv-media-action="append_gallery"
        >Add photo</button>
        <p>Add up to twelve images. Clear both fields to remove an image.</p>
        <%!-- Replace shifted inputs on removal. LiveView preserves the value of a focused input. --%>
        <fieldset :for={{row, index} <- Enum.with_index(@rows)}>
          <legend>Image {index + 1}</legend>
          <Fields.inputs
            id={"#{@id}-#{index}-#{max(0, @item_count - index - 1)}"}
            prefix={"attrs[items][#{index}]"}
            fields={@fields}
            attrs={row}
          />
          <button
            :if={row["asset_id"]}
            type="button"
            phx-click={
              Phoenix.LiveView.JS.push("block_view:update",
                value: %{
                  editor_id: @editor_id,
                  id: @block["id"],
                  attrs: %{items: List.delete_at(@items, index)}
                }
              )
            }
          >Remove image {index + 1}</button>
        </fieldset>
      </div>
      <p :if={@images == []}>No images selected</p>
      <ul :if={@images != []} aria-label="Image gallery">
        <li :for={{alt, managed, src} <- @images}>
          <span :if={src == ""}>Unavailable media</span>
          <img
            :if={src != ""}
            {if @headless_reader, do: [], else: [style: "max-width: 100%; height: auto"]}
            data-bv-preview={managed}
            loading="lazy"
            src={src}
            alt={alt}
          />
          <span :if={managed && src != ""} hidden data-bv-unavailable>Unavailable media</span>
        </li>
      </ul>
    </div>
    """
  end
end
