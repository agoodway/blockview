import assert from "node:assert/strict"
import test from "node:test"
import {filterCatalog} from "../../priv/static/writing_menu.mjs"

test("picker and slash search match each word across public metadata", () => {
  const card = {type: "pricing_card", label: "Pricing card", category: "Commerce",
    description: "Show a plan", keywords: ["subscription"]}
  for (const query of ["", "  ", "  SUBSCRIPTION   commerce ", "pricing_ PLAN", "card"]) {
    assert.deepEqual(filterCatalog([card], query), [card])
  }
  assert.deepEqual(filterCatalog([card], "card custom"), [])
})
