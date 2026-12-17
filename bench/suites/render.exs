defmodule BlockView.Bench.Suites.Render do
  @moduledoc false

  alias BlockView.Editor
  alias BlockView.Bench.{Fixtures, Runner}

  def run(config) do
    inputs =
      for size <- config.sizes, into: %{} do
        v1 = Fixtures.flat_text_v1(size)
        v2 = Fixtures.nested_v2(size)

        v1_editor = Fixtures.editor(v1.document, v1.registry, selected_id: v1.last_id)
        v2_editor = Fixtures.editor(v2.document, v2.registry, selected_id: v2.last_text_id)
        v2_view_editor = Editor.new("bench-view", v2.document, v2.registry)

        {"#{size} blocks",
         %{
           v1: v1,
           v2: v2,
           v1_editor: v1_editor,
           v2_editor: v2_editor,
           v2_view_editor: v2_view_editor
         }}
      end

    jobs = %{
      "editor Open Margin (v1)" => fn %{v1_editor: ed} ->
        Fixtures.render_editor_html(ed, margin: true)
      end,
      "editor Classic (v1)" => fn %{v1_editor: ed} ->
        Fixtures.render_editor_html(ed, margin: false)
      end,
      "editor Open Margin (v2)" => fn %{v2_editor: ed} ->
        Fixtures.render_editor_html(ed, margin: true)
      end,
      "editor View mode (v2)" => fn %{v2_view_editor: ed} ->
        Fixtures.render_editor_html(ed, margin: true)
      end,
      "reader Open Margin (v1)" => fn %{v1: v1} ->
        Fixtures.render_reader_html(v1.document, v1.registry, margin: true)
      end,
      "reader Open Margin (v2)" => fn %{v2: v2} ->
        Fixtures.render_reader_html(v2.document, v2.registry, margin: true)
      end,
      "reader Headless (v2)" => fn %{v2: v2} ->
        Fixtures.render_reader_html(v2.document, v2.registry, headless: true)
      end
    }

    Runner.run_suite("render", jobs, inputs, config)
  end
end
