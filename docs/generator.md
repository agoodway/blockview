# Generate a block

From the Phoenix app that owns the editor, run the generator after compiling
dependencies. In an umbrella, run it inside the selected child app.

```sh
mix block_view.gen.block PricingCard
```

For the Mix app `:shop`, this creates two files.

- `lib/shop_web/blocks/pricing_card.ex` defines `ShopWeb.Blocks.PricingCard`
  with a title input and a read-only heading. HEEx escapes the title.
- `test/shop_web/blocks/pricing_card_test.exs` registers the block, inserts it
  into an empty document and checks that the default title renders.

Use a single PascalCase block name. The default namespace is the camelized
app name followed by `Web`. Pass `--web-module Store.Web` to generate
`Store.Web.Blocks.PricingCard` under `store/web/blocks`. The task stops if
either destination exists, preserving edits. It leaves registration to you.

Add `"pricing_card" => ShopWeb.Blocks.PricingCard` to the host's registry map.
Keep that key stable because saved documents refer to it. Run
`mix test test/shop_web/blocks/pricing_card_test.exs`. In the demo, register
the module in the playground catalog and open
`/playground/gallery?type=pricing_card` to try it.

Continue with [authoring](authoring.md) to customize the display and
[reusable fields](custom-fields.md) for shared controls.
