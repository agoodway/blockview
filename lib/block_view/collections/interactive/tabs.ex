defmodule BlockView.Collections.Interactive.Tabs do
  @moduledoc "Accessible tabs enhanced by the BlockViewTabs LiveView hook."
  use Phoenix.Component
  @behaviour BlockView.Block
  alias BlockView.Collections.Interactive
  alias Interactive.Panels

  def metadata, do: %{label: "Tabs"}
  def defaults, do: Panels.defaults("More information")
  def validate(attrs), do: Panels.validate(attrs, 2)

  def render(assigns) do
    assigns =
      assign(assigns, attrs: assigns.block["attrs"], base: Interactive.instance_id(assigns))

    ~H"""
    <%= if @editing do %>
      <Panels.fields id={@id} attrs={@attrs} min={2} name="Tabs" />
    <% else %>
      <div id={@id} class="bv-tabs" phx-hook="BlockViewTabs">
        <div role="tablist" aria-label={@attrs["label"]}>
          <button
            :for={{item, i} <- Enum.with_index(@attrs["items"])}
            type="button"
            role="tab"
            id={"#{@base}-tab-#{i}"}
            aria-controls={"#{@base}-panel-#{i}"}
            aria-selected={to_string(i == 0)}
            tabindex={if i == 0, do: "0", else: "-1"}
          >{item["title"]}</button>
        </div>
        <div
          :for={{item, i} <- Enum.with_index(@attrs["items"])}
          role="tabpanel"
          id={"#{@base}-panel-#{i}"}
          aria-labelledby={"#{@base}-tab-#{i}"}
          tabindex="0"
          hidden={i != 0}
          phx-no-format
        >{item["body"]}</div>
      </div>
    <% end %>
    """
  end
end
