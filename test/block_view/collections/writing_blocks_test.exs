defmodule BlockView.Collections.WritingBlocksTest do
  use ExUnit.Case, async: true
  import Phoenix.LiveViewTest
  alias BlockView.{Codec, Document, Operations, Registry}
  alias BlockView.Collections.{Marketing, Writing}

  @blocks Map.merge(Writing.blocks(), Marketing.blocks())

  test "each collection works independently and leaves the standard catalog alone" do
    assert Enum.sort(Map.keys(Writing.blocks())) == ~w(callout checklist code list quote)
    assert Enum.sort(Map.keys(Marketing.blocks())) == ~w(button hero pricing testimonial)

    for blocks <- [Writing.blocks(), Marketing.blocks()] do
      assert {:ok, ^blocks} = Registry.new(blocks)
      assert Map.take(BlockView.builtins(), Map.keys(blocks)) == %{}
    end
  end

  test "insert every block, change every setting and round-trip a flat document" do
    document =
      Enum.reduce(@blocks, Document.empty(), fn {type, module}, doc ->
        {:ok, doc} = Operations.apply(doc, {:insert, type, nil}, @blocks)
        %{"id" => id, "attrs" => defaults} = List.last(doc["blocks"])
        assert defaults == module.defaults()
        assert module.settings() != []

        Enum.reduce(module.settings(), doc, fn %{key: key, options: options}, doc ->
          assert Enum.any?(options, fn {_, value} -> value == defaults[key] end)

          assert {:error, %{^key => _}} =
                   Operations.apply(doc, {:update, id, %{key => "invalid"}}, @blocks)

          Enum.reduce(options, doc, fn {_, value}, doc ->
            {:ok, updated} = Operations.apply(doc, {:update, id, %{key => value}}, @blocks)
            assert List.last(updated["blocks"])["attrs"][key] == value
            updated
          end)
        end)
      end)

    assert document["version"] == 1
    assert {:ok, ^document} = Codec.load(Jason.decode!(Jason.encode!(document)), @blocks)

    html =
      render_component(&BlockView.render/1, id: "preview", document: document, registry: @blocks)

    refute html =~ ~r/<(input|textarea|form|select|button)\b|phx-/
  end

  test "reject missing, unexpected and malformed values, including invalid UTF-8" do
    for {_, module} <- @blocks do
      attrs = module.defaults()
      assert {:error, _} = module.validate(nil)
      assert {:error, _} = module.validate(Map.put(attrs, "extra", ""))

      for key <- Map.keys(attrs) do
        assert {:error, _} = module.validate(Map.delete(attrs, key))

        for bad <- [nil, 32, <<255>>, "bad\0text", String.duplicate("a", 10_001)] do
          assert {:error, %{^key => _}} = module.validate(Map.put(attrs, key, bad))
        end
      end
    end
  end

  test "quote, testimonial and callout use escaped text and visible attribution or tone" do
    for {type, fields} <- [
          {"quote", %{"attribution" => "Writer"}},
          {"testimonial", %{"name" => "Writer", "role" => "Designer"}}
        ] do
      html =
        display(type, Map.merge(fields, %{"content" => "<script>\nLine", "alignment" => "right"}))

      assert html =~ ~s(data-alignment="right")
      assert html =~ "<blockquote>&lt;script&gt;\nLine</blockquote>"
      assert html =~ "Writer"
      if type == "testimonial", do: assert(html =~ "Designer")
    end

    refute display("quote", %{}) =~ "figcaption"

    assert display("callout", %{"tone" => "warning", "content" => "<em>"}) =~
             "<strong>Warning</strong>"

    assert display("callout", %{"content" => "<em>"}) =~ "&lt;em&gt;"
  end

  test "code preserves whitespace and keeps source inert" do
    html =
      display("code", %{
        "language" => "html",
        "wrap" => "on",
        "content" => "\n  </code><script>\n"
      })

    assert html =~ "<code>\n  &lt;/code&gt;&lt;script&gt;\n</code>"
    assert html =~ "HTML"
    assert html =~ ~s(data-wrap="on")
    assert display("code", %{}) =~ ~s(tabindex="0")
  end

  test "lists and features omit blank lines and escape individual items" do
    lines = "One\r\n  \n<two>\r"
    assert display("list", %{"items" => lines}) =~ "<ul"

    for html <- [
          display("list", %{"items" => lines, "style" => "numbered"}),
          display("pricing", %{"features" => lines})
        ] do
      assert html =~ "<li>One</li>"
      assert html =~ "<li>&lt;two&gt;</li>"
      assert length(Regex.scan(~r/<li>/, html)) == 2
    end

    assert display("list", %{"style" => "numbered"}) =~ "<ol"
  end

  test "checklist form indices sort numerically and normalize to JSON booleans" do
    rows =
      for i <- 0..10,
          into: %{},
          do: {to_string(i), %{"text" => "Task #{i}", "done" => to_string(i == 2)}}

    assert {:ok, %{"items" => tasks}} =
             Writing.Checklist.validate(%{"items" => rows, "completed" => "keep"})

    assert Enum.at(tasks, 2) == %{"text" => "Task 2", "done" => true}
    assert List.last(tasks)["text"] == "Task 10"
    attrs = %{"items" => tasks, "completed" => "keep"}
    assert {:ok, ^attrs} = Writing.Checklist.validate(attrs)
    html = display("checklist", attrs)
    assert html =~ "Done"
    assert html =~ "To do"
    refute html =~ "<input"
  end

  test "checklist rejects holes, bad actions, malformed or oversized tasks" do
    task = %{"text" => "Test", "done" => false}
    row = %{"text" => "Test", "done" => "false"}

    for items <- [
          %{"1" => row},
          %{"0" => row, "remove" => "1"},
          %{"0" => %{row | "done" => "yes"}},
          %{"add" => "true", "remove" => "0"},
          [row],
          [Map.put(task, "extra", true)],
          [%{task | "text" => 1}],
          List.duplicate(task, 101)
        ] do
      assert {:error, %{"items" => _}} =
               Writing.Checklist.validate(%{"items" => items, "completed" => "strike"})
    end
  end

  test "only labeled HTTPS links are active in hero, button and pricing" do
    for type <- ~w(hero button pricing) do
      module = @blocks[type]

      for url <- [
            "javascript:alert(1)",
            "data:text/html,x",
            "//example.org",
            "http://example.org",
            "https:///x",
            "https://user@example.org",
            "https://bad host",
            "https://example.org:99999"
          ] do
        assert {:error, %{"url" => _}} = module.validate(%{module.defaults() | "url" => url})
      end

      link = %{"url" => "https://example.org/?a=1&b=2", "label" => "<Join>"}
      html = display(type, link)
      assert html =~ ~s(href="https://example.org/?a=1&amp;b=2")
      assert html =~ "&lt;Join&gt;"
      refute display(type, %{link | "url" => ""}) =~ "href"
      refute display(type, %{link | "label" => "  "}) =~ "href"
    end

    assert display("hero", %{"level" => "h1", "title" => "Event"}) =~ "<h1"
    assert display("pricing", %{"style" => "featured", "price" => "$5"}) =~ "Featured"
  end

  defp display(type, patch) do
    module = @blocks[type]
    attrs = Map.merge(module.defaults(), patch)
    assert {:ok, ^attrs} = module.validate(attrs)
    block = %{"id" => "one", "type" => type, "attrs" => attrs}

    render_component(&BlockView.render/1,
      id: "doc",
      document: %{"version" => 1, "blocks" => [block]},
      registry: @blocks
    )
  end
end
