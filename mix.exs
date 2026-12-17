defmodule BlockView.MixProject do
  use Mix.Project

  @version "0.1.1"
  @source_url "https://github.com/agoodway/blockview"

  def project do
    [
      app: :block_view,
      version: @version,
      elixir: ">= 1.19.4 and < 2.0.0",
      description: "Compose and edit structured documents with Phoenix LiveView components",
      source_url: @source_url,
      homepage_url: @source_url,
      package: package(),
      docs: docs(),
      elixirc_paths: if(Mix.env() == :test, do: ["lib", "test/support"], else: ["lib"]),
      aliases: aliases(),
      deps: deps()
    ]
  end

  def application, do: [extra_applications: [:crypto]]

  defp aliases do
    [
      bench: ["run --no-start bench/run.exs"],
      "bench.profile": ["run --no-start bench/profile.exs"]
    ]
  end

  defp deps do
    [
      {:ecto, "~> 3.13", optional: true},
      {:phoenix, "~> 1.8.0"},
      {:phoenix_live_view, "~> 1.2.0"},
      {:benchee, "~> 1.5", only: :dev, runtime: false},
      {:lazy_html, "~> 0.1", only: :test},
      {:jason, "~> 1.4", only: [:dev, :test]},
      {:ex_doc, "~> 0.40", only: :dev, runtime: false}
    ]
  end

  defp package do
    [
      licenses: ["MIT"],
      files: ~w(lib priv/static .formatter.exs mix.exs README.md LICENSE CHANGELOG.md),
      links: %{
        "GitHub" => @source_url,
        "Changelog" => "#{@source_url}/blob/main/CHANGELOG.md"
      }
    ]
  end

  defp docs do
    [
      main: "readme",
      source_ref: "v#{@version}",
      source_url: @source_url,
      extras: [
        "README.md": [title: "Overview"],
        "CHANGELOG.md": [title: "Changelog"],
        LICENSE: [title: "License"],
        "docs/open-margin.md": [title: "Open Margin"],
        "docs/engine.md": [title: "Engine & Transactions"],
        "docs/writing.md": [title: "Writing Layer"],
        "docs/appearance.md": [title: "Appearance & Slots"],
        "docs/publishing-themes.md": [title: "Publishing Themes"],
        "docs/authoring.md": [title: "Authoring Blocks"],
        "docs/generator.md": [title: "Block Generator"],
        "docs/block-metadata.md": [title: "Block Metadata"],
        "docs/custom-fields.md": [title: "Custom Fields"],
        "docs/block-migrations.md": [title: "Block Migrations"],
        "docs/collections.md": [title: "Collections"],
        "docs/writing-blocks.md": [title: "Writing & Marketing Blocks"],
        "docs/layouts.md": [title: "Nested Layouts"],
        "docs/media.md": [title: "Media & Uploads"],
        "docs/interactive.md": [title: "Interactive Blocks"],
        "docs/storage.md": [title: "Storage & Persistence"],
        "docs/revision-history.md": [title: "Revision History & Publishing"],
        "docs/playground.md": [title: "Playground"],
        "docs/design.md": [title: "Design"]
      ],
      groups_for_extras: [
        Introduction: ["README.md", "CHANGELOG.md", "LICENSE", "docs/design.md"],
        "Editor & Reader": [
          "docs/open-margin.md",
          "docs/engine.md",
          "docs/writing.md",
          "docs/appearance.md",
          "docs/publishing-themes.md"
        ],
        "Authoring & Collections": [
          "docs/authoring.md",
          "docs/generator.md",
          "docs/block-metadata.md",
          "docs/custom-fields.md",
          "docs/block-migrations.md",
          "docs/collections.md",
          "docs/writing-blocks.md"
        ],
        "Layouts, Media & Interactivity": [
          "docs/layouts.md",
          "docs/media.md",
          "docs/interactive.md"
        ],
        "Persistence & Demo": [
          "docs/storage.md",
          "docs/revision-history.md",
          "docs/playground.md"
        ]
      ],
      groups_for_modules: [
        Core: [
          BlockView,
          BlockView.Document,
          BlockView.Editor,
          BlockView.Operations,
          BlockView.Codec,
          BlockView.Registry,
          BlockView.HistoryControls,
          BlockView.Publication,
          BlockView.PublicationTheme
        ],
        "Authoring & Collections": [
          BlockView.Block,
          BlockView.Block.Migrations,
          BlockView.Field,
          BlockView.Metadata,
          BlockView.Collection,
          BlockView.Slots,
          Mix.Tasks.BlockView.Gen.Block
        ],
        "Built-in Blocks": [
          BlockView.Blocks.Text,
          BlockView.Blocks.Heading,
          BlockView.Blocks.Image,
          BlockView.Blocks.Divider
        ],
        "Writing & Layouts": [
          BlockView.Writing,
          BlockView.Writing.Text,
          BlockView.Writing.Heading,
          BlockView.Layouts,
          BlockView.Layouts.ResizableColumns
        ],
        "Writing Collection": [
          BlockView.Collections.Writing,
          BlockView.Collections.Writing.Callout,
          BlockView.Collections.Writing.Checklist,
          BlockView.Collections.Writing.Code,
          BlockView.Collections.Writing.List,
          BlockView.Collections.Writing.Quote
        ],
        "Marketing Collection": [
          BlockView.Collections.Marketing,
          BlockView.Collections.Marketing.Button,
          BlockView.Collections.Marketing.Hero,
          BlockView.Collections.Marketing.Pricing,
          BlockView.Collections.Marketing.Testimonial
        ],
        "Media & Uploads": [
          BlockView.Media,
          BlockView.Media.Picker,
          BlockView.Media.Source,
          BlockView.Media.Target,
          BlockView.Collections.Media,
          BlockView.Collections.Media.Audio,
          BlockView.Collections.Media.File,
          BlockView.Collections.Media.Gallery,
          BlockView.Collections.Media.Video
        ],
        "Interactive Collection": [
          BlockView.Collections.Interactive,
          BlockView.Collections.Interactive.Accordion,
          BlockView.Collections.Interactive.Embed,
          BlockView.Collections.Interactive.Form,
          BlockView.Collections.Interactive.Tabs
        ],
        Storage: [
          BlockView.Storage,
          BlockView.Storage.Lifecycle,
          BlockView.Storage.Session,
          BlockView.Storage.Type,
          BlockView.Storage.Changeset
        ]
      ]
    ]
  end
end
