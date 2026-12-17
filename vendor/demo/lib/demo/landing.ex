defmodule Demo.Landing do
  defmodule Ridge do
    use BlockView.Block

    block "Kalsoy image" do
      field(:alt, :string, default: "Kalsoy ridge")
    end

    def display(assigns) do
      ~H"""
      <img id={@id} class="north-photo" src="/images/kalsoy.png" alt={@attrs["alt"]} />
      """
    end
  end

  defmodule Quote do
    use BlockView.Block

    block "Quotation" do
      field(:quote, :text)
      field(:credit, :string)
    end

    def display(assigns) do
      ~H"""
      <blockquote id={@id} class="north-quote">
        {@attrs["quote"]}<small>{@attrs["credit"]}</small>
      </blockquote>
      """
    end
  end

  defmodule Button do
    use BlockView.Block

    block "Button" do
      field(:label, :string, default: "Choose a guide")
      setting(:destination, options: [{"Guides", "guides"}, {"Field note", "journal"}])
      setting(:style, options: ~w(primary border soft))
    end

    def display(assigns) do
      ~H"""
      <a
        id={@id}
        class="north-link"
        data-style={@attrs["style"]}
        href={
          if @attrs["destination"] == "guides", do: "##{@editor_id}-content-plans", else: "/writing"
        }
      >
        {@attrs["label"]}
      </a>
      """
    end
  end

  def registry do
    {:ok, registry} =
      BlockView.builtins()
      |> Map.merge(BlockView.Layouts.blocks())
      |> Map.merge(%{
        "columns" => BlockView.Layouts.ResizableColumns,
        "ridge" => Ridge,
        "quote" => Quote,
        "button" => Button
      })
      |> BlockView.Registry.new()

    registry
  end

  def seed(registry) do
    block = fn type, id, attrs ->
      %{"id" => id, "type" => type, "attrs" => Map.merge(registry[type].defaults(), attrs)}
    end

    text = fn id, value -> block.("text", id, %{"content" => value}) end

    heading = fn id, value, level ->
      block.("heading", id, %{"content" => value, "level" => level})
    end

    group = fn type, id, attrs, children ->
      slot = if type == "columns", do: "columns", else: "content"
      Map.put(block.(type, id, attrs), "slots", %{slot => children})
    end

    hero =
      group.("container", "hero", %{"width" => "full"}, [
        text.("series", "Northbound   /   Walking guides"),
        heading.("headline", "Take the slower route.", "h1"),
        text.("deck", "Independent island guides, written one walk at a time."),
        group.("grid", "links", %{"gap" => "small"}, [
          block.("button", "guides", %{"label" => "Get the guides"}),
          block.("button", "read", %{
            "label" => "Read a field note",
            "destination" => "journal",
            "style" => "border"
          })
        ])
      ])

    split =
      group.("columns", "islands", %{}, [
        group.("column", "photo", %{}, [block.("ridge", "kalsoy", %{})]),
        group.("column", "story", %{"align" => "center"}, [
          text.("island", "01  /  Faroe Islands"),
          heading.("walk", "Walking above the sea", "h2"),
          text.(
            "description",
            "Follow Elin across Kalsoy, from the morning ferry to the northern ridge."
          ),
          block.("button", "explore", %{
            "label" => "Explore Kalsoy →",
            "destination" => "journal",
            "style" => "soft"
          })
        ])
      ])

    features =
      for {id, title, body} <- [
            {"maps", "Mapped walks", "Offline routes for every island."},
            {"voices", "Local voices", "Stories from the people you meet."},
            {"notes", "Field notes", "A new essay every month."}
          ] do
        group.("column", id, %{"gap" => "small"}, [
          heading.("#{id}-title", title, "h3"),
          text.("#{id}-body", body)
        ])
      end

    quotes =
      group.("grid", "quotes", %{}, [
        block.("quote", "ada", %{
          "quote" => "“We took the early ferry twice.”",
          "credit" => "Ada · Reader"
        }),
        block.("quote", "tom", %{
          "quote" => "“The map stayed in my pocket all week.”",
          "credit" => "Tom · Walker"
        })
      ])

    prices =
      for {id, label, price, body} <- [
            {"single", "Single island", "$12", "One digital field guide."},
            {"all", "All islands", "$36", "The complete collection."}
          ] do
        group.("column", id, %{"gap" => "small"}, [
          text.("#{id}-label", label),
          heading.("#{id}-price", price, "h3"),
          text.("#{id}-body", body)
        ])
      end

    page =
      group.("section", "north", %{"padding" => "none", "gap" => "large"}, [
        hero,
        split,
        group.("columns", "features", %{"columns" => "3"}, features),
        quotes,
        heading.("plans", "Choose your guide", "h2"),
        group.("columns", "prices", %{}, prices),
        group.("grid", "invite", %{}, [
          heading.("ready", "Ready for the coast?", "h3"),
          block.("button", "choose", %{})
        ])
      ])

    %{"version" => 2, "blocks" => [page]}
  end
end
