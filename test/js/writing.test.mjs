import assert from "node:assert/strict"
import test from "node:test"
import {markdown, writingHooks} from "../../priv/static/writing.mjs"
import {filterCatalog} from "../../priv/static/writing_menu.mjs"
import {mime, normalize, pasted, setProperties, slice, toggle} from "../../priv/static/writing_inline.mjs"

test("catalog matches every term, shortcuts only target registered types", () => {
  const quote = {type: "quote", label: "Quotation", keywords: ["citation"]}
  const catalog = [quote, {type: "heading", label: "Heading"}]
  assert.deepEqual(filterCatalog(catalog, " CITA   QUOTE "), [quote])
  assert.deepEqual(markdown(">", catalog), {type: "quote", attrs: {}})
  assert.deepEqual(markdown("######", catalog), {type: "heading", attrs: {level: "h6", content: ""}})
  for (const prefix of ["#######", "hello", "---", " >"]) assert.equal(markdown(prefix, catalog), null)
  assert.ok(writingHooks().BlockViewWriting)
})

test("adjacent marks merge and toggling the final mark restores a string", () => {
  const parts = [{text: "a🌱", marks: ["em"]}, {text: "b", marks: []}]
  const selected = slice(parts, 1, 4)
  const marked = normalize(toggle(selected, "em"))
  assert.deepEqual(marked, [{text: "🌱b", marks: ["em"]}])
  assert.equal(normalize(toggle(marked, "em")), "🌱b")
  assert.equal(normalize(slice(parts, 2, 2)), "")
})

test("malformed or mismatched clipboard metadata cannot replace visible text", () => {
  for (const value of ["{", "null", '[{"text":"other","marks":[]}]', '[{"text":"x","marks":["img"]}]']) {
    const data = {getData: type => type === mime ? value : "x"}
    assert.deepEqual(pasted(data), [{text: "x", marks: []}])
  }
})

test("Markdown list shortcuts use the collection when dedicated types are absent", () => {
  const catalog = [{type: "list"}, {type: "checklist"}]
  assert.deepEqual(markdown("1.", catalog), {type: "list", attrs: {style: "numbered"}})
  assert.deepEqual(markdown("*", catalog), {type: "list", attrs: {style: "bulleted"}})
  assert.deepEqual(markdown("[ ]", catalog), {type: "checklist", attrs: {items: [{text: "", done: false}]}})
  assert.equal(markdown("-", [...catalog, {type: "bullet_list"}]).type, "bullet_list")
})

test("inline properties can be replaced or cleared without dropping other marks", () => {
  const parts = [{text: "Hello", marks: ["strong", "color:pine", "link:https://example.org"]}]
  const updated = normalize(setProperties(parts, {color: "brick", highlight: "pine", link: null}))
  assert.deepEqual(updated, [{text: "Hello", marks: ["strong", "color:brick", "highlight:pine"]}])
  assert.deepEqual(normalize(setProperties(updated, {color: null, highlight: null})), [{text: "Hello", marks: ["strong"]}])
})

test("only validated links and named colors pass through the inline clipboard", () => {
  function paste(marks) {
    return pasted({getData: type => type === mime ? JSON.stringify([{text: "Hello", marks}]) : "Hello"})
  }
  const encoded = ["link:https://example.org/K%C3%B6ln?x=1&y=2#city"]
  assert.deepEqual(paste(encoded), [{text: "Hello", marks: encoded}])
  const safe = ["u", "link:https://example.org", "color:pine", "highlight:ochre"]
  assert.deepEqual(paste(safe), [{text: "Hello", marks: safe}])
  for (const marks of [["link:https://example.org/Köln"], ["link:https://example.org/a|b"], ["link:javascript:alert(1)"], ["link:https://user@example.org"], ["color:red"],
    ["color:pine", "color:plum"], ["link:https://example.org", "link:https://example.com"]]) {
    assert.deepEqual(paste(marks), [{text: "Hello", marks: []}])
  }
})

test("superscript and subscript replace each other without losing other marks", () => {
  const initial = [{text: "2", marks: ["strong", "sub"]}]
  const raised = normalize(toggle(initial, "sup"))
  assert.deepEqual(raised, [{text: "2", marks: ["strong", "sup"]}])
  assert.deepEqual(normalize(toggle(raised, "sub")), initial)
})
