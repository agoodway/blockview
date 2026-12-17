# Changelog

All notable changes to BlockView will be documented in this file.

The format is based on [Keep a Changelog](https://keepachangelog.com/en/1.1.0/),
and this project adheres to [Semantic Versioning](https://semver.org/spec/v2.0.0.html).

## [0.1.1] - 2026-12-17

### Changed

- Lowered the minimum Elixir version to 1.19.4. The library now runs on OTP 27.3.4 with Elixir 1.19.4 and remains compatible with Elixir 1.20 on OTP 28.

## [0.1.0] - 2026-12-17

Initial open-source release.

### Added

- Controlled Phoenix LiveView block editor (`BlockView.editor/1`) and read-only publisher (`BlockView.render/1`) with host-owned state and storage.
- Open Margin default editor UI with light/dark themes, responsive preview, search, slash commands, contextual block controls, and classic/headless modes.
- Core built-in blocks (`text`, `heading`, `image`, `divider`), custom block behaviour (`BlockView.Block`), declarative block DSL, custom reusable fields (`BlockView.Field`), block metadata (`BlockView.Metadata`), and block-level migrations (`BlockView.Block.Migrations`).
- Code generator Mix task `mix block_view.gen.block`.
- Pure document engine (`BlockView.Document`, `BlockView.Operations`, `BlockView.Codec`, `BlockView.Editor`) with atomic transactions, bounded undo/redo history, multi-block selection, and clipboard support.
- Optional opt-in writing layer (`BlockView.Writing`) with inline formatting marks and Markdown shortcuts.
- Optional nested page layouts (`BlockView.Layouts`) with v2 tree envelope, cross-slot moves, slot restrictions, and resizable columns.
- Optional block collections (`BlockView.Collections.Writing`, `BlockView.Collections.Marketing`, `BlockView.Collections.Media`, `BlockView.Collections.Interactive`) and collection composition (`BlockView.Collection`).
- Optional host-owned media upload, picker, and library adapter behaviour (`BlockView.Media`).
- Optional storage, schema versioning, revision lifecycle, and Ecto integration helpers (`BlockView.Storage`, `BlockView.Storage.Lifecycle`, `BlockView.Storage.Session`, `BlockView.Storage.Ecto`).
- Publishing themes (`BlockView.PublicationTheme`) and per-reader class/renderer overrides.
- Standalone Phoenix LiveView demo application in `vendor/demo` with playground, SQLite persistence, revision history, media uploads, and Playwright end-to-end tests.
