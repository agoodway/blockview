defmodule BlockView.Collections.Marketing do
  @moduledoc "Optional marketing blocks with plain text and HTTPS calls to action."

  @spec blocks() :: BlockView.Registry.t()
  def blocks do
    %{
      "hero" => __MODULE__.Hero,
      "button" => __MODULE__.Button,
      "testimonial" => __MODULE__.Testimonial,
      "pricing" => __MODULE__.Pricing
    }
  end
end
