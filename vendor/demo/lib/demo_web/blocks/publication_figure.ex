defmodule DemoWeb.Blocks.PublicationFigure do
  @moduledoc "A publication-only figure using attributes validated by JournalImage."
  use Phoenix.Component

  def render(assigns) do
    assigns = assign(assigns, :attrs, assigns.block["attrs"])

    ~H"""
    <figure id={@id} data-publication-figure>
      <img :if={@attrs["url"] != ""} src={@attrs["url"]} alt={@attrs["alt"]} />
      <figcaption :if={@attrs["caption"] != ""}>
        <strong>Figure</strong> {@attrs["caption"]}
      </figcaption>
    </figure>
    """
  end
end
