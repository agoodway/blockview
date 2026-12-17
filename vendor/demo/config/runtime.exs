import Config

# config/runtime.exs is executed for all environments, including
# during releases. It is executed after compilation and before the
# system starts, so it is typically used to load production configuration
# and secrets from environment variables or elsewhere. Do not define
# any compile-time configuration in here, as it won't be applied.

if System.get_env("PHX_SERVER") do
  config :demo, DemoWeb.Endpoint, server: true
end

config :demo, DemoWeb.Endpoint, http: [port: String.to_integer(System.get_env("PORT", "4000"))]

if config_env() == :dev do
  config :demo, DemoWeb.Endpoint,
    live_reload: [
      web_console_logger: true,
      patterns: [
        ~r"priv/static/(?!uploads/).*\.(js|css|png|jpeg|jpg|gif|svg)$"E,
        ~r"lib/demo_web/router\.ex$"E,
        ~r"lib/demo_web/(controllers|live|components)/.*\.(ex|heex)$"E
      ]
    ]
end

if config_env() == :prod do
  secret_key_base =
    System.get_env("SECRET_KEY_BASE") ||
      raise """
      environment variable SECRET_KEY_BASE is missing.
      You can generate one by calling: mix phx.gen.secret
      """

  host = System.get_env("PHX_HOST") || "example.com"

  config :demo, :dns_cluster_query, System.get_env("DNS_CLUSTER_QUERY")

  config :demo, DemoWeb.Endpoint,
    url: [host: host, port: 443, scheme: "https"],
    http: [
      ip: {0, 0, 0, 0, 0, 0, 0, 0}
    ],
    secret_key_base: secret_key_base
end

if config_env() == :test or System.get_env("BLOCK_VIEW_SQLITE") == "1" do
  database =
    case {config_env(), System.get_env("BLOCK_VIEW_DEMO_DB")} do
      {:test, _} ->
        Path.expand("../tmp/test-#{System.pid()}.sqlite3", __DIR__)

      {:dev, path} when is_binary(path) ->
        if Path.type(path) != :absolute, do: raise("BLOCK_VIEW_DEMO_DB must be an absolute path")
        path

      _ ->
        Path.expand("../tmp/persistence.sqlite3", __DIR__)
    end

  config :demo, Demo.Persistence.Repo,
    database: database,
    journal_mode: :delete,
    pool_size: 2
end
