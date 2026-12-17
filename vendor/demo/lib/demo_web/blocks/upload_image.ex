defmodule DemoWeb.Blocks.UploadImage do
  @moduledoc "Host override accepting local upload references alongside the standard HTTPS images."
  use Phoenix.Component
  @behaviour BlockView.Block
  alias BlockView.Blocks.Image

  defdelegate metadata(), to: Image
  defdelegate defaults(), to: Image
  defdelegate settings(), to: Image

  def validate(%{"url" => "/uploads/files/" <> token} = attrs) do
    with true <- String.valid?(token) and Regex.match?(~r/\A[A-Za-z0-9_-]{22}\z/, token),
         {:ok, normalized} <- Image.validate(%{attrs | "url" => ""}) do
      {:ok, %{normalized | "url" => attrs["url"]}}
    else
      false -> {:error, %{"url" => "Invalid upload reference"}}
      error -> error
    end
  end

  def validate(attrs), do: Image.validate(attrs)

  def render(%{block: %{"attrs" => %{"url" => "/uploads/files/" <> _} = attrs}} = assigns) do
    assigns = assign(assigns, attrs: attrs, valid: match?({:ok, _}, validate(attrs)))

    ~H"""
    <div :if={@editing && @valid} class="bv-image-fields">
      <label>Alt text<input name="attrs[alt]" value={@attrs["alt"]} /></label>
      <label>Caption<input name="attrs[caption]" value={@attrs["caption"]} /></label>
    </div>
    <Image.render :if={@valid} id={@id} block={@block} editing={false} editor_id={@editor_id} />
    """
  end

  def render(assigns), do: Image.render(assigns)
end
