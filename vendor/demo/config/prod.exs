import Config

config :demo, DemoWeb.Endpoint, cache_static_manifest: "priv/static/cache_manifest.json"

# Note `:force_ssl` is required to be set at compile-time.
config :demo, DemoWeb.Endpoint,
  force_ssl: [
    rewrite_on: [:x_forwarded_proto],
    exclude: [
      hosts: ["localhost", "127.0.0.1"]
    ]
  ]

config :logger, level: :info
