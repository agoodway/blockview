defmodule DemoWeb.RevisionControlsTest do
  use ExUnit.Case, async: true
  import Phoenix.LiveViewTest
  alias DemoWeb.RevisionControls

  test "published and draft badges are independent and unsaved drafts cannot publish" do
    html = panel(ready: false)
    assert html =~ "Unpublished changes"
    assert html =~ "Save now"
    dom = LazyHTML.from_fragment(html)
    assert Enum.count(LazyHTML.query(dom, "#publish[disabled]")) == 1
    assert Enum.count(LazyHTML.query(dom, "#unpublish[disabled][data-confirm]")) == 1
    assert Enum.count(LazyHTML.query(dom, "#restore-1[disabled][data-confirm]")) == 1
    assert Enum.count(LazyHTML.query(dom, ~s(#live-page[href="/published/notes"]))) == 1
    assert text(dom, "#version-2") =~ "Current draft"
    refute text(dom, "#version-2") =~ "Published"
    assert text(dom, "#version-1") =~ "Published"
    refute text(dom, "#version-1") =~ "Current draft"
    assert text(dom, "#version-2") =~ "Restored from version 1"
    assert text(dom, "#version-1 time") =~ "UTC"
  end

  test "the published draft carries both badges and cannot restore itself" do
    dom = panel(status: :published, head: head(2)) |> LazyHTML.from_fragment()
    assert text(dom, "#version-2") =~ "Current draft"
    assert text(dom, "#version-2") =~ "Published"
    refute Enum.any?(LazyHTML.query(dom, "#restore-2"))

    assert Enum.count(LazyHTML.query(dom, ~s(#unpublish[phx-value-revision="4"][data-confirm]))) ==
             1

    assert Enum.count(
             LazyHTML.query(dom, ~s(#restore-1[phx-value-revision="4"][phx-value-number="1"]))
           ) == 1
  end

  test "offline pages have no public link and publishing targets the displayed draft" do
    dom = panel(status: :draft_only, head: head(nil)) |> LazyHTML.from_fragment()
    assert text(dom, "#publication-status") =~ "Draft only"
    refute Enum.any?(LazyHTML.query(dom, "#live-page, #unpublish"))

    assert Enum.count(
             LazyHTML.query(dom, ~s(#publish[phx-value-revision="4"][phx-value-number="2"]))
           ) == 1
  end

  test "editors without publishing permission can preview and restore" do
    dom =
      panel(can_publish: false, preview: %{number: 1, document: Demo.Documents.seed()})
      |> LazyHTML.from_fragment()

    refute Enum.any?(LazyHTML.query(dom, "#publish, #unpublish"))
    assert Enum.count(LazyHTML.query(dom, "#restore-1")) == 1
    assert text(dom, "#history-1") =~ "Hello"
    refute Enum.any?(LazyHTML.query(dom, "[id^=main]"))
  end

  test "an unavailable preview reports the failure without removing history" do
    dom = panel(notice: "Version unavailable.", next_cursor: 1) |> LazyHTML.from_fragment()
    assert text(dom, "[aria-live=polite]") =~ "Version unavailable."
    assert Enum.count(LazyHTML.query(dom, "#older-versions")) == 1
    assert Enum.count(LazyHTML.query(dom, "#preview-1")) == 1
    refute Enum.any?(LazyHTML.query(dom, "#history-1"))
  end

  defp text(dom, selector), do: dom |> LazyHTML.query(selector) |> LazyHTML.text()
  defp head(published), do: %{revision: 4, draft_number: 2, published_number: published}

  defp panel(overrides) do
    time = ~U[2026-12-16 12:00:00Z]

    assigns = %{
      head: head(1),
      status: :unpublished_changes,
      ready: true,
      can_publish: true,
      entries: [
        %{number: 2, kind: "restore", restored_from: 1, inserted_at: time},
        %{number: 1, kind: "initial", restored_from: nil, inserted_at: time}
      ],
      next_cursor: nil,
      preview: nil,
      registry: Demo.Catalog.writing_registry(),
      public_path: "/published/notes",
      notice: nil
    }

    render_component(&RevisionControls.panel/1, Map.merge(assigns, Map.new(overrides)))
  end
end
