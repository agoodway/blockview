defmodule BlockView.Blocks.Image do
  @moduledoc "An HTTPS or managed image with alternative text and an optional caption."
  use Phoenix.Component
  @behaviour BlockView.Block

  alias BlockView.Media.Source

  @sizes ~w(small medium large)
  @alignments ~w(left center right)

  def optional_attributes, do: ["asset_id"]
  def metadata, do: %{label: "Image"}

  def defaults do
    %{"url" => "", "alt" => "", "caption" => "", "size" => "medium", "alignment" => "center"}
  end

  def settings do
    for {key, options} <- [{"size", @sizes}, {"alignment", @alignments}] do
      %{
        key: key,
        label: String.capitalize(key),
        options: Enum.map(options, &{String.capitalize(&1), &1})
      }
    end
  end

  def validate(attrs) when is_map(attrs) do
    cond do
      not Source.valid_reference?(attrs) ->
        {:error, %{"asset_id" => "Invalid media source"}}

      not valid_url?(attrs["url"]) ->
        {:error, %{"url" => "Enter an HTTPS URL with a host"}}

      not text?(attrs["alt"]) ->
        {:error, %{"alt" => "Expected text"}}

      not text?(attrs["caption"]) ->
        {:error, %{"caption" => "Expected text"}}

      attrs["size"] not in @sizes ->
        {:error, %{"size" => "Choose an image size"}}

      attrs["alignment"] not in @alignments ->
        {:error, %{"alignment" => "Choose an alignment"}}

      map_size(Map.delete(attrs, "asset_id")) != 5 ->
        {:error, %{"attrs" => "Unexpected image attribute"}}

      true ->
        {:ok, attrs}
    end
  end

  def validate(_), do: {:error, %{"attrs" => "Expected image attributes"}}

  defp text?(value), do: is_binary(value) and String.valid?(value)
  defp valid_url?(""), do: true

  defp valid_url?(url) do
    text?(url) and match?({:ok, %URI{scheme: "https", host: <<_, _::binary>>}}, URI.new(url))
  end

  def render(assigns) do
    attrs = assigns.block["attrs"]

    assigns =
      assigns
      |> assign(:attrs, attrs)
      |> assign(:src, Source.display_url(attrs, assigns[:media_urls] || %{}))
      |> assign(:empty, attrs["url"] == "" and not Map.has_key?(attrs, "asset_id"))
      |> assign_new(:media, fn -> nil end)
      |> assign(:alignments, @alignments)
      |> assign(:prefix, "#{assigns.editor_id}-image")
      |> assign(:suffix, assigns.block["id"])
      |> assign_new(:upload_target, fn -> nil end)

    ~H"""
    <div
      :if={@editing}
      id={@id <> "-edit"}
      class="bv-image-edit"
      data-editor={@editor_id}
      data-id={@suffix}
      data-asset-id={@attrs["asset_id"]}
      phx-hook={if @upload_target || @media || assigns[:margin], do: "BVImage"}
    >
      <div class="bv-image-fields bv-image-source">
        <label for={"#{@prefix}-url-#{@suffix}"}>Image URL</label>
        <input
          id={"#{@prefix}-url-#{@suffix}"}
          type="text"
          inputmode="url"
          autocomplete="off"
          name="attrs[url]"
          value={@attrs["url"]}
          readonly={String.starts_with?(@attrs["url"], "/uploads/files/")}
        />
      </div>
      <div hidden class={["bv-image-tools", @empty && "bv-media-drop"]}>
        <%= if @empty do %>
          <.image_icon />
          <strong>Add an image</strong>
        <% else %>
          <select data-setting="alignment" aria-label="Image alignment">
            <option
              :for={alignment <- @alignments}
              value={alignment}
              selected={alignment == @attrs["alignment"]}
            >
              Align {alignment}
            </option>
          </select>
          <select data-setting="size" aria-label="Image width">
            <option
              :for={{size, width} <- [{"small", 50}, {"medium", 75}, {"large", 100}]}
              value={size}
              selected={size == @attrs["size"]}
            >
              Width {width}%
            </option>
          </select>
        <% end %>
        <button
          :if={@upload_target}
          type="button"
          phx-click={
            Phoenix.LiveView.JS.push("replace", value: %{id: @suffix})
            |> Phoenix.LiveView.JS.focus(to: @upload_target)
          }
        >
          {if @empty, do: "Choose file", else: "Replace file"}
        </button>
        <button
          :if={@media && (!@empty || @media.adapter.authorize(@media.context, :upload, nil) == :ok)}
          type="button"
          data-bv-media-action="replace"
          data-accept={if @empty, do: image_accept(@media)}
        >
          {if @empty, do: "Choose file", else: "Replace file"}
        </button>
        <button
          :if={@empty && @media && BlockView.Media.Picker.can_list?(@media)}
          type="button"
          data-bv-media-action="replace"
          data-bv-library
        >Media library</button>
        <button type="button" data-media-url class={@empty && !@media && "bv-media-primary"}>
          {if @empty || @upload_target || @media, do: "From URL", else: "Replace"}
        </button>
        <button :if={!@empty} type="button" data-media-remove>Remove</button>
      </div>
      <.source_dialog
        id={@id <> if(@empty, do: "-insert", else: "-replace")}
        replacing={!@empty}
      />
      <.figure id={@id} attrs={@attrs} src={@src} editing={true} />
      <div class="bv-image-fields bv-image-description">
        <div class="bv-image-caption">
          <label for={"#{@prefix}-caption-#{@suffix}"}>Caption</label>
          <input
            id={"#{@prefix}-caption-#{@suffix}"}
            type="text"
            name="attrs[caption]"
            placeholder="Add a caption"
            value={@attrs["caption"]}
          />
        </div>
        <div>
          <label for={"#{@prefix}-alt-#{@suffix}"}>Alt text</label>
          <input
            id={"#{@prefix}-alt-#{@suffix}"}
            type="text"
            name="attrs[alt]"
            placeholder="Describe the image or leave blank if decorative"
            value={@attrs["alt"]}
          />
        </div>
      </div>
    </div>
    <.figure :if={!@editing} id={@id} attrs={@attrs} src={@src} editing={false} />
    """
  end

  defp image_accept(%{adapter: adapter, context: context}) do
    case adapter.options(context)[:accept] do
      types when is_list(types) ->
        types
        |> Enum.filter(
          &(String.starts_with?(&1, "image/") ||
              String.starts_with?(MIME.from_path("file" <> &1), "image/"))
        )
        |> Enum.join(",")

      _ ->
        "image/*"
    end
  end

  defp figure(assigns) do
    ~H"""
    <figure id={@id} class="bv-image" data-size={@attrs["size"]} data-alignment={@attrs["alignment"]}>
      <%= if @src == "" do %>
        <div class="bv-image-placeholder">
          {if @attrs["asset_id"], do: "Unavailable media", else: "No image selected"}
        </div>
      <% else %>
        <img src={@src} alt={@attrs["alt"]} data-bv-preview={!!@attrs["asset_id"]} />
        <span :if={@attrs["asset_id"]} hidden data-bv-unavailable>Unavailable media</span>
        <div
          :for={side <- ~w(left right)}
          :if={@editing}
          hidden
          data-resize={side}
          role="separator"
          tabindex="0"
          aria-label={"Resize image from #{side}"}
          aria-orientation="vertical"
          aria-valuemin="50"
          aria-valuemax="100"
          aria-valuenow={%{"small" => 50, "medium" => 75, "large" => 100}[@attrs["size"]]}
        />
      <% end %>
      <figcaption :if={!@editing && @attrs["caption"] != ""}>{@attrs["caption"]}</figcaption>
    </figure>
    """
  end

  @doc false
  def image_icon(assigns) do
    ~H"""
    <svg
      aria-hidden="true"
      width="28"
      height="28"
      viewBox="0 0 24 24"
      fill="none"
      stroke="currentColor"
      stroke-width="1.75"
      stroke-linecap="round"
      stroke-linejoin="round"
    >
      <path d="M12 16V3M6 9l6-6 6 6M3 15v6h18v-6" />
    </svg>
    """
  end

  @doc false
  def source_dialog(assigns) do
    ~H"""
    <dialog id={@id} class="bv-media-dialog" phx-update="ignore" aria-label="Image from URL">
      <label for={@id <> "-url"}>Image address</label>
      <input
        id={@id <> "-url"}
        type="text"
        inputmode="url"
        placeholder="https://"
        aria-describedby={@id <> "-error"}
      />
      <p id={@id <> "-error"} role="alert"></p>
      <div class="bv-media-row">
        <button type="button" class="bv-media-primary" data-media-apply>
          {if @replacing, do: "Replace image", else: "Insert image"}
        </button>
        <button type="button" data-media-cancel>Cancel</button>
      </div>
    </dialog>
    """
  end
end
