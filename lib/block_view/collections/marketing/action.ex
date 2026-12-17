defmodule BlockView.Collections.Marketing.Action do
  @moduledoc false
  use Phoenix.Component
  alias BlockView.Collections.Writing.Fields

  def fields(assigns) do
    ~H"""
    <Fields.field attrs={@attrs} field="label" label="Button label" />
    <Fields.field attrs={@attrs} field="url" label="Destination (HTTPS)" />
    """
  end

  def link_button(assigns) do
    ~H"""
    <%= if String.trim(@attrs["label"]) != "" do %>
      <%= if Fields.https?(@attrs["url"]) do %>
        <a class="bv-cta" href={@attrs["url"]}>{@attrs["label"]}</a>
      <% else %>
        <span class="bv-cta-label">{@attrs["label"]}</span>
      <% end %>
    <% end %>
    """
  end
end
