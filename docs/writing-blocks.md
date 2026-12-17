# Writing and marketing blocks

Open `/writing-blocks` in the demo. Choose **Edit**, then **Settings** on any
example to edit its fields and change its presentation. **View** shows the
result. The gallery lives in the LiveView and resets on reload.

## Opt in

Choose either collection or both. Use the same registry for loading, editing,
saving and read-only rendering. The built-in catalog stays unchanged.

```elixir
alias BlockView.Collections.{Marketing, Writing}

blocks =
  BlockView.builtins()
  |> Map.merge(Writing.blocks())
  |> Map.merge(Marketing.blocks())

{:ok, registry} = BlockView.Registry.new(blocks)
```

Import the collection stylesheet after the base styles. No additional hook is
needed. Keep the editor's change and submit events on the enclosing content
form. Checklist buttons use the submitter's name and value.

```js
import "block_view/priv/static/block_view.css"
import "block_view/priv/static/writing_blocks.css"
```

## Document fields

Start with the module's `defaults/0` and patch attributes through
`BlockView.Operations.apply/3`. All keys are strings. The following blocks fit
the flat v1 document. Use `settings/0` for the exact option labels and values.

| Type | Content | Settings |
| --- | --- | --- |
| `quote` | `content`, `attribution` | `alignment` (left, center, right) |
| `list` | `items`, one per line | `style` (bulleted, numbered) |
| `checklist` | `items`, an ordered list of task maps | `completed` (strike, keep) |
| `code` | `content`, preserved verbatim | `language` label, `wrap` (off, on) |
| `callout` | `content` | `tone` (info, tip, warning) |
| `hero` | `title`, `content`, `label`, `url` | `level` (h1–h3), `alignment` |
| `button` | `label`, `url` | `style` (solid, outline), `alignment` |
| `testimonial` | `content`, `name`, `role` | `alignment` |
| `pricing` | `plan`, `price`, `period`, `features` (one per line), `label`, `url` | `style` (standard, featured) |

Text is escaped, including code. Multiline fields accept up to 10,000
characters, single-line text up to 300. Blank lines in lists and features
are skipped on display. A price is display text including the currency.
A link needs a nonblank label and an HTTPS URL with a host, no credentials
and at most 2,048 characters. An empty URL leaves the label as plain text.

A checklist accepts up to 100 tasks such as
`%{"text" => "Pack a notebook", "done" => false}`. Authors can add, check,
uncheck and remove tasks. Validation converts indexed form rows to a list
with boolean state. Readers see **Done** or **To do** beside each task.

## Demo integration

[Demo.WritingGallery](https://github.com/agoodway/blockview/blob/main/vendor/demo/lib/demo/writing_gallery.ex) exposes the library callout as `writing_callout` and the marketing testimonial as `marketing_testimonial`. The host keeps `callout` for its manual block and `testimonial` for the DSL example. [Demo.Catalog](https://github.com/agoodway/blockview/blob/main/vendor/demo/lib/demo/catalog.ex) registers both collections through this helper so the gallery, editor, preview and storage use the same type names.
