import { test, expect } from "@playwright/test"
import { randomUUID } from "node:crypto"

const button = (within, name) => within.getByRole("button", { name, exact: true })

test("undo refreshes focused inputs, restores order and tracks the saved baseline", async ({page}) => {
  await page.goto("/editor/" + randomUUID())
  await page.locator(".phx-connected").first().waitFor()
  await button(page, "Start writing").click()
  const field = page.locator(".bv-writing")
  await expect(field).toBeFocused()
  await field.pressSequentially("Title")
  await field.press("Control+z")
  await expect(field).toHaveText("")
  await expect(field).toBeFocused()
  await field.press("Control+Shift+z")
  await expect(field).toHaveText("Title")
  await expect(field).toBeFocused()
  await button(page, "Save").click()
  await expect(page.getByText("Saved", {exact: true})).toBeVisible()
  await expect(page.getByText("Unsaved changes")).toHaveCount(0)
  await button(page, "Block actions").click()
  await button(page, "Add text").click()
  const rows = page.locator("[data-block-id]")
  await expect(rows).toHaveCount(2)
  await rows.last().locator("[data-bv-grip]").press("Alt+Shift+ArrowUp")
  await expect(rows.first().locator(".bv-writing")).toBeVisible()
  await button(page, "Undo").click()
  await expect(rows.last().locator(".bv-writing")).toBeFocused()
  await field.press("Control+z")
  await expect(rows).toHaveCount(1)
  await expect(field).toHaveText("Title")
  await expect(page.getByText("Unsaved changes")).toHaveCount(0)
})

test("range selection, native clipboard and shortcuts stay scoped to one editor", async ({page}) => {
  await page.goto("/two-editors")
  await page.locator(".phx-connected").first().waitFor()
  const left = page.locator("#sheet-left")
  const right = page.locator("#sheet-right")
  const rows = left.locator("[data-block-id]")
  await rows.last().locator(".bv-text").click()
  await left.locator(".bv-writing").fill("Second")
  await rows.first().hover()
  await rows.first().locator("[data-bv-grip]").click({modifiers: ["Shift"]})
  await expect(left.getByText("2 selected")).toBeVisible()
  await expect(left.locator('[data-selected=true]')).toHaveCount(2)
  await expect(rows.first().locator("[data-bv-grip]")).toBeFocused()
  await page.keyboard.press("Control+x")
  await expect(rows).toHaveCount(0)
  await expect(button(left, "Add block")).toBeFocused()
  await page.keyboard.press("Control+v")
  await expect(rows).toHaveCount(2)
  await expect(rows.first()).toContainText("The morning ferry")
  await expect(left.locator(".bv-writing")).toHaveText("Second")
  await expect(left.locator(".bv-writing")).toBeFocused()
  await expect(right.locator("[data-block-id]")).toHaveCount(2)
  await expect(button(right, "Undo")).toBeDisabled()
  await button(right, "Block actions").click()
  await expect(button(right, "Paste blocks")).toBeDisabled()
  await page.keyboard.press("Escape")
  await left.locator(".bv-writing").focus()
  await left.locator(".bv-writing").press("Control+z")
  await expect(rows).toHaveCount(0)
  await expect(button(left, "Add block")).toBeFocused()
  await page.keyboard.press("Control+y")
  await expect(rows).toHaveCount(2)
})

test("native paste sends the original JSON with exact large integers", async ({page}) => {
  const sent = []
  page.on("websocket", socket => socket.on("framesent", ({payload}) => {
    if (typeof payload !== "string") return
    const [, , , kind, data] = JSON.parse(payload)
    if (kind === "event" && data.event === "block_view:paste") sent.push(data.value)
  }))
  await page.goto("/two-editors")
  await page.locator(".phx-connected").first().waitFor()
  const raw = '{"version":1,"blocks":[{"id":"a","type":"reference","attrs":{"id":9007199254740993}}]}'
  await page.locator("#left").evaluate((el, raw) => {
    const clipboardData = new DataTransfer()
    clipboardData.setData("application/x-blockview+json", raw)
    el.dispatchEvent(new ClipboardEvent("paste", {clipboardData, bubbles: true, cancelable: true}))
  }, raw)
  await expect.poll(() => sent).toEqual([{editor_id: "left", data_json: raw}])
})

test("rejects hostile structured paste and leaves native text selection alone", async ({page}) => {
  await page.goto("/two-editors")
  await page.locator(".phx-connected").first().waitFor()
  const left = page.locator("#sheet-left")
  const original = await left.locator(".bv-text").innerText()
  await left.locator(".bv-text").click()
  const text = left.locator(".bv-writing")
  await expect(text).toBeFocused()
  await text.press("Control+a")
  await text.press("Control+c")
  await expect(left.locator('[phx-click="block_view:paste"]')).toBeDisabled()
  await expect(text).toBeFocused()
  await text.press("ArrowRight")
  await left.locator("[aria-current=true] [data-bv-grip]").focus()
  await page.keyboard.press("Control+c")
  await button(left, "Block actions").click()
  await expect(button(left, "Paste blocks")).toBeEnabled()
  await button(left, "Paste blocks").evaluate(button => {
    const clipboardData = new DataTransfer()
    clipboardData.setData("text/html", "<img src=x onerror=alert(1)>")
    clipboardData.setData("application/x-blockview+json", JSON.stringify({
      version: 1,
      blocks: [
        {id: "first", type: "text", attrs: {content: "Partial paste"}},
        {id: "bad", type: "image", attrs: {
          url: "javascript:alert(1)", alt: "", caption: "", size: "medium", alignment: "center",
        }},
      ],
    }))
    button.dispatchEvent(new ClipboardEvent("paste", {clipboardData, bubbles: true, cancelable: true}))
  })
  await expect(left.getByRole("alert")).toContainText("Invalid clipboard")
  await expect(left.locator("[data-block-id]")).toHaveCount(2)
  await expect(button(left, "Undo")).toBeDisabled()
  await button(left, "Paste blocks").click()
  await expect(left.locator("[data-block-id]")).toHaveCount(3)
  await expect(text).toHaveText(original)
})
