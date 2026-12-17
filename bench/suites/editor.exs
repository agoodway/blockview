defmodule BlockView.Bench.Suites.Editor do
  @moduledoc false

  alias BlockView.{Editor, Writing}
  alias BlockView.Bench.{Fixtures, Runner}

  def run(config) do
    inputs =
      for size <- config.sizes, into: %{} do
        v1 = Fixtures.flat_text_v1(size)
        v2 = Fixtures.nested_v2(size)
        clip = Fixtures.paste_fragment(5, v2.registry)

        v1_editor = Fixtures.editor(v1.document, v1.registry, selected_id: v1.last_id)

        v2_editor =
          Fixtures.editor(v2.document, v2.registry,
            selected_id: v2.last_text_id,
            clipboard: clip,
            history_depth: 5
          )

        {"#{size} blocks",
         %{
           v1: v1,
           v2: v2,
           v1_editor: v1_editor,
           v2_editor: v2_editor,
           clip: clip
         }}
      end

    jobs = %{
      "update typing (v1 last)" => fn %{v1: v1, v1_editor: ed} ->
        Fixtures.dispatch(ed, "update", %{
          "id" => v1.last_id,
          "attrs" => %{"content" => "Typed edit"}
        })
      end,
      "update typing (v2 last)" => fn %{v2: v2, v2_editor: ed} ->
        Fixtures.dispatch(ed, "update", %{
          "id" => v2.last_text_id,
          "attrs" => %{"content" => "Typed nested edit"}
        })
      end,
      "insert after (v2 last)" => fn %{v2: v2, v2_editor: ed} ->
        Fixtures.dispatch(ed, "insert", %{"type" => "text", "after_id" => v2.last_text_id})
      end,
      "navigate up (v2 last)" => fn %{v2: v2, v2_editor: ed} ->
        Fixtures.dispatch(ed, "navigate", %{"id" => v2.last_text_id, "direction" => "up"})
      end,
      "transform text->heading (v2)" => fn %{v2: v2, v2_editor: ed} ->
        Fixtures.dispatch(ed, "transform", %{
          "id" => v2.last_text_id,
          "type" => "heading",
          "attrs" => %{"level" => "h2"}
        })
      end,
      "paste 5 blocks (v2)" => fn %{v2: v2, v2_editor: ed, clip: clip} ->
        Fixtures.dispatch(ed, "paste", %{"data" => clip, "after_id" => v2.last_text_id})
      end,
      "undo (v2)" => fn %{v2_editor: ed} ->
        Fixtures.dispatch(ed, "undo", %{})
      end,
      "Writing.catalog (v2 nested)" => fn %{v2_editor: ed} ->
        Writing.catalog(ed)
      end,
      "Editor.dirty? (v2)" => fn %{v2_editor: ed} ->
        Editor.dirty?(ed)
      end
    }

    Runner.run_suite("editor", jobs, inputs, config)
  end
end
