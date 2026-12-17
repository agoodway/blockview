defmodule BlockView.MediaTargetTest do
  use ExUnit.Case, async: true
  alias BlockView.Media.Target
  alias BlockView.{Editor, Document}

  @asset %{kind: :image, source: {:asset, "a_1"}}
  setup do
    registry = Map.merge(BlockView.builtins(), BlockView.Collections.Media.blocks())

    blocks =
      for {id, type} <- [{"photo", "image"}, {"last", "gallery"}],
          do: %{"id" => id, "type" => type, "attrs" => registry[type].defaults()}

    editor = Editor.new("left", %{"version" => 1, "blocks" => blocks}, registry)
    %{editor: %{editor | mode: :edit}}
  end

  test "replacement preserves later caption, rejects later source, generation and editor changes",
       %{editor: editor} do
    assert {:ok, target} = Target.capture(editor, 1, {:replace, "photo"})
    assert {:error, :stale} = Target.commands(target, editor, 2, @asset)
    assert {:error, :stale} = Target.commands(target, %{editor | id: "right"}, 1, @asset)
    edited = Editor.transact(editor, [{:update, "photo", %{"caption" => "later"}}])
    assert {:ok, commands} = Target.commands(target, edited, 1, @asset)
    next = Editor.transact(edited, commands)

    assert %{"caption" => "later", "asset_id" => "a_1"} =
             Document.find(next.document, "photo")["attrs"]

    assert {:error, :stale} = Target.commands(target, next, 1, @asset)
    assert {:ok, target} = Target.capture(next, 1, {:replace, "photo"})

    assert {:ok, commands} =
             Target.commands(target, next, 1, %{
               kind: :image,
               source: {:url, "https://example.org"}
             })

    final = Editor.transact(next, commands)
    refute Map.has_key?(Document.find(final.document, "photo")["attrs"], "asset_id")
    assert {:error, :invalid} = Target.commands(target, next, 1, %{@asset | kind: :audio})
  end

  test "captured position survives selection but fails on move or delete", %{editor: editor} do
    assert {:ok, target} = Target.capture(editor, 1, {:insert_after, "photo"})

    assert {:ok, [{:insert, "image", "photo", _}]} =
             Target.commands(target, %{editor | selected_id: "last"}, 1, @asset)

    for cmd <- [{:move, "photo", :down}, {:delete, "photo"}] do
      assert {:error, :stale} = Target.commands(target, Editor.transact(editor, [cmd]), 1, @asset)
    end
  end

  test "gallery append requires unchanged items and available capacity", %{editor: editor} do
    assert {:ok, target} = Target.capture(editor, 1, {:append_gallery, "last"})
    assert {:ok, commands} = Target.commands(target, editor, 1, @asset)
    next = Editor.transact(editor, commands)
    assert [row] = Document.find(next.document, "last")["attrs"]["items"]
    assert row == %{"url" => "", "alt" => "", "asset_id" => "a_1"}
    assert {:error, :stale} = Target.commands(target, next, 1, @asset)
    full = Editor.transact(next, [{:update, "last", %{"items" => List.duplicate(row, 12)}}])
    assert {:error, :invalid} = Target.capture(full, 1, {:append_gallery, "last"})
  end

  test "insertion obeys registration and nested slot rules", %{editor: editor} do
    assert {:ok, target} = Target.capture(editor, 1, {:insert_after, nil})

    assert {:error, :invalid} =
             Target.commands(
               target,
               %{editor | registry: Map.delete(editor.registry, "image")},
               1,
               @asset
             )

    registry = Map.merge(editor.registry, BlockView.Layouts.blocks())
    column = %{"id" => "child", "type" => "column", "attrs" => registry["column"].defaults()}

    columns = %{
      "id" => "parent",
      "type" => "columns",
      "attrs" => registry["columns"].defaults(),
      "slots" => %{"columns" => [column]}
    }

    nested = %{editor | registry: registry, document: %{"version" => 2, "blocks" => [columns]}}
    assert {:ok, target} = Target.capture(nested, 1, {:insert_after, "child"})
    assert {:error, :invalid} = Target.commands(target, nested, 1, @asset)
  end
end
