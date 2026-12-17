defmodule BlockView.Layouts.ResizableColumns do
  @moduledoc """
  Opt-in replacement for the "columns" registry entry in new documents.
  Existing documents need a "ratio" attribute (default "50") on each columns block.
  """
  alias BlockView.Layouts.Columns

  def metadata, do: Columns.metadata()
  def slots, do: Columns.slots()
  def render(assigns), do: Columns.render(assigns)
  def defaults, do: Map.put(Columns.defaults(), "ratio", "50")

  @ratios for n <- 20..80, do: {"#{n} / #{100 - n}", to_string(n)}
  def settings, do: [%{label: "Ratio", key: "ratio", options: @ratios} | Columns.settings()]

  def validate(attrs) do
    if Enum.any?(@ratios, fn {_, value} -> value == attrs["ratio"] end),
      do: Columns.validate(attrs),
      else: {:error, %{"ratio" => "Choose a ratio between 20% and 80%"}}
  end
end
