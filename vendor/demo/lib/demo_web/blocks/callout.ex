defmodule DemoWeb.Blocks.Callout do
  use Phoenix.Component
  @behaviour BlockView.Block

  @tones [{"Info", "info"}, {"Warning", "warning"}, {"Field note", "note"}]
  @values Enum.map(@tones, &elem(&1, 1))

  @impl true
  def metadata, do: %{label: "Callout"}

  @impl true
  def defaults, do: %{"content" => "", "tone" => "info"}

  @impl true
  def settings, do: [%{key: "tone", label: "Tone", options: @tones}]

  @impl true
  def validate(%{"content" => content, "tone" => tone} = attrs) when map_size(attrs) == 2 do
    cond do
      tone not in @values ->
        {:error, %{"tone" => "Choose Info or Warning"}}

      not is_binary(content) or not String.valid?(content) or String.length(content) > 10_000 ->
        {:error, %{"content" => "Enter up to 10,000 characters"}}

      true ->
        {:ok, attrs}
    end
  end

  def validate(_), do: {:error, %{"content" => "Expected content and tone"}}

  @impl true
  def render(assigns) do
    assigns = assign(assigns, :attrs, assigns.block["attrs"])

    ~H"""
    <aside id={@id} class="callout" data-tone={@attrs["tone"]}>
      <span class="callout-tone">{if @attrs["tone"] == "note",
        do: "Field note",
        else: String.capitalize(@attrs["tone"])}</span>
      <label :if={@editing}>
        Callout <textarea name="attrs[content]" rows="3">{Phoenix.HTML.Form.normalize_value("textarea", @attrs["content"])}</textarea>
      </label>
      <p :if={!@editing}>{@attrs["content"]}</p>
    </aside>
    """
  end
end
