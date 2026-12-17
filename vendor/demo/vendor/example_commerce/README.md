# ExampleCommerce

A standalone BlockView collection used by the Phoenix demo. From the BlockView repository root run

```sh
export BLOCK_VIEW_PATH="$PWD"
cd vendor/demo/vendor/example_commerce
mix deps.get --check-locked
mix test
```

For a local package build use `env -u BLOCK_VIEW_PATH mix hex.build`. The release dependency uses the BlockView version requirement. No publication is needed to run the demo.

Compared with a generated PricingCard, this example adds a validated color field, an alignment setting, a price, discovery metadata and a migration from amount. Register ExampleCommerce in BlockView.Collection.compose/1. The host serves /images/pricing-card.svg and imports priv/static/card.css and the cardHooks factory from priv/static/card.mjs. Copy price is progressively enabled when the browser provides clipboard access.
