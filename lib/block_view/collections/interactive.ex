defmodule BlockView.Collections.Interactive do
  @moduledoc """
  Optional visitor interactions. Register the tabs hook from interactive.mjs,
  handle "block_view_response" in the host, and replace the empty embed
  catalog with a module using BlockView.Collections.Interactive.Embed.
  """
  alias __MODULE__.{Accordion, Embed, Form, Tabs}

  def blocks do
    %{"form" => Form, "accordion" => Accordion, "tabs" => Tabs, "live_component" => Embed}
  end

  @doc false
  def instance_id(%{editor_id: scope, block: %{"id" => id}}) do
    "bv-i-#{length_prefixed(scope)}-#{length_prefixed(id)}"
  end

  defp length_prefixed(value), do: "#{byte_size(value)}-#{value}"

  @doc false
  def label?(text) do
    is_binary(text) and byte_size(text) <= 256 and String.valid?(text) and String.trim(text) != ""
  end
end
