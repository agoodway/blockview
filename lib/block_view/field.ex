defmodule BlockView.Field do
  @moduledoc """
  A reusable control declared with `field :accent, {:custom, MyApp.Color}, default: "#225588"`.

  Normalize submitted and stored values to JSON data. The explicit default
  must already be normalized. Both components receive `@field`, `@id` and
  `@value`. Use `@id` and `@name` on the input inside BlockView's labeled form.
  """
  @callback normalize(term()) :: {:ok, term()} | {:error, String.t()}
  @callback input(map()) :: Phoenix.LiveView.Rendered.t()
  @callback display(map()) :: Phoenix.LiveView.Rendered.t()
end
