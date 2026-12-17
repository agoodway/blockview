# Author a block

In the demo, open `/editor`, choose **Edit → Add block → Testimonial**, fill in the quote and author, then choose **Settings** to change alignment. Save and open **Preview**. The [testimonial](https://github.com/agoodway/blockview/blob/main/vendor/demo/lib/demo_web/blocks/testimonial.ex) uses all six field types and supplies just the display template. The [callout](https://github.com/agoodway/blockview/blob/main/vendor/demo/lib/demo_web/blocks/callout.ex) implements the same contract by hand.

## Start with a schema

```elixir
defmodule MyWeb.Testimonial do
  use BlockView.Block

  block "Testimonial" do
    field :quote, :text
    field :author, :string, default: "Anonymous"
    setting :alignment, options: ~w(left center right)
  end

  def display(assigns) do
    ~H"""
    <figure id={@id} data-alignment={@attrs["alignment"]}>
      <blockquote>{@attrs["quote"]}</blockquote>
      <figcaption>{@attrs["author"]}</figcaption>
    </figure>
    """
  end
end
```

Register a stable document type in the host. Use the same registry for loading, editing and previewing.

```elixir
blocks = Map.put(BlockView.builtins(), "testimonial", MyWeb.Testimonial)
{:ok, registry} = BlockView.Registry.new(blocks)
```

`use BlockView.Block` includes Phoenix.Component. Declare one block per module. Keys can be atoms or strings starting with a lowercase ASCII letter followed by letters, digits or underscores. They become string keys in the document. Changing an existing schema's keys requires a host migration before `BlockView.Codec.load/2`. Defaults apply on insertion. Loading requires every declared key and rejects extras.

## Choose controls

Each field accepts `label:` and `default:`. Labels default to humanized keys. Controls appear in declaration order when the block is selected.

| Type | Inline control | Default and accepted values |
| --- | --- | --- |
| `:text` | Textarea | `""`, UTF-8 text |
| `:string` | Single-line input, or a textarea for existing multiline values | `""`, UTF-8 text |
| `:image` | URL input | `""` or an HTTPS URL with a host. Supply alt text separately in your template. |
| `:number` | Number input | `0`, integer or float. Optional inclusive `min:` and `max:` also apply on the server. |
| `:boolean` | Checkbox with hidden false value | `false`, boolean |
| `:select` | Select | First option's value, or any listed value via `default:` |

Use `field :source, :select, options: [{"Customer", "customer"}, {"Partner", "partner"}]` for an inline choice. Use `setting :alignment, options: ~w(left right)` for a select in the editor's separate settings form. The explicit `setting :alignment, :select, options: ...` works too. Both store the value in the same attributes map. Options are nonblank strings or string label/value pairs with unique values. Use `@attrs` in the template to give settings their visual effect.

Invalid declarations such as duplicate keys, unknown options, reversed bounds and out-of-range defaults raise at compile time. Declare typed defaults such as `default: 5`. Generated validation converts complete numeric strings and the strings `"true"` and `"false"` to native values on update and load. Invalid edits return string-keyed field errors and retain the last accepted document.

## Customize one part

Define overrides **after** the block declaration. The default `display/1` lists content fields with escaped values. Both `display/1` and `edit/1` receive `@attrs`, `@fields` (content descriptors), `@id`, `@block`, `@editor_id` and `@editing`. Use `@id` for the root element. Override `input/1` to replace one labeled control and delegate the rest.

```elixir
def input(%{field: %{key: "author"}} = assigns) do
  ~H"""
  <label for={@id}>{@field.label}</label>
  <input id={@id} name={@name} value={@value} autocomplete="name" />
  """
end

def input(assigns), do: super(assigns)
```

To replace all inline controls, override `edit/1`. Keep names like `attrs[quote]` and unique, scoped IDs. The editor supplies the enclosing form, event target and editor ID. Never nest forms. Use ordinary HEEx interpolation for stored text.

To add business rules, validate the full merged map first. Keep defaults valid so the registry can insert new blocks.

```elixir
@impl true
def validate(attrs) do
  with {:ok, values} <- super(attrs) do
    if String.length(values["quote"]) > 500,
      do: {:error, %{"quote" => "Use at most 500 characters"}},
      else: {:ok, values}
  end
end
```

All generated behaviour callbacks support overrides. A complete `render/1` override receives the original renderer assigns before `@attrs` and `@fields` are derived. Keep `defaults/0`, `settings/0` and `validate/1` consistent. For full control, use `use Phoenix.Component` and `@behaviour BlockView.Block` directly and implement `metadata/0`, `defaults/0`, `validate/1`, `render/1` and optionally `settings/0`. Both styles share the same registry and event path.

## From a generated card to a shared package

1. [Generate a pricing card](generator.md) in a fresh host. Add it to the same registry used to open documents, display previews and create editors.
2. Keep the generated title. Add a price, the [reusable color field](custom-fields.md) and an alignment setting as in the [finished card](https://github.com/agoodway/blockview/blob/main/vendor/demo/vendor/example_commerce/lib/example_commerce/pricing_card.ex). Render the validated attributes in HEEx.
3. Add [discovery metadata](block-metadata.md). In the demo's [gallery](http://localhost:4000/playground/gallery?type=pricing_card), search for **subscription**, edit the accent and price, then switch to Display. Phone width and Dark theme preserve the same JSON. **Try in sandbox** inserts the card in one undoable step.
4. If a previous release stored `amount`, [pin the migration](block-migrations.md) to the release that introduced `price`. The demo's [SQLite adapter](https://github.com/agoodway/blockview/blob/main/vendor/demo/lib/demo/persistence/page.ex) installs that handler alongside the existing text migration.
5. [Package the block](collections.md) with its CSS and hook. Register either the local module or the collection under the stable type, never both. The demo uses the collection.
