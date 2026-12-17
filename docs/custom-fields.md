# Reusable fields

Use a field module when several blocks need the same validation and controls.
Declare the module in trusted Elixir code. Documents contain only its value.

```elixir
defmodule ShopWeb.Color do
  use Phoenix.Component
  @behaviour BlockView.Field

  @impl true
  def normalize(value) do
    if is_binary(value) and Regex.match?(~r/\A#[a-fA-F0-9]{6}\z/, value),
      do: {:ok, String.downcase(value)},
      else: {:error, "Enter a six-digit hex color"}
  end

  @impl true
  def input(assigns) do
    ~H"""
    <input type="color" id={@id} name={@name} value={@value} />
    """
  end

  @impl true
  def display(assigns) do
    ~H"""
    <code id={@id} title={@field.label}>{@value}</code>
    """
  end
end
```

Inside a [block declaration](authoring.md), add the field with an explicit
default that normalizes to itself.

```elixir
field :accent, {:custom, ShopWeb.Color}, default: "#225588"
```

Handle both submitted and stored values in `normalize/1`. Return JSON data
(strings, numbers, booleans, nil, lists or string-keyed maps) or an error
message. BlockView associates the error with `"accent"`. Settings still use
selects.

The generated editor owns the form and label. Keep its scoped `@id` and
`@name` so two editors can show the same block. A block overriding `input/1`
can delegate other controls with `def input(assigns), do: super(assigns)`.
The generated read-only view calls the field's `display/1`. A block with its
own layout can use `@attrs["accent"]` directly.
