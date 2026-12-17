defmodule DemoWeb.Router do
  use DemoWeb, :router

  pipeline :browser do
    plug :accepts, ["html"]
    plug :fetch_session
    plug :media_session
    plug :fetch_live_flash
    plug :put_root_layout, html: {DemoWeb.Layouts, :root}
    plug :protect_from_forgery
    plug :put_secure_browser_headers
  end

  defp media_session(%{path_info: ["persistence"]} = conn, _) do
    put_session(
      conn,
      :media_nonce,
      get_session(conn, :media_nonce) || BlockView.Document.new_id()
    )
  end

  defp media_session(conn, _), do: conn

  @media_test System.get_env("BLOCK_VIEW_MEDIA_TEST") == "1"
  def __mix_recompile__?, do: @media_test != (System.get_env("BLOCK_VIEW_MEDIA_TEST") == "1")

  pipeline :api do
    plug :accepts, ["json"]
  end

  scope "/", DemoWeb do
    pipe_through :browser

    get "/", PageController, :home
    get "/journal", PageController, :journal
    live "/journal/:id", JournalLive
    live "/smoke", SmokeLive
    live "/writing-blocks", WritingGalleryLive
    live "/interactive", InteractiveLive
    live "/uploads", UploadsLive

    if @media_test do
      live "/__test/media-pair", MediaFixtureLive
    end

    live "/persistence", PersistenceLive
    live "/published/:slug", PublishedLive
    live "/writing", WritingLive
    live "/appearance", AppearanceLive
    live "/layouts", LayoutsLive
    live "/layouts/:id", LayoutsLive
    live "/playground", PlaygroundLive, :sandbox
    live "/playground/themes", ThemesLive
    live "/playground/gallery", PlaygroundLive, :gallery
    live "/playground/examples", PlaygroundLive, :examples
    live "/playground/performance", PlaygroundLive, :performance
    live "/editor", EditorLive, :editor
    live "/editor/:id", EditorLive, :editor
    live "/two-editors", EditorLive, :pair
    live "/preview/:id", PreviewLive, :preview
  end

  scope "/", DemoWeb do
    pipe_through :fetch_session
    get "/uploads/files/:token", UploadController, :show
    get "/media/disk/:scope/:id", MediaController, :disk
    get "/media/author/:slug/:id/:signature", MediaController, :author
    get "/media/public/:slug/:id", MediaController, :public
  end
end
