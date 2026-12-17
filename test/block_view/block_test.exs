defmodule BlockView.BlockTest do
  use ExUnit.Case, async: true
  import Phoenix.LiveViewTest
  alias BlockView.{Codec, Document, Editor, Operations, Registry}

  defmodule Card do
    use BlockView.Block
    @tags [{"One", "1"}, {"Two", "2"}]

    block "Card" do
      field(:body, :text)
      field("title", :string, label: "Card title")
      field(:cover, :image)
      field(:price, :number, min: 0, max: 100)
      field(:in_stock, :boolean)
      field(:tag, :select, options: @tags)
      setting(:size, :select, options: ~w(small large), default: "large")
    end
  end

  defmodule Custom do
    use BlockView.Block

    block "Custom" do
      field(:name, :string)
      field(:count, :number)
    end

    @impl true
    def validate(attrs) do
      with {:ok, values} <- super(attrs) do
        if values["count"] > 0 and values["name"] == "",
          do: {:error, %{"name" => "Add a name"}},
          else: {:ok, values}
      end
    end

    def input(%{field: %{key: "name"}} = assigns) do
      ~H"""
      <input id={@id} name={@name} value={@value} aria-label={@field.label} maxlength="32" />
      """
    end

    def input(assigns), do: super(assigns)
  end

  defmodule CustomEdit do
    use BlockView.Block

    block "Custom edit" do
      field(:body, :text)
    end

    def edit(assigns) do
      ~H"""
      <input id={@id} name="attrs[body]" aria-label="Override" value={@attrs["body"]} />
      """
    end
  end

  test "editing imported multiline string fields preserves line breaks" do
    block = %{
      "type" => "card",
      "id" => "card",
      "attrs" => %{Card.defaults() | "title" => "\nFirst\nSecond"}
    }

    html = render_component(&Card.render/1, id: "a", editor_id: "ed", block: block, editing: true)

    assert html
           |> LazyHTML.from_fragment()
           |> LazyHTML.query("textarea[name='attrs[title]']")
           |> LazyHTML.text() == "\nFirst\nSecond"
  end

  test "defaults and settings use the manual block contract" do
    assert Card.metadata() == %{label: "Card"}

    assert Card.defaults() == %{
             "body" => "",
             "title" => "",
             "cover" => "",
             "price" => 0,
             "in_stock" => false,
             "tag" => "1",
             "size" => "large"
           }

    assert Card.settings() == [
             %{key: "size", label: "Size", options: [{"small", "small"}, {"large", "large"}]}
           ]

    assert {:ok, registry} =
             Registry.new(%{"card" => Card, "manual" => BlockView.Test.SampleBlock})

    assert {:ok, doc} = Operations.apply(Document.empty(), {:insert, "card", nil}, registry)
    [block] = doc["blocks"]
    assert block["attrs"] == Card.defaults()

    assert {:ok, updated} =
             Operations.apply(
               doc,
               {:update, block["id"], %{"price" => "3.25", "in_stock" => "true"}},
               registry
             )

    assert hd(updated["blocks"])["attrs"] == %{
             Card.defaults()
             | "price" => 3.25,
               "in_stock" => true
           }

    assert {:ok, ^updated} = Codec.load(Jason.decode!(Jason.encode!(updated)), registry)

    assert {:error, {0, %{"size" => _}}} =
             Codec.load(put_in(doc, ["blocks", Access.at(0), "attrs", "size"], "bad"), registry)
  end

  test "rejects malformed maps and reports all invalid fields" do
    for attrs <- [
          nil,
          [],
          Map.delete(Card.defaults(), "cover"),
          Map.put(Card.defaults(), "unknown", true)
        ] do
      assert {:error, _} = Card.validate(attrs)
    end

    bad = %{
      "body" => <<255>>,
      "title" => 5,
      "cover" => "javascript:alert(1)",
      "price" => "5USD",
      "in_stock" => "yes",
      "tag" => "One",
      "size" => "XL"
    }

    assert {:error, errors} = Card.validate(bad)
    assert Map.keys(errors) == Map.keys(Card.defaults())

    for price <- ["", "1e999", "-1", 101, nil, %{}] do
      assert {:error, %{"price" => _}} = Card.validate(%{Card.defaults() | "price" => price})
    end

    for url <- ["https:///missing", "http://example.org", "data:text/html,hello", 0] do
      assert {:error, %{"cover" => _}} = Card.validate(%{Card.defaults() | "cover" => url})
    end
  end

  defp editor(module, patch) do
    {:ok, registry} = Registry.new(%{"example" => module})
    {:ok, doc} = Operations.apply(Document.empty(), {:insert, "example", nil}, registry)
    id = hd(doc["blocks"])["id"]
    {:ok, doc} = Operations.apply(doc, {:update, id, patch}, registry)
    %{Editor.new("sheet", doc, registry) | mode: :edit, selected_id: id, panel: :settings}
  end

  test "native controls have scoped labels, current values and separate settings" do
    state =
      editor(Card, %{
        "body" => "\n</textarea><script>1</script>",
        "title" => "\"<b>",
        "in_stock" => true,
        "price" => "7",
        "tag" => "2",
        "cover" => "https://example.org/p.png"
      })

    html = render_component(&BlockView.editor/1, editor: state)
    refute html =~ "<script>"
    dom = LazyHTML.from_fragment(html)
    fields = LazyHTML.query(dom, "form:has(textarea)")

    for {key, selector} <- [
          {"body", "textarea"},
          {"title", "input[type=text]"},
          {"cover", "input[type=url]"},
          {"price", "input[type=number][min='0'][max='100'][value='7']"},
          {"in_stock", "input[type=checkbox][checked]"},
          {"tag", "select"}
        ] do
      id = "sheet-field-#{key}-#{state.selected_id}"

      assert [^id] =
               fields
               |> LazyHTML.query("#{selector}[name='attrs[#{key}]']")
               |> LazyHTML.attribute("id")

      assert LazyHTML.query(fields, "label[for='#{id}']") |> LazyHTML.text() != ""
    end

    assert LazyHTML.query(fields, "textarea") |> LazyHTML.text() ==
             "\n</textarea><script>1</script>"

    assert LazyHTML.query(fields, "input[type=text]") |> LazyHTML.attribute("value") == ["\"<b>"]

    assert LazyHTML.query(fields, "input[name='attrs[in_stock]']") |> LazyHTML.attribute("value") ==
             ["false", "true"]

    assert LazyHTML.query(fields, "option[selected]") |> LazyHTML.attribute("value") == ["2"]

    assert LazyHTML.query(
             dom,
             "form:not(:has(textarea)) select[name='attrs[size]'] option[selected]"
           )
           |> LazyHTML.attribute("value") == ["large"]

    preview =
      render_component(&BlockView.render/1,
        id: "preview",
        registry: state.registry,
        document: state.document
      )

    assert preview =~ "Two"
    assert preview =~ "&lt;script&gt;"
    assert preview =~ ~s(src="https://example.org/p.png")
    refute preview =~ "<form"
    refute preview =~ "<input"
  end

  test "custom validation and controls can delegate back to generated code" do
    assert {:error, %{"name" => "Add a name"}} = Custom.validate(%{"name" => "", "count" => "1"})
    assert {:error, %{"count" => _}} = Custom.validate(%{"name" => "", "count" => "bad"})
    assert {:ok, %{"count" => 1}} = Custom.validate(%{"name" => "A", "count" => "1"})
    html = render_component(&BlockView.editor/1, editor: editor(Custom, %{"name" => "A"}))
    assert html =~ ~s(maxlength="32")
    assert html =~ ~s(type="number")
    assert html =~ ~s(name="attrs[name]")
    html = render_component(&BlockView.editor/1, editor: editor(CustomEdit, %{}))
    assert html =~ ~s(aria-label="Override")
    refute html =~ "<textarea"
  end

  test "a DSL module must declare exactly one labeled block" do
    for {body, message} <- [
          {"", ~r/requires a block/},
          {~s(block " " do field :a, :text end), ~r/block label/},
          {~s(block "One" do field :a, :text end; block "Two" do field :b, :text end),
           ~r/only one block/}
        ] do
      assert_raise ArgumentError, message, fn ->
        Code.compile_string("""
        defmodule InvalidBlockModule do
          use BlockView.Block
          #{body}
        end
        """)
      end
    end
  end

  test "bad declarations fail while compiling the host module" do
    for {body, message} <- [
          {~s(field :body, :html), ~r/unknown type/},
          {~s(field "a[b]", :text), ~r/invalid block key/},
          {~s(field :a, :text; setting "a", options: ["A"]), ~r/duplicate block key/},
          {~s(field :a, :text, label: ""), ~r/label/},
          {~s(field :a, :text, defalt: ""), ~r/options/},
          {~s(field :a, :select, options: []), ~r/nonempty/},
          {~s(setting :a, options: ["x", {"Other", "x"}]), ~r/unique/},
          {~s(setting :a, :boolean, default: true), ~r/settings must be selects/},
          {~s(setting :a, options: ["x"], default: "X"), ~r/invalid select default/},
          {~s(field :a, :boolean, default: "true"), ~r/invalid boolean default/},
          {~s(field :a, :image, default: "http://example.org"), ~r/invalid image default/},
          {~s(field :a, :number, min: 2, max: 1), ~r/bounds/},
          {~s(field :a, :number, min: 1), ~r/invalid number default/},
          {~s(unknown :a), ~r/expected a field or setting/}
        ] do
      assert_raise ArgumentError, message, fn ->
        Code.compile_string("""
        defmodule InvalidBlockDeclaration do
          use BlockView.Block
          block "Example" do
            #{body}
          end
        end
        """)
      end
    end
  end
end
