import {test, expect} from "@playwright/test"

const button = (scope, name) => scope.getByRole("button", {name, exact: true})
const row = (page, id) => page.locator("#" + id + "-row-photo")

async function transfer(target, type, names) {
  await target.evaluate((el, {type, names}) => {
    const data = new DataTransfer()
    data.setData("text/plain", "clipboard text")
    for (const name of names) {
      data.items.add(new File(["fixture"], name, {type: name.endsWith(".png") ? "image/png" : "application/pdf"}))
    }
    const init = {bubbles: true, cancelable: true}
    el.dispatchEvent(type === "drop"
      ? new DragEvent(type, {...init, dataTransfer: data})
      : new ClipboardEvent(type, {...init, clipboardData: data}))
  }, {type, names})
}

test.beforeEach(async ({page}) => {
  test.skip(process.env.BLOCK_VIEW_MEDIA_TEST !== "1", "Requires test-only pair route")
  await page.route("https://example.org/**", route => route.fulfill({status: 204}))
  await page.goto("/__test/media-pair")
  await page.locator(".phx-connected").first().waitFor()
})

test("simultaneous drop and paste keep targets and undo histories independent", async ({page}) => {
  const left = row(page, "left")
  const right = page.locator("#right-row-a .bv-writing")
  await transfer(left, "drop", ["left.png"])
  await expect(button(page, "Finish left")).toBeVisible()
  await page.locator("#right-content-a").click()
  await right.click()
  await transfer(right, "paste", ["right.png"])
  await button(page, "Finish right").click()
  await expect(page.locator("#right-row-a + article img")).toHaveAttribute("src", "https://example.org/right/image")
  await expect(page.locator("#right-row-a")).not.toContainText("clipboard text")
  await expect(left.locator("img")).toHaveCount(0)
  await page.locator("#left-content-a").click()
  await button(page, "Finish left").click()
  await expect(left).toBeFocused()
  await expect(left.locator("img")).toHaveAttribute("src", "https://example.org/left/image")
  await button(page.locator("#left"), "Undo").click()
  await expect(left.locator("img")).toHaveCount(0)
  await expect(page.locator("#right img")).toHaveCount(1)
})

test("multiple files are rejected, text still pastes and dropped PDF inserts once", async ({page}) => {
  const field = page.locator("#left-row-a .bv-writing")
  await page.locator("#left-content-a").click()
  await field.click()
  await transfer(field, "paste", ["a.png", "b.png"])
  await expect(page.locator("#left [data-bv-media-status]")).toContainText("one file")
  await expect(page.locator("[data-bv-media-input]")).toHaveCount(0)
  await transfer(field, "paste", [])
  await expect(field).toContainText("clipboard text")
  await transfer(field, "drop", ["a.pdf"])
  await button(page, "Finish left").click()
  await expect(page.locator("#left-row-a + article a[download]")).toHaveAttribute("href", "https://example.org/left/file")
})

test("mobile image chooser returns focus on cancellation", async ({page}) => {
  await page.setViewportSize({width: 375, height: 812})
  const choose = button(row(page, "left"), "Choose file")
  await row(page, "left").locator(".bv-content").click()
  const picker = page.waitForEvent("filechooser")
  await choose.click()
  const chooser = await picker
  await chooser.element().dispatchEvent("cancel")
  await expect(page.locator("#left [data-bv-media-input]")).toHaveCount(0)
  await expect(button(page, "Media library")).toHaveCount(0)
  await expect(page.locator("#left [data-bv-media-panel]")).toHaveCount(0)
  await expect(choose).toBeFocused()
  await expect(page.locator("#right [data-bv-media-panel]")).toHaveCount(0)
})
