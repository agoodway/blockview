defmodule DemoWeb.UploadController do
  use DemoWeb, :controller

  def show(conn, %{"token" => token}) do
    case Demo.Media.Store.fetch(token) do
      {:ok, asset} ->
        DemoWeb.MediaController.deliver(conn, asset)

      :error ->
        send_resp(conn, 404, "")
    end
  end
end
