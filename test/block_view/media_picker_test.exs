defmodule BlockView.MediaPickerTest do
  use ExUnit.Case
  import Phoenix.LiveViewTest
  import BlockView.MediaHost
  alias BlockView.MediaHost.Adapter
  @endpoint BlockView.MediaHost.Endpoint
  defmodule BrokenWriter do
    def init(_), do: {:ok, nil}
    def write_chunk(_, state), do: {:error, :enospc, state}
    def close(state, _), do: {:ok, state}
  end

  defmodule WriterAdapter do
    defdelegate authorize(context, action, id), to: Adapter
    defdelegate upload(file, context), to: Adapter

    def options(context) do
      writer = fn _, entry, _ ->
        if entry.client_name == "bad.png",
          do: {BrokenWriter, []},
          else: {Phoenix.LiveView.UploadTmpFileWriter, []}
      end

      Keyword.put(Adapter.options(context), :writer, writer)
    end
  end

  test "writer failure is recoverable without submitting the failed entry" do
    view = start_host(WriterAdapter)
    old = open(view)
    upload(view, "bad.png")
    assert has_element?(view, "#bv-media-left [role=alert]", "unavailable")
    refute_received {:stored, _, _}
    render_click(element(view, "#bv-media-left button", "Retry"))
    upload(view, "good.png")
    assert_receive {:stored, new, "test"}
    refute new == old
  end

  defmodule RevocableAdapter do
    defdelegate options(context), to: Adapter
    defdelegate upload(file, context), to: Adapter

    def authorize(_, :upload, _) do
      if Process.put(:upload_started, true), do: {:error, :forbidden}, else: :ok
    end

    def authorize(_, _, _), do: :ok
  end

  test "revoking permission after opening prevents storage and attachment" do
    view = start_host(RevocableAdapter)
    open(view)
    upload(view, "revoked.png")
    assert has_element?(view, "#bv-media-left [role=alert]", "permission")
    refute_received {:stored, _, _}
    refute_received {:attached, _, _, _}
  end

  defp upload(view, name) do
    input =
      file_input(view, "#bv-media-left-upload", "media-left", [
        %{name: name, content: "test", type: "image/png"}
      ])

    render_upload(input, name)
  end

  test "cancelling an in-progress upload permits an independent transfer" do
    view = start_host(Adapter)
    old = open(view)

    input =
      file_input(view, "#bv-media-left-upload", "media-left", [
        %{name: "old.png", content: String.duplicate("x", 100), type: "image/png"}
      ])

    render_upload(input, "old.png", 50)
    assert has_element?(view, "progress[value='50']")
    render_click(element(view, "#bv-media-left button", "Cancel"))
    new = open(view)
    refute old == new
    upload(view, "new.png")
    assert_receive {:stored, ^new, "test"}
    refute_received {:stored, ^old, _}
  end

  test "a different draft clears the picker and ignores outstanding selections" do
    view = start_host(Adapter)
    old = open(view)
    send(view.pid, :switch_generation)
    refute has_element?(view, "#bv-media-left [data-bv-media-input]")
    new = open(view)

    Phoenix.LiveView.send_update(view.pid, BlockView.Media.Picker,
      id: "bv-media-left",
      selection: {old, %{kind: :image, source: {:asset, "old"}}}
    )

    assert has_element?(view, "#bv-media-left[data-request-id='#{new}']")
    refute_received {:attached, _, _, _}
  end

  test "picker is scoped, retries with a new request and ignores old acknowledgements" do
    view = start_host(Adapter)
    assert has_element?(view, "#left-menu [data-bv-media-action]", "Upload media")
    refute has_element?(view, "#right [data-bv-media-action]")
    old = open(view)
    refute has_element?(view, "form form")
    refute has_element?(view, "#right input[type=file]")
    render_click(element(view, "#bv-media-left button", "Cancel"))
    new = open(view)
    refute old == new

    Phoenix.LiveView.send_update(view.pid, BlockView.Media.Picker,
      id: "bv-media-left",
      result: {old, :ok}
    )

    assert has_element?(view, "#bv-media-left[data-request-id='#{new}']")
    upload(view, "error.png")
    assert has_element?(view, "#bv-media-left [role=alert]")
    refute_received {:attached, _, _, _}
    render_click(element(view, "#bv-media-left button", "Retry"))
    upload(view, "good.png")
    assert_receive {:stored, token, "test"}
    refute token == new
    assert_receive {:attached, "left", ^token, %{source: {:url, _}}}
    assert has_element?(view, "#left img[src='https://example.org/photo.png']")
    refute has_element?(view, "#right img")
    refute has_element?(view, "#bv-media-left[data-request-id]")
    refute_received {:attached, _, _, _}
  end
end
