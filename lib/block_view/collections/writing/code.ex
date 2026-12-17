defmodule BlockView.Collections.Writing.Code do
  @moduledoc "Escaped source text with a language label and optional line wrapping."
  use Phoenix.Component
  @behaviour BlockView.Block
  alias BlockView.Collections.Writing.Fields

  def metadata, do: %{label: "Code"}
  def defaults, do: %{"content" => "", "language" => "plain", "wrap" => "off"}

  @languages [
    {"Plain text", "plain"},
    {"Elixir", "elixir"},
    {"HTML", "html"},
    {"CSS", "css"},
    {"JavaScript", "javascript"},
    {"JSON", "json"},
    {"Python", "python"},
    {"Shell", "shell"},
    {"SQL", "sql"}
  ]

  def settings do
    [
      %{key: "language", label: "Language", options: @languages},
      Fields.choice("wrap", ~w(off on))
    ]
  end

  def validate(attrs), do: Fields.validate(attrs, defaults(), settings())

  def render(assigns) do
    attrs = assigns.block["attrs"]

    label =
      Enum.find_value(@languages, fn {label, value} ->
        if value == attrs["language"], do: label
      end)

    assigns = assign(assigns, attrs: attrs, language: label)

    ~H"""
    <div :if={@editing} id={@id} class="bv-source-editor">
      <Fields.field attrs={@attrs} field="content" label="Source code" rows={8} code />
    </div>
    <figure :if={!@editing} id={@id} class="bv-source" data-wrap={@attrs["wrap"]}>
      <figcaption>{@language}</figcaption>
      <pre
        tabindex={if @attrs["wrap"] == "off", do: "0"}
        role="region"
        aria-label={"#{@language} code"}
      ><code>{@attrs["content"]}</code></pre>
    </figure>
    """
  end
end
