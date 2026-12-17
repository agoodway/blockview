# BlockView development playground

The Phoenix host in `vendor/demo` owns the playground. Start it from the repository root with Elixir 1.20, OTP 28 and Node installed.

```sh
cd vendor/demo
npm ci --prefix assets
mix setup
mix phx.server
```

Open [the sandbox](http://localhost:4000/playground) or follow Playground from the original editor. The root opens Journal. Visit `/editor` to save manually. Preview opens the last saved version in a separate tab so edits in progress stay open. The playground never writes to the demo store. Choose **Try in sandbox** in the gallery to append the edited specimen to the article in one undo step.

- **Sandbox** starts in edit mode. Try moving a block, editing a heading and switching to View. The inspector shows the last accepted document and its compact JSON byte count. Copy JSON copies the formatted text or selects it if clipboard access fails. Navigation within the playground retains the sandbox until reset or reload. The theme preference uses local storage when available.
- **Gallery** at `/playground/gallery?type=heading` opens one specimen from the shared registry. Content and settings submit separately through the editor reducer. Switching types starts a fresh document. Invalid values leave the rendered preview and JSON unchanged.
- **Custom blocks** at `/playground/examples?type=byline` shows the actual host source alongside a working specimen. Compare Byline's name validation and credit setting with Callout's textarea and tone. Testimonial shows the field DSL. The host embeds all three source files at compile time.
- [**Publishing themes**](http://localhost:4000/playground/themes) opens a separate in-memory draft. Edit the heading or a paragraph inside the section. Compare Open Margin, Editorial, Documentation, Marketing, Minimal, Application-defined and Headless. Undo updates all seven. Only Application-defined adds the **Figure** label. Switch tabs or click **Cheer** in one reader and check the others. Reload to reset. See [Publishing themes](publishing-themes.md) to use these options in your app.
- **Performance lab** at `/playground/performance` creates a fresh interactive editor for each run. Measurements describe the initial sample. Later edits leave them unchanged.

## Preview a block

Open [Testimonial](http://localhost:4000/playground/gallery?type=testimonial). In **Edit**, change Author and Alignment. The formatted preview and JSON update together. **Display** hides the fields. Choose **Phone width** to cap the reader at 390 CSS pixels or **Desktop width** to fill the available space. **Dark theme** applies to both the fields and the reader. These controls preserve the accepted document.

**Reset specimen** starts the selected example over and leaves sandbox history alone. To find another block, search by type, label, description, category or keywords. Every word must match, in any order. The gallery uses [registered metadata](block-metadata.md) and shows a block's thumbnail when available.

## Integrating collections

[Demo.Catalog](https://github.com/agoodway/blockview/blob/main/vendor/demo/lib/demo/catalog.ex) combines built-ins, host examples, layouts, media, interactions and both writing and marketing collections. Duplicate type names raise. The host explicitly supplies its allowlisted LiveComponent adapter and uses distinct collection names for the two host overrides. Journal, the sandbox, the writing demo and the SQLite route replace text and heading with writing components. Journal and the sandbox add issue metadata and resizable columns. The gallery builds a real columns parent for the restricted column specimen.

The [demo client](https://github.com/agoodway/blockview/blob/main/vendor/demo/assets/js/app.js) registers all optional hooks and styles. Theme changes update the editor and reader theme markers. The upload route uses an isolated catalog and host image adapter because file links expire with the session.

## Profiling

Stop the manual server first. From `vendor/demo` with the environment above, run

```sh
mix test
cd assets
npx playwright install chromium
npm test -- --workers=1 --repeat-each=3 -g 'performance lab measures'
npm test
```

The focused test starts a development server, visits the lab in a fresh browser context per repetition and runs 100, 500 and 1,000 in sequence. It logs the sample, checks the actual row count and last edit, and switches to view mode. To investigate a slow sample, record a browser Performance trace while clicking a size, then inspect scripting, layout and paint separately. Keep the tab foregrounded for animation frames.

Each row below gives per-column medians of three local runs on Linux x86-64, Elixir 1.20.4, OTP 28, four schedulers and headless Chromium 160.0.8195.19. The development build includes HEEx debug annotations and LiveView runtime checks.

| Blocks | Validate (µs) | Last edit (µs) | Editor HTML (µs) | JSON bytes | HTML bytes | Browser (ms) |
| ---: | ---: | ---: | ---: | ---: | ---: | ---: |
| 100 | 302 | 15 | 2,598 | 9,395 | 370,598 | 50.6 |
| 500 | 1,859 | 29 | 12,532 | 47,795 | 1,849,398 | 178.2 |
| 1,000 | 2,838 | 42 | 24,432 | 95,796 | 3,698,910 | 397.2 |

`Demo.Profile.run/2` builds flat text blocks. It times `Codec.load/2` on the decoded map, one `Editor.handle/3` update to the last block and a full sortable editor render to an HTML binary using `:timer.tc/1`. Sizes are uncompressed compact JSON and full HTML. The WebSocket carries a LiveView diff, so these byte counts cannot predict wire traffic directly.

Browser time runs from just before the hook pushes the event through the second animation frame after its reply. It includes fixture generation, the separate HTML benchmark, LiveView rendering, transport and DOM patching. This approximates interaction latency without isolating paint. The 1,000-block samples ranged from 396.7 to 397.8 ms. Cold code loading affected the first 100-block edit (2,824 µs). Treat these as local development observations, with no fixed CI timing threshold. Use `MIX_ENV=test mix run --no-start scripts/measure.exs` at the repository root for a separate warmed server benchmark with the minimal built-in catalog and sorting disabled.
