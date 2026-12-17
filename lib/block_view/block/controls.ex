defmodule BlockView.Block.Controls do
  @moduledoc false
  use Phoenix.Component

  def edit(assigns) do
    ~H"""
    <div id={@id} class="bv-fields">
      <.field
        :for={field <- @fields}
        input={@input}
        field={field}
        id={"#{@editor_id}-field-#{field.key}-#{@block["id"]}"}
        name={"attrs[#{field.key}]"}
        value={@attrs[field.key]}
      />
    </div>
    """
  end

  defp field(assigns), do: assigns.input.(assigns)

  defp input_type(:string, value) do
    if String.contains?(value, ["\r", "\n"]), do: :text, else: :string
  end

  defp input_type(type, _), do: type

  def input(assigns) do
    ~H"""
    <div class="bv-field">
      <label for={@id}>{@field.label}</label>
      <%= case input_type(@field.type, @value) do %>
        <% {:custom, module} -> %>
          <.custom_input module={module} field={@field} id={@id} name={@name} value={@value} />
        <% :text -> %>
          <textarea id={@id} name={@name} rows="3">{Phoenix.HTML.Form.normalize_value("textarea", @value)}</textarea>
        <% :boolean -> %>
          <input type="hidden" name={@name} value="false" />
          <input type="checkbox" id={@id} name={@name} value="true" checked={@value} />
        <% :select -> %>
          <select id={@id} name={@name}>
            <option :for={{label, value} <- @field.options} value={value} selected={@value == value}>
              {label}
            </option>
          </select>
        <% :number -> %>
          <input
            type="number"
            id={@id}
            name={@name}
            value={@value}
            min={@field.min}
            max={@field.max}
            step="any"
          />
        <% type -> %>
          <input
            type={if type == :image, do: "url", else: "text"}
            id={@id}
            name={@name}
            value={@value}
          />
      <% end %>
    </div>
    """
  end

  defp custom_input(assigns), do: assigns.module.input(assigns)
  defp custom_display(assigns), do: assigns.module.display(assigns)

  def display(assigns) do
    ~H"""
    <dl id={@id}>
      <div :for={field <- @fields}>
        <dt>{field.label}</dt>
        <dd>
          <%= case field.type do %>
            <% {:custom, module} -> %>
              <.custom_display
                module={module}
                field={field}
                id={"#{@editor_id}-display-#{field.key}-#{@block["id"]}"}
                value={@attrs[field.key]}
              />
            <% :image -> %>
              <img :if={@attrs[field.key] != ""} src={@attrs[field.key]} alt={field.label} />
            <% :select -> %>
              {elem(List.keyfind(field.options, @attrs[field.key], 1), 0)}
            <% _ -> %>
              {to_string(@attrs[field.key])}
          <% end %>
        </dd>
      </div>
    </dl>
    """
  end
end
