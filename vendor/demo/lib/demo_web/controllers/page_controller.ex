defmodule DemoWeb.PageController do
  use DemoWeb, :controller

  def journal(conn, params) do
    redirect(conn, to: ~p"/journal/#{Demo.Journal.new_id()}?#{Map.take(params, ["blank"])}")
  end

  def home(conn, _params) do
    redirect(conn, to: ~p"/journal")
  end
end
