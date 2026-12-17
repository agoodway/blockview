defmodule BlockView.Bench.Fixtures do
  @moduledoc """
  Deterministic, pre-validated fixtures for BlockView benchmarks and profiling.
  """

  use Phoenix.Component

  alias BlockView.{Codec, Collections, Document, Editor, Layouts, Registry, Writing}

  @doc "Minimal built-in catalog (text, heading, image, divider)."
  def builtins_registry do
    {:ok, registry} = Registry.new(BlockView.builtins())
    registry
  end

  @doc "Full catalog combining built-ins, writing, layouts and all optional collections."
  def full_registry do
    catalog =
      BlockView.builtins()
      |> Map.merge(Writing.blocks())
      |> Map.merge(Layouts.blocks())
      |> Map.merge(Collections.Writing.blocks())
      |> Map.merge(Collections.Marketing.blocks())
      |> Map.merge(Collections.Media.blocks())
      |> Map.merge(Collections.Interactive.blocks())

    {:ok, registry} = Registry.new(catalog)
    registry
  end

  @doc "Flat v1 document of plain text blocks, matching scripts/measure.exs."
  def flat_text_v1(size) when is_integer(size) and size > 0 do
    registry = builtins_registry()

    blocks =
      for i <- 1..size do
        %{
          "id" => "p#{i}",
          "type" => "text",
          "attrs" => %{"content" => "Paragraph #{i} — steady tide along the harbor wall."}
        }
      end

    raw = %{"version" => 1, "blocks" => blocks}
    {:ok, document} = Codec.load(raw, registry)

    %{
      document: document,
      raw: raw,
      registry: registry,
      size: size,
      first_id: "p1",
      mid_id: "p#{div(size, 2)}",
      last_id: "p#{size}",
      ids: Enum.map(blocks, & &1["id"])
    }
  end

  @doc "Flat v1 document mixing text, heading, image and divider blocks."
  def flat_mixed_v1(size) when is_integer(size) and size > 0 do
    registry = builtins_registry()

    blocks =
      for i <- 1..size do
        id = "b#{i}"

        case rem(i, 10) do
          1 ->
            %{
              "id" => id,
              "type" => "heading",
              "attrs" => %{
                "content" => "Section #{div(i, 10) + 1}",
                "level" => "h2",
                "alignment" => "left"
              }
            }

          5 ->
            %{
              "id" => id,
              "type" => "image",
              "attrs" => %{
                "url" => "https://example.com/images/photo-#{i}.jpg",
                "alt" => "Harbor view #{i}",
                "caption" => "Figure #{i}",
                "size" => "medium",
                "alignment" => "center"
              }
            }

          0 ->
            %{
              "id" => id,
              "type" => "divider",
              "attrs" => %{
                "style" => "solid",
                "spacing" => "medium",
                "thickness" => "medium",
                "width" => "wide"
              }
            }

          _ ->
            %{
              "id" => id,
              "type" => "text",
              "attrs" => %{
                "content" => "Body paragraph #{i} with enough words for realistic sizing."
              }
            }
        end
      end

    raw = %{"version" => 1, "blocks" => blocks}
    {:ok, document} = Codec.load(raw, registry)

    %{
      document: document,
      raw: raw,
      registry: registry,
      size: size,
      first_id: "b1",
      mid_id: "b#{div(size, 2)}",
      last_id: "b#{size}",
      ids: Enum.map(blocks, & &1["id"])
    }
  end

  @doc """
  Nested v2 document using layouts, rich-text writing blocks and optional collections.
  Produces approximately `target_blocks` total nodes across 4 nesting levels.
  """
  def nested_v2(target_blocks) when is_integer(target_blocks) and target_blocks >= 20 do
    registry = full_registry()
    # Each section holds: 1 section + 1 container + 1 columns + 2 columns + 1 footer divider
    # plus leaves split evenly across the two columns (min 2 per column).
    sections = max(1, div(target_blocks, 20))
    overhead_per_section = 6
    leaves_total = max(sections * 4, target_blocks - sections * overhead_per_section)
    leaves_per_section = max(4, div(leaves_total, sections))
    left_count = div(leaves_per_section, 2)
    right_count = leaves_per_section - left_count

    blocks =
      for s <- 1..sections do
        left_leaves =
          for i <- 1..left_count do
            nested_leaf("s#{s}_l#{i}", (s - 1) * leaves_per_section + i)
          end

        right_leaves =
          for i <- 1..right_count do
            nested_leaf("s#{s}_r#{i}", (s - 1) * leaves_per_section + left_count + i)
          end

        %{
          "id" => "sec_#{s}",
          "type" => "section",
          "attrs" => %{"padding" => "medium", "gap" => "medium"},
          "slots" => %{
            "content" => [
              %{
                "id" => "ctr_#{s}",
                "type" => "container",
                "attrs" => %{"width" => "standard", "gap" => "medium"},
                "slots" => %{
                  "content" => [
                    %{
                      "id" => "cols_#{s}",
                      "type" => "columns",
                      "attrs" => %{"columns" => "2", "gap" => "medium", "narrow" => "1"},
                      "slots" => %{
                        "columns" => [
                          %{
                            "id" => "col_#{s}_1",
                            "type" => "column",
                            "attrs" => %{"gap" => "medium", "align" => "start"},
                            "slots" => %{"content" => left_leaves}
                          },
                          %{
                            "id" => "col_#{s}_2",
                            "type" => "column",
                            "attrs" => %{"gap" => "medium", "align" => "start"},
                            "slots" => %{"content" => right_leaves}
                          }
                        ]
                      }
                    }
                  ]
                }
              }
            ],
            "footer" => [
              %{
                "id" => "ftr_#{s}",
                "type" => "divider",
                "attrs" => %{
                  "style" => "solid",
                  "spacing" => "small",
                  "thickness" => "small",
                  "width" => "wide"
                }
              }
            ]
          }
        }
      end

    raw = %{"version" => 2, "blocks" => blocks}
    {:ok, document} = Codec.load(raw, registry)
    entries = Document.entries(document)
    all_ids = Enum.map(entries, & &1.block["id"])
    last_text = Enum.reverse(entries) |> Enum.find(&(&1.block["type"] == "text"))
    mid_text = Enum.at(entries, div(length(entries), 2))

    last_col_leaves =
      document
      |> Document.find("col_#{sections}_2")
      |> get_in(["slots", "content"])

    %{
      document: document,
      raw: raw,
      registry: registry,
      target_blocks: target_blocks,
      total_blocks: length(entries),
      all_ids: all_ids,
      root_ids: Enum.map(blocks, & &1["id"]),
      first_section_id: "sec_1",
      last_section_id: "sec_#{sections}",
      first_column_id: "col_1_1",
      last_column_id: "col_#{sections}_2",
      last_column_sibling_ids: Enum.map(last_col_leaves, & &1["id"]),
      mid_id: mid_text.block["id"],
      last_id: List.last(all_ids),
      last_text_id: last_text.block["id"]
    }
  end

  defp nested_leaf(id, n) do
    case rem(n, 7) do
      1 ->
        %{
          "id" => id,
          "type" => "heading",
          "attrs" => %{
            "content" => "Topic #{n}",
            "level" => "h3",
            "alignment" => "left"
          }
        }

      2 ->
        %{
          "id" => id,
          "type" => "text",
          "attrs" => %{"content" => rich_runs(6)}
        }

      3 ->
        %{
          "id" => id,
          "type" => "quote",
          "attrs" => %{
            "content" => "Clear composition keeps content portable across renderers.",
            "attribution" => "Author #{n}",
            "alignment" => "left"
          }
        }

      4 ->
        %{
          "id" => id,
          "type" => "callout",
          "attrs" => %{"content" => "Note #{n}: validate before saving.", "tone" => "info"}
        }

      5 ->
        %{
          "id" => id,
          "type" => "code",
          "attrs" => %{
            "content" => "BlockView.Codec.load(doc, registry)",
            "language" => "elixir",
            "wrap" => "off"
          }
        }

      6 ->
        %{
          "id" => id,
          "type" => "list",
          "attrs" => %{"items" => "First item\nSecond item\nThird item", "style" => "bulleted"}
        }

      0 ->
        %{
          "id" => id,
          "type" => "text",
          "attrs" => %{"content" => "Plain text paragraph #{n} inside a column."}
        }
    end
  end

  @doc "Generate `count` realistic validated rich-text runs with varied marks."
  def rich_runs(count) when is_integer(count) and count > 0 do
    for i <- 1..count do
      marks =
        case rem(i, 6) do
          0 -> []
          1 -> ["strong"]
          2 -> ["em", "color:pine"]
          3 -> ["code"]
          4 -> ["highlight:ochre", "u"]
          5 -> ["link:https://example.com/docs/#{i}"]
        end

      %{"text" => "w#{i} ", "marks" => marks}
    end
  end

  @doc "Build a clipboard fragment of `count` blocks validated for pasting."
  def paste_fragment(count, registry) when is_integer(count) and count > 0 do
    blocks =
      for i <- 1..count do
        %{
          "id" => "clip_#{i}",
          "type" => "text",
          "attrs" => %{"content" => "Pasted paragraph #{i}"}
        }
      end

    raw = %{"version" => 1, "blocks" => blocks}
    {:ok, doc} = Codec.load(raw, registry)
    doc
  end

  @doc "Construct an Editor in edit mode with an optional selected block, clipboard and history."
  def editor(document, registry, opts \\ []) do
    id = Keyword.get(opts, :id, "bench")
    selected_id = Keyword.get(opts, :selected_id)
    clipboard = Keyword.get(opts, :clipboard)
    history_depth = Keyword.get(opts, :history_depth, 0)

    ed =
      Editor.new(id, document, registry)
      |> dispatch("toggle", %{})

    ed =
      if selected_id do
        dispatch(ed, "select", %{"id" => selected_id})
      else
        ed
      end

    ed = if clipboard, do: %{ed | clipboard: clipboard}, else: ed

    if history_depth > 0 && selected_id do
      Enum.reduce(1..history_depth, ed, fn step, acc ->
        acc
        |> BlockView.Editor.History.break_group()
        |> dispatch("update", %{
          "id" => selected_id,
          "attrs" => %{"content" => "History step #{step}"}
        })
      end)
    else
      ed
    end
  end

  @doc "Dispatch a `block_view:<event>` to `BlockView.Editor.handle/3`."
  def dispatch(editor, event, params) do
    Editor.handle(editor, "block_view:" <> event, Map.put(params, "editor_id", editor.id))
  end

  @doc "Render `<BlockView.editor />` to an HTML binary."
  def render_editor_html(editor, opts \\ []) do
    assigns = %{
      editor: editor,
      margin: Keyword.get(opts, :margin, true),
      sortable: Keyword.get(opts, :sortable, false),
      headless: Keyword.get(opts, :headless, false),
      __changed__: nil
    }

    ~H"""
    <BlockView.editor
      editor={@editor}
      margin={@margin}
      sortable={@sortable}
      headless={@headless}
    />
    """
    |> Phoenix.HTML.Safe.to_iodata()
    |> IO.iodata_to_binary()
  end

  @doc "Render `<BlockView.render />` to an HTML binary."
  def render_reader_html(document, registry, opts \\ []) do
    assigns = %{
      id: Keyword.get(opts, :id, "reader"),
      document: document,
      registry: registry,
      margin: Keyword.get(opts, :margin, true),
      headless: Keyword.get(opts, :headless, false),
      __changed__: nil
    }

    ~H"""
    <BlockView.render
      id={@id}
      document={@document}
      registry={@registry}
      margin={@margin}
      headless={@headless}
    />
    """
    |> Phoenix.HTML.Safe.to_iodata()
    |> IO.iodata_to_binary()
  end
end
