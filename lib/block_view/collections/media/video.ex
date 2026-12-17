defmodule BlockView.Collections.Media.Video do
  @moduledoc "Native video player with an optional transcript."
  use Phoenix.Component
  @behaviour BlockView.Block
  alias BlockView.Collections.Media.{Fields, Player}

  def optional_attributes, do: ["asset_id"]
  def metadata, do: %{label: "Video"}
  def defaults, do: Map.new(Player.fields("Video"), fn {key, _, _} -> {key, ""} end)
  def validate(attrs), do: Fields.validate(attrs, Player.fields("Video"))
  def render(assigns), do: assigns |> assign(:kind, "Video") |> Player.render()
end
