defmodule BlockView.Writing do
  @moduledoc """
  Optional text and heading replacements. Merge `blocks/0` into your catalog
  before validation and use that same registry for editing and display.
  """
  use Phoenix.Component
  alias BlockView.Writing.{Heading, Text}

  def blocks, do: %{"text" => Text, "heading" => Heading}

  @doc "Insertion choices allowed in the current slot, sorted by display label."
  def catalog(editor) do
    entries =
      for type <- BlockView.Slots.insertion_types(editor) do
        BlockView.Metadata.entry(type, editor.registry[type])
      end

    Enum.sort_by(entries, &{&1.label, &1.type})
  end

  attr :media, :map, default: nil
  attr :media_urls, :map, default: %{}
  attr :editor, :map, required: true
  attr :sortable, :boolean, default: false
  attr :margin, :boolean, default: true
  attr :show_toolbar, :boolean, default: nil

  def editor(assigns) do
    ~H"""
    <BlockView.editor
      :if={@margin}
      editor={@editor}
      sortable={@sortable}
      media={@media}
      media_urls={@media_urls}
      show_toolbar={@show_toolbar}
    />
    <div :if={!@margin} data-writing-catalog={JSON.encode!(catalog(@editor))}>
      <BlockView.editor
        editor={@editor}
        sortable={@sortable}
        media={@media}
        media_urls={@media_urls}
        show_toolbar={@show_toolbar}
        margin={false}
      />
    </div>
    """
  end

  @marks ~w(strong em u code s sup sub)
  @colors ~w(pine cobalt plum brick ochre)

  @doc false
  def validate(module, %{"content" => [_ | _] = runs} = attrs) do
    case validate_runs(runs, 0, []) do
      {:ok, plain_text} ->
        with {:ok, normalized} <- module.validate(%{attrs | "content" => plain_text}) do
          {:ok, %{normalized | "content" => runs}}
        end

      :error ->
        {:error, %{"content" => "Invalid formatted text"}}
    end
  end

  def validate(module, attrs), do: module.validate(attrs)

  defp validate_runs([], _count, acc), do: {:ok, IO.iodata_to_binary(:lists.reverse(acc))}
  defp validate_runs(_runs, 10_000, _acc), do: :error

  defp validate_runs([%{"text" => text, "marks" => marks} = run | rest], count, acc)
       when map_size(run) == 2 and is_binary(text) and text != "" and is_list(marks) do
    if String.valid?(text) and valid_marks?(marks) do
      validate_runs(rest, count + 1, [text | acc])
    else
      :error
    end
  end

  defp validate_runs(_, _, _), do: :error

  defp valid_marks?([]), do: true
  defp valid_marks?([mark]), do: mark_bit(mark) != 0
  defp valid_marks?(marks), do: valid_marks_mask?(marks, 0)

  defp valid_marks_mask?([], _mask), do: true

  defp valid_marks_mask?([mark | rest], mask) do
    bit = mark_bit(mark)

    if bit != 0 and Bitwise.band(mask, bit) == 0 do
      valid_marks_mask?(rest, Bitwise.bor(mask, bit))
    else
      false
    end
  end

  defp mark_bit("strong"), do: 1
  defp mark_bit("em"), do: 2
  defp mark_bit("u"), do: 4
  defp mark_bit("code"), do: 8
  defp mark_bit("s"), do: 16
  defp mark_bit("sup"), do: 32
  defp mark_bit("sub"), do: 32
  defp mark_bit("color:" <> color) when color in @colors, do: 64
  defp mark_bit("highlight:" <> color) when color in @colors, do: 128

  defp mark_bit("link:" <> url) do
    if BlockView.Collections.Writing.Fields.https?(url), do: 256, else: 0
  end

  defp mark_bit(_), do: 0

  @doc "Flatten validated content for native controls, export and plain clipboard text."
  def plain(content) when is_binary(content), do: content

  def plain(runs) do
    for %{"text" => text} <- runs, into: <<>>, do: text
  end

  @doc """
  Recover marks for a text-only split event. The gap between the two
  fragments is the deleted selection. Reject stale or overlapping splits.
  """
  def split_content(content, left, right) when is_binary(left) and is_binary(right) do
    text = plain(content)
    start = byte_size(text) - byte_size(right)

    if byte_size(left) <= start and String.starts_with?(text, left) and
         String.ends_with?(text, right) do
      {:ok, fragment(content, 0, left), fragment(content, start, right)}
    else
      {:error, :stale_split}
    end
  end

  def split_content(_, _, _), do: {:error, :invalid_split}

  defp fragment(text, _, part) when is_binary(text) or part == "", do: part

  defp fragment(runs, start, part) do
    slice_runs(runs, 0, start, start + byte_size(part), [])
  end

  defp slice_runs([], _offset, _start, _stop, acc), do: :lists.reverse(acc)
  defp slice_runs(_runs, offset, _start, stop, acc) when offset >= stop, do: :lists.reverse(acc)

  defp slice_runs([%{"text" => text} = run | rest], offset, start, stop, acc) do
    len = byte_size(text)
    last = offset + len

    if last <= start do
      slice_runs(rest, last, start, stop, acc)
    else
      first = if start > offset, do: start, else: offset
      finish = if last < stop, do: last, else: stop
      size = finish - first

      piece =
        if first == offset and size == len do
          run
        else
          %{run | "text" => binary_part(text, first - offset, size)}
        end

      slice_runs(rest, last, start, stop, [piece | acc])
    end
  end

  @doc false
  def field(assigns) do
    content = assigns.block["attrs"]["content"]
    native = put_in(assigns.block, ["attrs", "content"], plain(content))
    assigns = assign(assigns, content: content, native: native)

    ~H"""
    <div
      id={"#{@id}-writing-#{@block["type"]}"}
      phx-hook="BlockViewWriting"
      phx-update="ignore"
      data-editor-id={@editor_id}
      data-id={@block["id"]}
      data-kind={@block["type"]}
      data-level={@block["attrs"]["level"]}
      data-alignment={@block["attrs"]["alignment"]}
      data-content={JSON.encode!(@content)}
    >
      <div data-native>
        <.native_field
          module={@module}
          id={@id}
          editor_id={@editor_id}
          block={@native}
          editing={true}
        />
      </div>
    </div>
    """
  end

  defp native_field(assigns), do: assigns.module.render(assigns)

  @doc false
  def inline(%{content: text} = assigns) when is_binary(text) do
    ~H"{@content}"
  end

  def inline(assigns) do
    ~H"""
    <.run :for={run <- @content} marks={run["marks"]} text={run["text"]} />
    """
  end

  defp run(%{marks: [mark | rest]} = assigns) when mark in @marks do
    assigns = assign(assigns, tag: mark, rest: rest)
    ~H"<.dynamic_tag tag_name={@tag}><.run marks={@rest} text={@text} /></.dynamic_tag>"
  end

  defp run(%{marks: ["link:" <> url | rest]} = assigns) do
    href = if BlockView.Collections.Writing.Fields.https?(url), do: url
    assigns = assign(assigns, url: href, rest: rest)
    ~H"<a href={@url}><.run marks={@rest} text={@text} /></a>"
  end

  defp run(%{marks: ["color:" <> color | rest]} = assigns) do
    assigns = assign(assigns, color: color, rest: rest)
    ~H"<span data-bv-color={@color}><.run marks={@rest} text={@text} /></span>"
  end

  defp run(%{marks: ["highlight:" <> color | rest]} = assigns) do
    assigns = assign(assigns, color: color, rest: rest)
    ~H"<span data-bv-highlight={@color}><.run marks={@rest} text={@text} /></span>"
  end

  defp run(assigns), do: ~H"{@text}"
end
