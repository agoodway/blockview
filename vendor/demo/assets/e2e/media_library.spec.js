import {test, expect} from "@playwright/test"
import {randomUUID} from "node:crypto"
import {readFileSync} from "node:fs"
import path from "node:path"

const button = (scope, name) => scope.getByRole("button", {name, exact: true})

test("library paginates assets and reuses one in a single undo step", async ({page}) => {
  test.skip(process.env.BLOCK_VIEW_SQLITE !== "1", "Requires SQLite storage")
  test.setTimeout(90_000)
  const buffer = readFileSync(path.join(__dirname, "../../test/fixtures/media/blue.png"))
  await page.goto("/persistence?id=" + randomUUID())
  await page.locator(".phx-connected").first().waitFor()
  const editor = page.locator("#main")
  await button(editor, "Start writing").click()
  const image = editor.locator("article img")
  const input = editor.locator("[data-bv-media-input]")
  const add = async () => {
    await button(editor, "Add block").click()
    await button(editor, "Upload media").click()
  }
  await add()
  let original
  for (let index = 0; index <= 20; index++) {
    if (index) await editor.locator("[data-bv-media-action=replace]").click()
    await input.setInputFiles({name: `coast-${index}.png`, mimeType: "image/png", buffer})
    await expect(editor.locator("[data-bv-media-panel]")).toHaveCount(0)
    await expect(image).toHaveAttribute("src", /media\/author/)
    if (!index) original = await image.getAttribute("src")
  }

  await add()
  await button(editor, "Media library").click()
  const library = editor.locator("[data-bv-media-library]")
  const items = library.locator("li button")
  await expect(items).toHaveCount(20)
  const names = await items.allTextContents()
  await button(library, "Next page").press("Enter")
  await expect(items).toHaveCount(1)
  expect(new Set(names.concat(await items.allTextContents())).size).toBe(21)
  await library.getByLabel("Search media").fill("COAST-0.")
  await expect(button(library, "Previous page")).toHaveCount(0)
  await button(library, "coast-0.png").press("Enter")
  await expect(image).toHaveCount(2)
  await expect(image.last()).toHaveAttribute("src", original)
  await button(editor, "Undo").click()
  await expect(image).toHaveCount(1)
  await expect(image).not.toHaveAttribute("src", original)
  await button(editor, "Add block").click()
  await editor.getByRole("option", {name: "Image", exact: true}).click()
  await button(editor.locator(".bv-media-drop"), "Media library").click()
  await library.getByLabel("Search media").fill("coast-0.")
  await expect(items).toHaveCount(1)
  await items.first().click()
  await expect(image).toHaveCount(2)
  await expect(image.last()).toHaveAttribute("src", original)
  await expect(editor.locator(".bv-media-drop")).toHaveCount(0)
})
