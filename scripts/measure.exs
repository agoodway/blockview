defmodule Measure do
  use Phoenix.Component
  alias BlockView.{Codec, Editor, Registry}

  def run(size) do
    {:ok, registry} = Registry.new(BlockView.builtins())

    blocks =
      for i <- 1..size do
        %{"id" => "p#{i}", "type" => "text", "attrs" => %{"content" => "Paragraph #{i}"}}
      end

    document = %{"version" => 1, "blocks" => blocks}
    id = "p#{size}"

    editor =
      Editor.new("bench", document, registry)
      |> dispatch("toggle", %{})
      |> dispatch("select", %{"id" => id})

    {:ok, ^document} = measure(size, "load", fn -> Codec.load(document, registry) end)

    updated =
      measure(size, "edit last", fn ->
        dispatch(editor, "update", %{"id" => id, "attrs" => %{"content" => "Last edit"}})
      end)

    "Last edit" = List.last(updated.document["blocks"])["attrs"]["content"]

    html =
      measure(size, "full edit render", fn ->
        render(%{editor: updated, __changed__: nil})
        |> Phoenix.HTML.Safe.to_iodata()
        |> IO.iodata_to_binary()
      end)

    true = String.contains?(html, "Last edit")
    IO.puts("#{size} blocks, #{byte_size(html)} bytes of uncompressed HTML")
  end

  defp dispatch(editor, event, params) do
    Editor.handle(editor, "block_view:" <> event, Map.put(params, "editor_id", editor.id))
  end

  defp render(assigns) do
    ~H"""
    <BlockView.editor editor={@editor} />
    """
  end

  defp measure(size, label, operation) do
    result = operation.()
    times = for _ <- 1..7, do: elem(:timer.tc(operation), 0)
    median = Enum.sort(times) |> Enum.at(3)
    IO.puts("#{size} blocks, #{label} median #{median} µs")
    result
  end
end

Enum.each([100, 1000], &Measure.run/1)
