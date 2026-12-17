defmodule BlockView.Blocks.Divider do
  @moduledoc "A semantic horizontal rule customized through the settings panel."
  use Phoenix.Component
  @behaviour BlockView.Block

  @choices [
    {"style", ~w(solid dashed dotted double)},
    {"thickness", ~w(small medium large)},
    {"width", ~w(narrow wide full)},
    {"spacing", ~w(small medium large)}
  ]

  def metadata, do: %{label: "Divider"}

  def defaults do
    %{"style" => "solid", "thickness" => "medium", "width" => "wide", "spacing" => "medium"}
  end

  def settings do
    for {key, values} <- @choices do
      %{
        key: key,
        label: String.capitalize(key),
        options: Enum.map(values, &{String.capitalize(&1), &1})
      }
    end
  end

  def validate(attrs) when is_map(attrs) do
    case Enum.find(@choices, fn {key, values} -> attrs[key] not in values end) do
      {key, _} -> {:error, %{key => "Choose a divider #{key}"}}
      nil when map_size(attrs) == length(@choices) -> {:ok, attrs}
      nil -> {:error, %{"attrs" => "Unexpected divider attribute"}}
    end
  end

  def validate(_), do: {:error, %{"attrs" => "Expected divider attributes"}}

  def render(assigns) do
    assigns = assign(assigns, :attrs, assigns.block["attrs"])

    ~H"""
    <hr
      id={@id}
      class="bv-divider"
      data-style={@attrs["style"]}
      data-thickness={@attrs["thickness"]}
      data-width={@attrs["width"]}
      data-spacing={@attrs["spacing"]}
    />
    """
  end
end
