defmodule DemoWeb.Blocks.JournalImage do
  @moduledoc "Allow the publication's bundled photo alongside external images."
  @behaviour BlockView.Block
  alias BlockView.Blocks.Image

  defdelegate metadata(), to: Image
  defdelegate settings(), to: Image
  defdelegate defaults(), to: Image
  defdelegate render(assigns), to: Image

  def validate(%{"url" => "/images/kalsoy.png"} = attrs) do
    with {:ok, normalized} <- Image.validate(%{attrs | "url" => ""}),
         do: {:ok, %{normalized | "url" => attrs["url"]}}
  end

  def validate(attrs), do: Image.validate(attrs)
end
