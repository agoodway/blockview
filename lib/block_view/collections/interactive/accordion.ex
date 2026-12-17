defmodule BlockView.Collections.Interactive.Accordion do
  @moduledoc "Native, independently expandable disclosures."
  use Phoenix.Component
  @behaviour BlockView.Block
  alias BlockView.Collections.Interactive.Panels

  def metadata, do: %{label: "Accordion"}
  def defaults, do: Panels.defaults("Frequently asked questions")
  def validate(attrs), do: Panels.validate(attrs, 1)

  def render(assigns) do
    assigns = assign(assigns, :attrs, assigns.block["attrs"])

    ~H"""
    <%= if @editing do %>
      <Panels.fields id={@id} attrs={@attrs} min={1} name="Accordion" />
    <% else %>
      <div id={@id} role="group" aria-label={@attrs["label"]} class="bv-disclosures">
        <details
          :for={item <- @attrs["items"]}
          phx-mounted={Phoenix.LiveView.JS.ignore_attributes("open")}
        >
          <summary>{item["title"]}</summary>
          <p>{item["body"]}</p>
        </details>
      </div>
    <% end %>
    """
  end
end
