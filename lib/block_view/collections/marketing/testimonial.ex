defmodule BlockView.Collections.Marketing.Testimonial do
  @moduledoc "A customer quote with a name and optional role."
  use Phoenix.Component
  @behaviour BlockView.Block
  alias BlockView.Collections.Writing.Fields

  def metadata, do: %{label: "Marketing testimonial"}
  def defaults, do: %{"content" => "", "name" => "", "role" => "", "alignment" => "left"}
  def settings, do: [Fields.alignment()]
  def validate(attrs), do: Fields.validate(attrs, defaults(), settings())

  def render(assigns) do
    assigns = assign(assigns, :attrs, assigns.block["attrs"])

    ~H"""
    <div :if={@editing} id={@id}>
      <Fields.field attrs={@attrs} field="content" label="Testimonial" rows={4} />
      <Fields.field attrs={@attrs} field="name" label="Customer name" />
      <Fields.field attrs={@attrs} field="role" label="Role or organization" />
    </div>
    <figure :if={!@editing} id={@id} class="bv-testimonial" data-alignment={@attrs["alignment"]}>
      <blockquote>{@attrs["content"]}</blockquote>
      <figcaption :if={@attrs["name"] != "" or @attrs["role"] != ""}>
        <strong>{@attrs["name"]}</strong>
        <span>{@attrs["role"]}</span>
      </figcaption>
    </figure>
    """
  end
end
