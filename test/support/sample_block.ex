defmodule BlockView.Test.SampleBlock do
  use Phoenix.Component
  @behaviour BlockView.Block
  def metadata, do: %{label: "Sample"}
  def defaults, do: %{"content" => ""}
  def validate(%{"content" => text} = attrs) when is_binary(text), do: {:ok, attrs}
  def validate(_), do: {:error, %{"content" => "Expected text"}}

  def render(assigns) do
    ~H"""
    <p id={@id}>{@block["attrs"]["content"]}</p>
    """
  end
end
