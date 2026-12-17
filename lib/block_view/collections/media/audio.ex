defmodule BlockView.Collections.Media.Audio do
  @moduledoc "Native audio player with an optional transcript."
  use Phoenix.Component
  @behaviour BlockView.Block
  alias BlockView.Collections.Media.{Fields, Player}

  def optional_attributes, do: ["asset_id"]
  def metadata, do: %{label: "Audio"}
  def defaults, do: Map.new(Player.fields("Audio"), fn {key, _, _} -> {key, ""} end)
  def validate(attrs), do: Fields.validate(attrs, Player.fields("Audio"))
  def render(assigns), do: assigns |> assign(:kind, "Audio") |> Player.render()
end
