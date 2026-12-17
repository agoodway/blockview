defmodule BlockView.Collections.Media.Player do
  @moduledoc false
  use Phoenix.Component
  alias BlockView.Collections.Media.Fields

  def fields(kind) do
    [
      {"url", "#{kind} URL", :url},
      {"title", "#{kind} title", :text},
      {"transcript", "Transcript", :textarea}
    ] ++
      if(kind == "Video", do: [{"captions", "English captions URL (WebVTT)", :url}], else: [])
  end

  def render(assigns) do
    attrs = assigns.block["attrs"]
    fields = fields(assigns.kind)

    assigns =
      assign(assigns,
        player_attrs: style(assigns[:publication], "max-width: 100%"),
        transcript_attrs: style(assigns[:publication], "white-space: pre-wrap"),
        fields: fields,
        src: BlockView.Media.Source.display_url(attrs, assigns[:media_urls] || %{}),
        attrs: attrs,
        valid: match?({:ok, _}, Fields.validate(attrs, fields))
      )

    ~H"""
    <figure id={@id} class="bv-media-player">
      <%= if @valid do %>
        <figcaption>{Fields.label(@attrs["title"], @kind)}</figcaption>
        <button
          :if={@editing && @valid && @attrs["asset_id"]}
          type="button"
          phx-click={
            Phoenix.LiveView.JS.push("block_view:update",
              value: %{editor_id: @editor_id, id: @block["id"], attrs: %{url: "", asset_id: nil}}
            )
          }
        >Remove source</button>
        <Fields.inputs :if={@editing} id={@id} fields={@fields} attrs={@attrs} />
        <%= if @src == "" do %>
          <p>
            {if @attrs["asset_id"],
              do: "Unavailable media",
              else: "No #{String.downcase(@kind)} selected"}
          </p>
        <% else %>
          <video
            :if={@kind == "Video"}
            crossorigin={if String.starts_with?(@attrs["captions"], "https://"), do: "anonymous"}
            data-bv-preview={!!@attrs["asset_id"]}
            controls
            {@player_attrs}
            preload="metadata"
            aria-label={Fields.label(@attrs["title"], @kind)}
            src={@src}
          >
            <track
              :if={@attrs["captions"] != ""}
              kind="captions"
              srclang="en"
              label="English"
              src={@attrs["captions"]}
            />
          </video>
          <audio
            :if={@kind == "Audio"}
            data-bv-preview={!!@attrs["asset_id"]}
            controls
            {@player_attrs}
            preload="metadata"
            aria-label={Fields.label(@attrs["title"], @kind)}
            src={@src}
          ></audio>
          <span :if={@attrs["asset_id"]} hidden data-bv-unavailable>Unavailable media</span>
          <a href={@src} rel="noreferrer">Open {String.downcase(@kind)} file</a>
        <% end %>
        <details
          :if={@attrs["transcript"] != ""}
          phx-mounted={Phoenix.LiveView.JS.ignore_attributes("open")}
        >
          <summary>Transcript</summary>
          <p {@transcript_attrs}>{@attrs["transcript"]}</p>
        </details>
      <% else %>
        <p>Unavailable media</p>
      <% end %>
    </figure>
    """
  end

  defp style(%{mode: :headless}, _), do: []
  defp style(_, value), do: [style: value]
end
