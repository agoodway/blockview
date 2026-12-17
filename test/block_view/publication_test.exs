defmodule BlockView.PublicationTest do
  use ExUnit.Case, async: true
  import Phoenix.LiveViewTest
  alias BlockView.Publication

  defmodule Figure do
    use Phoenix.Component

    def render(
          %{
            editing: false,
            editor_id: id,
            registry: registry,
            publication: %{editor_id: id, registry: registry}
          } = assigns
        ) do
      ~H"""
      <figure id={@id}>{@block["attrs"]["caption"]}</figure>
      """
    end
  end

  defmodule Section do
    use Phoenix.Component

    def render(assigns) do
      ~H"""
      <section id={@id}>
        <Publication.children publication={@publication} block={@block} name="footer" />
        <Publication.children publication={@publication} block={@block} name="content" />
      </section>
      """
    end
  end

  defmodule Broken do
    def render(_), do: raise("Host error")
  end

  defp registry, do: Map.merge(BlockView.builtins(), BlockView.Layouts.blocks())

  defp reader(block, options \\ []) do
    args = [
      id: "news",
      registry: registry(),
      document: %{"version" => 2, "blocks" => [block]},
      renderers: %{"image" => Figure, "section" => Section}
    ]

    render_component(&BlockView.render/1, Keyword.merge(args, options))
  end

  defp image(id),
    do: %{
      "id" => id,
      "type" => "image",
      "attrs" => %{BlockView.Blocks.Image.defaults() | "caption" => "<coast>"}
    }

  defp section(id, slots),
    do: %{
      "id" => id,
      "type" => "section",
      "attrs" => BlockView.Layouts.Section.defaults(),
      "slots" => slots
    }

  test "only registered types reach overrides and HEEx escapes caption text" do
    html = reader(image("photo"))

    assert html =~ ~s(id="news-content-photo")
    assert html =~ "&lt;coast&gt;"
    refute html =~ "<coast>"

    missing = %{image("photo") | "type" => "missing"}
    html = reader(missing)

    assert_raise ArgumentError, ~r/missing/, fn ->
      reader(missing, renderers: %{"missing" => Figure})
    end

    assert html =~ "Unavailable block"
    refute html =~ "<figure"
  end

  test "errors from configured renderers propagate" do
    assert_raise RuntimeError, "Host error", fn ->
      reader(image("photo"), renderers: %{"image" => Broken})
    end
  end

  test "only top-level margin rows have package wrappers, with one neutral wrapper for requested classes elsewhere" do
    for mode <- [:margin, :classic, :headless],
        top <- [true, false],
        class <- [nil, "  ", "hero md:text-3xl"] do
      photo = image("photo")
      block = if top, do: photo, else: section("parent", %{"content" => [photo]})

      tree =
        reader(block,
          margin: mode == :margin,
          headless: mode == :headless,
          classes: %{"image" => class || ""}
        )
        |> LazyHTML.from_fragment()

      parent =
        if top,
          do: if(mode == :margin, do: "#news > .bv-list", else: "#news"),
          else: "#news-content-parent"

      wrapped = top and mode == :margin
      extra = if class == "hero md:text-3xl", do: [class], else: []
      classes = if wrapped, do: [Enum.join(["bv-block" | extra], " ")], else: extra
      assert LazyHTML.query(tree, parent <> " > div") |> LazyHTML.attribute("class") == classes

      path =
        cond do
          wrapped -> " > [data-block-id=photo][data-block-type=image] > .bv-content"
          extra != [] -> " > .hero"
          true -> ""
        end

      assert LazyHTML.query(tree, parent <> path <> " > figure#news-content-photo")
             |> LazyHTML.text() == "<coast>"
    end
  end

  test "a custom container orders slots, recursing with the same context and honoring sibling order" do
    inner = section("inner", %{"content" => [image("a"), image("b")]})
    outer = section("outer", %{"content" => [inner], "footer" => [image("c")]})
    tree = reader(outer, classes: %{"image" => "hero"}) |> LazyHTML.from_fragment()

    assert LazyHTML.attribute(LazyHTML.query(tree, "section > .hero > figure"), "id") ==
             ~w(news-content-c news-content-a news-content-b)
  end

  test "an absent declared slot is empty, while an undeclared slot raises" do
    context =
      BlockView.PublicationTheme.resolve!(%{}, registry())
      |> Map.merge(%{registry: registry(), editor_id: "news"})

    args = [publication: context, block: section("parent", %{})]

    assert render_component(&Publication.children/1, [name: "footer"] ++ args) |> String.trim() ==
             ""

    assert_raise ArgumentError, ~r/aside/, fn ->
      render_component(&Publication.children/1, [name: "aside"] ++ args)
    end
  end
end
