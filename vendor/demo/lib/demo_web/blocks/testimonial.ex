defmodule DemoWeb.Blocks.Testimonial do
  use BlockView.Block

  block "Testimonial" do
    field(:quote, :text)
    field(:author, :string, default: "Anonymous")
    field(:portrait, :image, label: "Portrait URL")
    field(:rating, :number, min: 1, max: 5, default: 5)
    field(:show_rating, :boolean, default: true)
    field(:source, :select, options: [{"Customer", "customer"}, {"Partner", "partner"}])
    setting(:alignment, options: ~w(left center right))
  end

  def display(assigns) do
    ~H"""
    <figure id={@id} data-alignment={@attrs["alignment"]} style={alignment(@attrs["alignment"])}>
      <blockquote style="white-space: pre-wrap">{@attrs["quote"]}</blockquote>
      <figcaption>
        <img :if={@attrs["portrait"] != ""} src={@attrs["portrait"]} alt="" width="48" />
        {@attrs["author"]} · {String.capitalize(@attrs["source"])}
        <span :if={@attrs["show_rating"]}>{@attrs["rating"]} / 5</span>
      </figcaption>
    </figure>
    """
  end

  defp alignment("center"), do: "text-align: center"
  defp alignment("right"), do: "text-align: right"
  defp alignment(_), do: "text-align: left"
end
