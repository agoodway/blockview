defmodule Demo.Journal do
  def new_id, do: Base.url_encode64(:crypto.strong_rand_bytes(12), padding: false)

  def blank do
    build(%{
      "version" => 2,
      "blocks" => [
        block("heading", "heading", %{"level" => "h1"}),
        block("text", "text", %{})
      ]
    })
  end

  def excerpt(side) do
    {title, paragraph} =
      case side do
        "left" ->
          {"The morning ferry",
           "Rain tapped on the cabin windows as we pulled away from Klaksvík. By the time the ferry reached Kalsoy, the sky had cleared."}

        "right" ->
          {"Above the sea",
           "We followed a narrow path through the wet grass. At the ridge, the clouds lifted and the whole north coast came into view."}
      end

    build(%{
      "version" => 1,
      "blocks" => [
        block("title", "heading", %{"level" => "h2", "content" => title}),
        block("a", "text", %{"content" => paragraph})
      ]
    })
  end

  def document do
    pack =
      column("pack", [
        block("pack-title", "heading", %{"level" => "h3", "content" => "In the day pack"}),
        block("checklist", "checklist", %{
          "completed" => "keep",
          "items" => [
            %{"text" => "Waterproof shell", "done" => true},
            %{"text" => "Notebook and pencil", "done" => true},
            %{"text" => "Spare film", "done" => false}
          ]
        })
      ])

    note =
      column("note", [
        block("callout", "callout", %{
          "tone" => "note",
          "content" => "The last frame on the roll caught the ferry turning back toward Klaksvík."
        })
      ])

    build(%{
      "version" => 2,
      "blocks" => [
        block("heading", "heading", %{"level" => "h1", "content" => "Walking above the sea"}),
        block("byline", "byline", %{
          "name" => "Elin Moss",
          "date" => "12 June 2026",
          "minutes" => 4
        }),
        block("text", "text", %{
          "content" =>
            "By the time the ferry reached Kalsoy, the rain had stopped. We followed a narrow path through the wet grass, with the sound of the sea somewhere below us."
        }),
        block("image", "image", %{
          "url" => "/images/kalsoy.png",
          "size" => "large",
          "alt" => "A walker on the sunlit green cliffs above the sea on Kalsoy",
          "caption" => "The northern ridge of Kalsoy, Faroe Islands. · 07:42"
        }),
        block("light", "heading", %{"level" => "h2", "content" => "A change in the light"}),
        block("trail", "text", %{
          "content" =>
            "For the first hour we could see only the next few metres of trail. Then the cloud lifted, all at once, and the whole north coast came into view."
        }),
        block("quote", "quote", %{
          "content" =>
            "“From the water the islands had looked like walls. From up here they looked like folds in a sheet of paper.”"
        }),
        block("coffee", "text", %{
          "content" =>
            "We sat down behind a low stone wall and poured coffee from the flask. Across the channel a patch of sunlight moved slowly from one hillside to the next."
        }),
        block("divider", "divider", %{"width" => "full", "thickness" => "small"}),
        Map.put(block("columns", "columns", %{}), "slots", %{"columns" => [pack, note]})
      ]
    })
  end

  defp build(doc) do
    registry = Demo.Catalog.journal_registry()
    Map.update!(doc, "blocks", &with_defaults(&1, registry))
  end

  defp with_defaults(blocks, registry) do
    Enum.map(blocks, fn block ->
      module = Map.fetch!(registry, block["type"])
      block = Map.update!(block, "attrs", &Map.merge(module.defaults(), &1))

      if block["slots"] do
        Map.update!(block, "slots", fn slots ->
          Map.new(slots, fn {name, children} -> {name, with_defaults(children, registry)} end)
        end)
      else
        block
      end
    end)
  end

  defp column(id, children) do
    Map.put(block(id, "column", %{}), "slots", %{"content" => children})
  end

  defp block(id, type, attrs) do
    %{"id" => id, "type" => type, "attrs" => attrs}
  end
end
