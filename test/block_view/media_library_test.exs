defmodule BlockView.MediaLibraryTest do
  use ExUnit.Case
  import Phoenix.LiveViewTest
  import BlockView.MediaHost
  alias BlockView.MediaHost.Adapter

  defmodule LibraryAdapter do
    defdelegate options(context), to: Adapter
    def authorize(_, :attach, "a1"), do: {:error, :forbidden}
    def authorize(_, _, _), do: :ok
    def list("none", nil, _), do: {:ok, [], nil}
    def list("down", nil, _), do: {:error, :unavailable}

    def list(query, cursor, _) do
      n = (cursor || 0) + 1

      item = %{
        kind: :image,
        source: {:asset, "a#{n}"},
        label: "#{query} photo #{n}",
        thumbnail_url: "javascript:alert(1)"
      }

      {:ok, [item], if(n == 1, do: n)}
    end
  end

  defmodule LibraryOnly do
    defdelegate list(query, cursor, context), to: LibraryAdapter
    def authorize(_, :upload, _), do: {:error, :forbidden}
    def authorize(_, _, _), do: :ok
  end

  defmodule UploadOnly do
    defdelegate list(query, cursor, context), to: LibraryAdapter
    defdelegate options(context), to: Adapter
    def authorize(_, :list, _), do: {:error, :forbidden}
    def authorize(_, _, _), do: :ok
  end

  test "library-only access cannot be used for dropped files or a forged upload event" do
    view = start_host(LibraryOnly)
    picker = element(view, "#bv-media-left")
    render_hook(picker, "open_media", %{intent: "insert_after", upload_only: true})
    refute has_element?(view, "[data-bv-media-panel]")
    token = open(view)
    assert has_element?(view, "#bv-library-left")
    refute has_element?(view, "button", "Choose file")
    render_hook(picker, "upload", %{})
    refute has_element?(view, "[data-bv-media-input]")
    render_click(element(view, "button", "photo 1"))
    assert_receive {:attached, "left", ^token, %{source: {:asset, "a1"}}}
  end

  test "upload-only access hides the library even when listing is implemented" do
    view = start_host(UploadOnly)
    open(view)
    refute has_element?(view, "button", "Media library")
    render_hook(element(view, "#bv-media-left"), "library", %{})
    assert has_element?(view, "[data-bv-media-input]")
  end

  test "the library is optional" do
    view = start_host(Adapter)
    open(view)
    refute has_element?(view, "button", "Media library")
  end

  test "lists only the selected page, resets on filtering and rechecks attachment permission" do
    view = start_host(LibraryAdapter)
    open(view)
    render_click(element(view, "button", "Media library"))
    refute has_element?(view, "#bv-library-left img")
    render_click(element(view, "button", "Next page"))
    refute has_element?(view, "button", "photo 1")
    assert has_element?(view, "button", "photo 2")
    search(view, "none")
    assert has_element?(view, "#bv-library-left", "No media found")
    search(view, "down")
    assert has_element?(view, "#bv-library-left [role=alert]")
    search(view, "forest")
    render_click(element(view, "button", "forest photo 1"))
    assert has_element?(view, "#bv-media-left [role=alert]", "permission")
    refute_received {:attached, _, _, _}
  end

  test "submits only the authorized asset without a transfer" do
    view = start_host(LibraryAdapter)
    token = open(view)
    render_click(element(view, "button", "Media library"))
    render_click(element(view, "button", "Next page"))
    render_click(element(view, "button", "photo 2"))
    assert_receive {:attached, "left", ^token, asset}
    assert asset == %{kind: :image, source: {:asset, "a2"}}
    refute_received {:stored, _, _}
  end

  defp search(view, query), do: render_change(form(view, "#bv-library-left form", query: query))
end
