defmodule DemoWeb.MediaController do
  use DemoWeb, :controller
  alias Demo.Media.Durable

  def disk(conn, %{"scope" => scope, "id" => id}) do
    case Demo.Media.Disk.fetch(scope, id) do
      {:ok, asset} -> deliver(conn, asset)
      _ -> send_resp(conn, 404, "")
    end
  end

  def author(conn, %{"slug" => slug, "id" => id} = params) do
    with true <- Map.get(get_session(conn), "can_edit", true),
         nonce when is_binary(nonce) <- get_session(conn, :media_nonce),
         signature when is_binary(signature) <- params["signature"],
         true <- Plug.Crypto.secure_compare(signature, Durable.signature(nonce, slug, id)) do
      show(conn, slug, id, {:author, nonce})
    else
      _ -> send_resp(conn, 404, "")
    end
  end

  def public(conn, %{"slug" => slug, "id" => id}), do: show(conn, slug, id, :reader)

  defp show(conn, slug, id, actor) do
    case Durable.fetch(slug, id, actor) do
      {:ok, asset} -> deliver(conn, asset)
      _ -> send_resp(conn, 404, "")
    end
  end

  def deliver(conn, asset) do
    disposition =
      if asset.mime == "application/pdf",
        do: ~s(attachment; filename="document.pdf"),
        else: "inline"

    conn
    |> put_resp_content_type(asset.mime, nil)
    |> put_resp_header("content-disposition", disposition)
    |> put_resp_header("x-content-type-options", "nosniff")
    |> put_resp_header("content-security-policy", "default-src 'none'; sandbox")
    |> put_resp_header("cross-origin-resource-policy", "same-origin")
    |> put_resp_header("cache-control", "private, no-store")
    |> put_resp_header("accept-ranges", "bytes")
    |> serve(asset.bytes)
  end

  defp serve(conn, bytes) do
    size = byte_size(bytes)

    case get_req_header(conn, "range") do
      ["bytes=" <> range] ->
        case Regex.run(~r/\A([0-9]{1,12})-([0-9]{0,12})\z/, range) do
          [_, first, last] ->
            start = String.to_integer(first)
            stop = if last == "", do: size - 1, else: min(String.to_integer(last), size - 1)

            if start <= stop do
              conn
              |> put_resp_header("content-range", "bytes #{start}-#{stop}/#{size}")
              |> send_resp(206, binary_part(bytes, start, stop - start + 1))
            else
              conn |> put_resp_header("content-range", "bytes */#{size}") |> send_resp(416, "")
            end

          _ ->
            send_resp(conn, 200, bytes)
        end

      _ ->
        send_resp(conn, 200, bytes)
    end
  end
end
