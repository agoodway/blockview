defmodule BlockView.CustomFieldTest do
  use ExUnit.Case, async: true
  import Phoenix.LiveViewTest
  alias BlockView.{Document, Editor, Operations, Registry}

  defmodule Color do
    use Phoenix.Component
    @behaviour BlockView.Field

    @impl true
    def normalize("improper"), do: {:ok, [1 | 2]}
    def normalize("broken"), do: {:ok, %{"nested" => [:atom]}}

    def normalize(value) do
      if is_binary(value) and Regex.match?(~r/\A#[a-fA-F0-9]{6}\z/, value),
        do: {:ok, String.downcase(value)},
        else: {:error, "Invalid color"}
    end

    @impl true
    def input(assigns) do
      ~H"""
      <input type="color" id={@id} name={@name} value={@value} />
      """
    end

    @impl true
    def display(assigns) do
      ~H"""
      <code id={@id} title={@field.label}>{@value}</code>
      """
    end
  end

  defmodule Card do
    use BlockView.Block

    block "Card" do
      field(:accent, {:custom, Color}, default: "#225588")
    end

    def input(assigns), do: super(assigns)
  end

  test "normalization enforces JSON values and returns field errors" do
    assert {:ok, %{"accent" => "#abcdef"}} = Card.validate(%{"accent" => "#ABCDEF"})
    assert {:error, %{"accent" => "Invalid color"}} = Card.validate(%{"accent" => "red"})
    assert {:error, %{"accent" => _}} = Card.validate(%{"accent" => "improper"})
    assert {:error, %{"accent" => _}} = Card.validate(%{"accent" => "broken"})
  end

  test "declarations require complete modules and explicit canonical defaults" do
    for {module, opts} <- [
          {String, [default: ""]},
          {Color, []},
          {Color, [default: "#ABCDEF"]},
          {Color, [default: "broken"]}
        ] do
      assert_raise ArgumentError, ~r/accent/, fn ->
        Code.compile_string("""
        defmodule InvalidCustomField do
          use BlockView.Block
          block "Card" do
            field(:accent, {:custom, #{inspect(module)}}, #{inspect(opts)})
          end
        end
        """)
      end
    end
  end

  test "display IDs stay distinct from block wrappers with field-like suffixes" do
    {:ok, registry} = Registry.new(%{"card" => Card})

    blocks =
      for id <- ["card", "card-accent"],
          do: %{"id" => id, "type" => "card", "attrs" => Card.defaults()}

    doc = Map.put(Document.empty(), "blocks", blocks)
    html = render_component(&BlockView.render/1, id: "preview", registry: registry, document: doc)
    dom = LazyHTML.from_fragment(html)
    ids = dom |> LazyHTML.query("[id]") |> LazyHTML.attribute("id")
    assert ids == Enum.uniq(ids)

    assert dom |> LazyHTML.query("code") |> LazyHTML.attribute("id") == [
             "preview-display-accent-card",
             "preview-display-accent-card-accent"
           ]
  end

  test "scoped controls and undo isolate editors sharing a block ID" do
    {:ok, registry} = Registry.new(%{"card" => Card})
    {:ok, doc} = Operations.apply(Document.empty(), {:insert, "card", nil}, registry)
    [%{"id" => id}] = doc["blocks"]

    [left, right] =
      for scope <- ~w(left right) do
        editor = %{Editor.new(scope, doc, registry) | mode: :edit, selected_id: id}
        html = render_component(&BlockView.editor/1, editor: editor)
        target = "#{scope}-field-accent-#{id}"
        assert html =~ ~s(for="#{target}")
        assert html =~ ~s(id="#{target}")
        assert html =~ ~s(name="attrs[accent]")
        editor
      end

    update = %{"editor_id" => "left", "id" => id, "attrs" => %{"accent" => "#ABCDEF"}}
    assert ^right = Editor.handle(right, "block_view:update", update)
    changed = Editor.handle(left, "block_view:update", update)

    html =
      render_component(&BlockView.render/1,
        id: "preview",
        registry: registry,
        document: changed.document
      )

    assert html =~ ~s(title="Accent">#abcdef</code>)
    invalid = put_in(update, ["attrs", "accent"], "red")
    rejected = Editor.handle(changed, "block_view:update", invalid)
    assert rejected.document == changed.document
    assert rejected.errors["accent"] == "Invalid color"
    assert Editor.handle(rejected, "block_view:undo", %{"editor_id" => "left"}).document == doc
  end
end
