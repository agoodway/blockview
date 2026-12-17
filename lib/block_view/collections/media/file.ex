defmodule BlockView.Collections.Media.File do
  @moduledoc "A labeled download link. The destination server controls cross-origin download behavior."
  use Phoenix.Component
  @behaviour BlockView.Block
  alias BlockView.Collections.Media.Fields

  @fields [{"url", "File URL", :url}, {"label", "Download label", :text}]
  def optional_attributes, do: ["asset_id"]
  def metadata, do: %{label: "File"}
  def defaults, do: %{"url" => "", "label" => ""}
  def validate(attrs), do: Fields.validate(attrs, @fields)

  def render(assigns) do
    attrs = assigns.block["attrs"]

    assigns =
      assign(assigns,
        src: BlockView.Media.Source.display_url(attrs, assigns[:media_urls] || %{}),
        attrs: attrs,
        fields: @fields,
        valid: match?({:ok, _}, validate(attrs))
      )

    ~H"""
    <div id={@id} class="bv-media-file">
      <button
        :if={@editing && @valid && @attrs["asset_id"]}
        type="button"
        phx-click={
          Phoenix.LiveView.JS.push("block_view:update",
            value: %{editor_id: @editor_id, id: @block["id"], attrs: %{url: "", asset_id: nil}}
          )
        }
      >Remove source</button>
      <Fields.inputs :if={@editing && @valid} id={@id} fields={@fields} attrs={@attrs} />
      <%= if @valid && @src != "" do %>
        <a download rel="noreferrer" href={@src}>{Fields.label(
          @attrs["label"],
          "Download file"
        )}</a>
      <% else %>
        <p>{if @valid && @attrs["asset_id"], do: "Unavailable media", else: "No file selected"}</p>
      <% end %>
    </div>
    """
  end
end
