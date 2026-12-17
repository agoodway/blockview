defmodule BlockView.Collections.InteractiveTest do
  use ExUnit.Case, async: true
  import Phoenix.LiveViewTest
  alias BlockView.{Codec, Document, Editor, Operations, Registry}
  alias BlockView.Collections.Interactive
  alias Interactive.{Accordion, Embed, Form, Tabs}

  defmodule Widget do
    use Phoenix.LiveComponent
    def render(assigns), do: ~H"<div id={@id}>Widget</div>"
  end

  defmodule Widgets do
    use Embed, components: %{"vote" => Widget, "invalid" => String}
  end

  test "editing preserves a leading blank line" do
    attrs = put_in(Accordion.defaults(), ["items", Access.at(0), "body"], "\nDetails")

    html =
      render_component(&Accordion.render/1,
        id: "a",
        block: block("accordion", attrs),
        editing: true
      )

    assert html
           |> LazyHTML.from_fragment()
           |> LazyHTML.query("textarea")
           |> Enum.at(0)
           |> LazyHTML.text() == "\nDetails"
  end

  test "the optional catalog supports insertion and flat JSON round trips" do
    assert Enum.sort(Map.keys(Interactive.blocks())) == ~w(accordion form live_component tabs)
    assert Map.take(BlockView.builtins(), Map.keys(Interactive.blocks())) == %{}
    assert {:ok, registry} = Registry.new(Interactive.blocks())

    document =
      Enum.reduce(Map.keys(registry), Document.empty(), fn type, doc ->
        assert {:ok, updated} = Operations.apply(doc, {:insert, type, nil}, registry)
        updated
      end)

    assert {:ok, ^document} =
             document |> Jason.encode!() |> Jason.decode!() |> Codec.load(registry)

    for block <- document["blocks"] do
      assert {:error, _} =
               Operations.apply(
                 document,
                 {:update, block["id"], %{"event" => "block_view:delete"}},
                 registry
               )

      html =
        render_component(&BlockView.Renderer.block/1,
          editor_id: "author",
          block: block,
          registry: registry,
          editing: true
        )

      assert html =~ "attrs["
      refute html =~ ~r/<form|phx-submit|phx-click/
    end
  end

  test "panel changes preserve order, allow resizing and reject malformed or oversized data" do
    [one, two] = Tabs.defaults()["items"]
    fields = %{"1" => two, "2" => one, "count" => "3"}

    assert {:ok, %{"items" => [^two, ^one, third]}} =
             Tabs.validate(%{Tabs.defaults() | "items" => fields})

    assert third["title"] == "Section 3"

    assert {:ok, %{"items" => [^two]}} =
             Accordion.validate(%{Accordion.defaults() | "items" => %{fields | "count" => "1"}})

    for items <- [
          [],
          [one],
          [one, nil],
          List.duplicate(one, 13),
          [one, Map.put(two, "html", "x")],
          [one, %{two | "title" => " "}],
          [one, %{two | "body" => %{}}],
          [one, %{two | "body" => String.duplicate("a", 16001)}],
          %{fields | "count" => "1"},
          Map.delete(fields, "1"),
          %{fields | "count" => "13"}
        ] do
      assert {:error, %{"items" => _}} = Tabs.validate(%{Tabs.defaults() | "items" => items})
    end

    assert {:error, %{"label" => _}} = Accordion.validate(%{Accordion.defaults() | "label" => ""})
  end

  test "read-only text is escaped, native disclosures have summaries and tabs label their panels" do
    item = %{"title" => "<b>Where?</b>", "body" => "<script>bad()</script>"}
    attrs = %{"label" => "FAQ", "items" => [item, item]}
    html = display("accordion", attrs)
    assert html =~ "<details"
    assert html =~ "<summary>&lt;b&gt;Where?&lt;/b&gt;</summary>"
    assert html =~ "&lt;script&gt;"
    html = display("tabs", attrs)
    refute html =~ "<script>"
    doc = LazyHTML.from_fragment(html)
    assert [a, b] = attr(doc, "[role=tab]", "id")
    assert [^a, ^b] = attr(doc, "[role=tabpanel]", "aria-labelledby")
    assert [p, q] = attr(doc, "[role=tab]", "aria-controls")
    assert [^p, ^q] = attr(doc, "[role=tabpanel]", "id")
    assert [^q] = attr(doc, "[role=tabpanel][hidden]", "id")
    assert ["true", "false"] = attr(doc, "[role=tab]", "aria-selected")
  end

  test "response validation uses the authorized block and scope, ignoring client configuration" do
    for {key, value} <- [{"kind", "password"}, {"prompt", ""}, {"submit", nil}] do
      assert {:error, %{^key => _}} = Form.validate(Map.put(Form.defaults(), key, value))
    end

    attrs = %{Form.defaults() | "prompt" => "<b>Email</b>", "kind" => "email"}
    html = display("form", attrs)
    assert html =~ "&lt;b&gt;Email&lt;/b&gt;"
    assert html =~ ~s(phx-submit="block_view_response")
    refute html =~ "block_view:"
    block = block("form", attrs)

    params = %{
      "scope" => "doc",
      "block_id" => "a",
      "answer" => " user@example.org ",
      "kind" => "text"
    }

    assert {:ok, "user@example.org"} = Form.response("doc", block, params)

    for answer <- [
          nil,
          %{},
          <<255>>,
          "",
          "  ",
          "no address",
          "a@@b",
          String.duplicate("a", 254) <> "@b"
        ] do
      assert {:error, _} = Form.response("doc", block, %{params | "answer" => answer})
    end

    assert {:error, _} = Form.response("elsewhere", block, params)
    assert {:error, _} = Form.response("doc", block, %{params | "block_id" => "b"})
    assert {:error, _} = Form.response("doc", %{block | "type" => "tabs"}, params)
    editor = Editor.new("doc", Document.empty(), Interactive.blocks())

    assert ^editor =
             Editor.handle(editor, "block_view_response", Map.put(params, "editor_id", "doc"))
  end

  test "embed resolution fails closed at load and display, including for actual module names" do
    registry = Map.put(Interactive.blocks(), "live_component", Widgets)
    assert {:ok, _} = Registry.new(registry)
    assert {:ok, _} = Widgets.validate(%{"component" => "vote"})
    assert {:error, _} = Embed.validate(%{"component" => "vote"})
    assert {:error, _} = Widgets.validate(%{"component" => "vote", "id" => "spoof"})

    for key <- [Atom.to_string(Widget), "invalid", "other", %{}, nil] do
      attrs = %{"component" => key}

      assert {:error, _} =
               Codec.load(
                 %{"version" => 1, "blocks" => [block("live_component", attrs)]},
                 registry
               )

      assert display("live_component", attrs, registry) =~ "Unavailable component"
    end
  end

  defp attr(doc, selector, name), do: doc |> LazyHTML.query(selector) |> LazyHTML.attribute(name)

  defp block(type, attrs), do: %{"id" => "a", "type" => type, "attrs" => attrs}

  defp display(type, attrs, registry \\ Interactive.blocks()) do
    render_component(&BlockView.render/1,
      id: "doc",
      registry: registry,
      document: %{"version" => 1, "blocks" => [block(type, attrs)]}
    )
  end
end
