defmodule DemoWeb.Responses do
  @moduledoc "Acknowledge a visitor answer against the currently displayed form without storing it."
  use Phoenix.Component

  def submit(socket, params, documents) do
    scope = params["scope"]

    message =
      with %{} = document <- documents[scope],
           block = BlockView.Document.find(document, params["block_id"]),
           {:ok, _answer} <- BlockView.Collections.Interactive.Form.response(scope, block, params) do
        "Response received. This demo does not store answers."
      else
        _ -> "Please check your response."
      end

    {:noreply, assign(socket, :receipt, message)}
  end

  def receipt(assigns) do
    ~H"""
    <p :if={@message} role="status">{@message}</p>
    """
  end
end
