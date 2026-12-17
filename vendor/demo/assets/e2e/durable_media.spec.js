import {test, expect} from "@playwright/test"
import {randomUUID} from "node:crypto"
import {readFileSync} from "node:fs"
import path from "node:path"

const button = (scope, name) => scope.getByRole("button", {name, exact: true})
const fixture = name => path.join(__dirname, "../../test/fixtures/media", name)
const phase = process.env.MEDIA_RESTART_PHASE

test.beforeEach(() => {
  test.skip(process.env.BLOCK_VIEW_SQLITE !== "1", "Requires SQLite storage")
})

async function upload(page, file, action = "Upload media") {
  const editor = page.locator("#main")
  if (action === "Upload media") await button(editor, "Add block").click()
  await button(editor, action).click()
  await editor.locator("[data-bv-media-input]").setInputFiles(typeof file === "string" ? fixture(file) : file)
  await expect(editor.locator("[data-bv-media-applied]")).toHaveCount(1)
}

async function bytes(page, selector, name) {
  const img = page.locator(selector + " img")
  await expect(img).toHaveAttribute("src", /^\/media\//)
  const url = await img.getAttribute("src")
  const response = await page.request.get(url)
  expect(response.status()).toBe(200)
  expect(await response.body()).toEqual(readFileSync(fixture(name)))
  return url
}

async function confirm(page, selector) {
  await page.locator(selector).click()
  await page.locator("#revision-confirm [data-confirm]").click()
}

test("draft media, versions and public bytes across publication changes", async ({page: author, browser, baseURL}) => {
  const slug = process.env.MEDIA_RESTART_SLUG || randomUUID()
  const reader = await browser.newPage({baseURL})
  await author.goto("/persistence?id=" + slug)
  await author.locator(".phx-connected").first().waitFor()
  await expect(author.locator("#main [data-bv-media-picker]")).toHaveCount(0)
  if (phase !== "after") {
    await button(author, "Turn off autosave").click()
    await button(author, "Start writing").click()
    await upload(author, "blue.png")
    await author.getByLabel("Alt text", {exact: true}).fill("Northern coast")
    await author.getByLabel("Caption", {exact: true}).fill("A first view")
    await expect(author.locator("#main img")).toHaveAttribute("alt", "Northern coast")
    const privateUrl = await bytes(author, "#main", "blue.png")
    expect((await reader.request.get(privateUrl)).status()).toBe(404)
    await author.locator("#save").click()
    await button(author, "Publish version 1").click()
    await expect(author.locator("#live-page")).toBeVisible()
    await upload(author, "blue.jpg", "Replace file")
    await expect(author.locator("#main img")).toHaveAttribute("alt", "Northern coast")
    await expect(author.getByLabel("Caption", {exact: true})).toHaveValue("A first view")
    await author.locator("#save").click()
    await expect(author.locator("#version-2")).toContainText("Current draft")
  }
  const second = await bytes(author, "#main", "blue.jpg")
  await reader.goto("/published/" + slug)
  await expect(reader.locator("#published [data-bv-media-picker]")).toHaveCount(0)
  const oldPublicURL = await bytes(reader, "#published", "blue.png")
  expect((await reader.request.get("/media/public/" + slug + "/" + second.split("/").at(-2))).status()).toBe(404)
  if (phase === "before") return reader.close()

  for (const [version, name] of [[2, "blue.jpg"], [1, "blue.png"]]) {
    await author.locator("#preview-" + version).click()
    await bytes(author, "#history-" + version, name)
  }
  await confirm(author, "#restore-1")
  await expect(author.locator("#version-3")).toContainText("Current draft")
  await bytes(author, "#main", "blue.png")
  await button(author, "Edit").click()
  await author.locator("#main img").click()
  await button(author.locator("#main"), "Remove").click()
  await expect(author.locator("#main img")).toHaveCount(0)
  await button(author.locator("#main"), "Undo").click()
  await bytes(author, "#main", "blue.png")
  await button(author, "Publish version 3").click()
  await expect(author.locator("#version-3")).toContainText("Published")
  await confirm(author, "#unpublish")
  await expect(author.locator("#publication-status")).toContainText("Draft only")
  expect((await reader.request.get(oldPublicURL)).status()).toBe(404)
  await bytes(author, "#main", "blue.png")
  await reader.close()
})

test("players, download and gallery persist references without delivery links", async ({page}) => {
  await page.goto("/persistence?id=" + randomUUID())
  await page.locator(".phx-connected").first().waitFor()
  await button(page, "Start writing").click()
  await upload(page, "tone.wav")
  await upload(page, "blue.mp4")
  const pdf = {name: "sample.pdf", mimeType: "application/pdf", buffer: Buffer.from("%PDF-1.4\n%%EOF\n")}
  await upload(page, pdf)
  await button(page, "Add block").click()
  await page.getByRole("option", {name: "Gallery", exact: true}).click()
  await upload(page, "blue.png", "Add photo")
  await button(page, "Export draft").click()
  const json = await page.locator("#export").inputValue()
  expect(json.match(/"asset_id"/g)).toHaveLength(4)
  expect(json).not.toContain("/media/")
  await expect(page.locator("#publish")).toBeEnabled()
  await page.reload()
  await bytes(page, "#main", "blue.png")
  for (const [selector, attr, content] of [["audio", "src", readFileSync(fixture("tone.wav"))], ["video", "src", readFileSync(fixture("blue.mp4"))], ["a[download]", "href", pdf.buffer]]) {
    const url = await page.locator("#main " + selector).getAttribute(attr)
    expect(await (await page.request.get(url)).body()).toEqual(content)
  }
})

test("expired preview shows a placeholder and recovers without editing the source", async ({page}) => {
  await page.goto("/persistence?id=" + randomUUID())
  await page.locator(".phx-connected").first().waitFor()
  await button(page, "Start writing").click()
  await upload(page, "blue.png")
  await expect(page.locator("#publish")).toBeEnabled()
  await page.route("**/media/author/**", route => route.fulfill({status: 404}))
  await page.reload()
  await page.locator(".phx-connected").first().waitFor()
  await expect(page.locator("#main").getByText("Unavailable media")).toBeVisible()
  await page.unroute("**/media/author/**")
  await page.reload()
  await expect(page.locator("#main img")).toHaveJSProperty("naturalWidth", 2)
})
