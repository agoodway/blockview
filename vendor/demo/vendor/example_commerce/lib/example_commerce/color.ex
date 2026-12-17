defmodule ExampleCommerce.Color do
  use Phoenix.Component
  @behaviour BlockView.Field

  @impl true
  def normalize(value) do
    if is_binary(value) and Regex.match?(~r/\A#[0-9A-Fa-f]{6}\z/, value),
      do: {:ok, String.downcase(value)},
      else: {:error, "Use a six-digit hex color such as #225588"}
  end

  @impl true
  def input(assigns) do
    ~H"""
    <div class="commerce-color">
      <input type="color" id={@id} name={@name} value={@value} />
      <code>{@value}</code>
    </div>
    """
  end

  @impl true
  def display(assigns) do
    ~H"""
    <code id={@id}>{@value}</code>
    """
  end
end
