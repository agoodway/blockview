import test from "node:test"
import assert from "node:assert/strict"
import {fileTransfer, mediaIntent} from "../../priv/static/media_picker.mjs"

test("preserves non-file rich text, block clipboard and sortable drag events", () => {
  for (const type of ["text/plain", "text/html", "application/x-blockview+json", "application/x-block-view-inline+json"]) {
    assert.equal(fileTransfer({types: [type], files: []}), null)
  }
  assert.equal(fileTransfer(null), null)
})

test("one file wins over pasted text, multiple files cannot silently truncate", () => {
  const file = {name: "test.jpg"}
  const types = ["Files", "text/plain"]
  assert.deepEqual(fileTransfer({types, files: [file]}), {file})
  assert.deepEqual(fileTransfer({types, files: [file,file]}), {error: "multiple"})
})

test("drop replaces an image, paste and other drops insert after the intended block", () => {
  const row = {blockId: "photo", blockType: "image"}
  assert.deepEqual(mediaIntent("drop", row), {intent: "replace", block_id: "photo"})
  assert.deepEqual(mediaIntent("paste", row), {intent: "insert_after", block_id: "photo"})
  assert.deepEqual(mediaIntent("drop", {...row, blockType: "text"}), {intent: "insert_after", block_id: "photo"})
  assert.deepEqual(mediaIntent("drop"), {intent: "insert_after", block_id: null})
})
