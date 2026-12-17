import {test, expect} from "@playwright/test"
import {randomUUID} from "node:crypto"

const button = (page, name) => page.getByRole("button", {name, exact: true})
const draft = page => page.locator("#main .bv-writing")
const version = (page, number) => page.locator("#version-" + number)

test.beforeEach(() => {
  test.skip(process.env.BLOCK_VIEW_SQLITE !== "1", "Run with BLOCK_VIEW_SQLITE=1")
})

async function open(page, slug) {
  await page.goto("/persistence?id=" + slug)
  await page.locator(".phx-connected").first().waitFor()
  await expect(page.locator("#revision-history")).toBeVisible()
}

async function saved(page, revision, number) {
  await expect(page.locator(".masthead [role=status]")).toContainText(`Revision ${revision} · Saved`)
  await expect(version(page, number)).toContainText("Current draft")
}

async function read(reader, slug, expected) {
  const response = await reader.goto("/published/" + slug)
  expect(response.status()).toBe(expected ? 200 : 404)
  if (expected) {
    await reader.locator(".phx-connected").first().waitFor()
    await expect(reader.locator("#published")).toContainText(expected)
    await expect(reader.locator("body")).not.toContainText(expected === "North" ? "South" : "North")
  }
}

async function confirm(page, action, accept) {
  await button(page, action).press("Enter")
  const dialog = page.getByRole("dialog")
  const verb = action.split(" ")[0]
  await expect(dialog.getByRole("button")).toHaveText([verb, "Cancel"])
  await expect(button(dialog, "Cancel")).toBeFocused()
  await button(dialog, accept ? verb : "Cancel").press("Enter")
  await expect(dialog).toHaveCount(0)
}

async function lifecycle(author, reader, slug) {
  await open(author, slug)
  await expect(author.locator(".masthead")).toContainText("Revision 0")
  await read(reader, slug)
  await button(author, "Start writing").click()
  await draft(author).fill("North")
  await saved(author, 1, 1)
  await read(reader, slug)

  await button(author, "Publish version 1").click()
  await saved(author, 2, 1)
  await expect(version(author, 1)).toContainText("Published")
  await read(reader, slug, "North")

  await draft(author).fill("South")
  await saved(author, 3, 2)
  await expect(version(author, 1)).toContainText("Published")
  await expect(author.locator("#publication-status")).toContainText("Unpublished changes")
  await read(reader, slug, "North")

  await button(author, "Publish version 2").click()
  await saved(author, 4, 2)
  await read(reader, slug, "South")

  await author.setViewportSize({width: 375, height: 812})
  await button(author, "Preview version 1").press("Enter")
  await expect(author.locator("#history-1")).toContainText("North")
  await expect(draft(author)).toHaveText("South")
  const ids = await author.locator("[id]").evaluateAll(nodes => nodes.map(node => node.id))
  expect(new Set(ids).size).toBe(ids.length)
  expect(await author.evaluate(() => document.documentElement.scrollWidth)).toBeLessThanOrEqual(375)
  await confirm(author, "Restore version 1", false)
  await saved(author, 4, 2)
  await confirm(author, "Restore version 1", true)
  await saved(author, 5, 3)
  await expect(author.locator("#main")).toContainText("North")
  await expect(version(author, 3)).toContainText("Restored from version 1")
  await expect(version(author, 2)).toContainText("Published")
  await read(reader, slug, "South")

  await button(author, "Publish version 3").click()
  await saved(author, 6, 3)
  await read(reader, slug, "North")
  await confirm(author, "Unpublish", false)
  await saved(author, 6, 3)
  await read(reader, slug, "North")
  await confirm(author, "Unpublish", true)
  await saved(author, 7, 3)
  await expect(author.locator("#publication-status")).toContainText("Draft only")
  await read(reader, slug)
}

test("autosave and restore leave readers on the last explicit publication", async ({page, context}) => {
  await lifecycle(page, await context.newPage(), randomUUID())
})

test("a stale editor can save a private copy without replacing the original", async ({page, context}) => {
  const slug = randomUUID()
  await open(page, slug)
  await button(page, "Start writing").click()
  await draft(page).fill("North")
  await saved(page, 1, 1)

  const second = await context.newPage()
  await open(second, slug)
  await button(second, "Edit").click()
  await second.locator("#main").getByText("North", {exact: true}).click()
  await button(page, "Publish version 1").click()
  await saved(page, 2, 1)
  await draft(second).fill("South")
  await expect(second.getByText(/Autosave is paused/)).toBeVisible()
  await button(second, "Save my copy").click()
  await second.waitForURL(url => url.searchParams.has("id") && url.searchParams.get("id") !== slug)
  const copy = new URL(second.url()).searchParams.get("id")
  await saved(second, 1, 1)
  await expect(second.locator("#main")).toContainText("South")
  await expect(second.locator("#publication-status")).toContainText("Draft only")
  const reader = await context.newPage()
  await read(reader, copy)
  await read(reader, slug, "North")
  await open(page, slug)
  await saved(page, 2, 1)
  await expect(page.locator("#main")).toContainText("North")
  await expect(version(page, 2)).toHaveCount(0)
})

const phase = process.env.REVISION_RESTART_PHASE
const restartSlug = process.env.REVISION_RESTART_SLUG
if (phase && restartSlug) {
  test(`@restart ${phase} the durable history`, async ({page, context}) => {
    const reader = await context.newPage()
    if (phase === "seed") return lifecycle(page, reader, restartSlug)
    expect(phase).toBe("verify")
    await open(page, restartSlug)
    await saved(page, 7, 3)
    await expect(page.locator("#main")).toContainText("North")
    await expect(page.locator("#revision-history [id^=version-]")).toHaveCount(3)
    await expect(version(page, 3)).toContainText("Restored from version 1")
    await read(reader, restartSlug)
    for (const [number, text] of [[1, "North"], [2, "South"], [3, "North"]]) {
      await button(page, "Preview version " + number).click()
      await expect(page.locator("#history-" + number)).toContainText(text)
    }
  })
}

test("opening the live page preserves unsaved edits in the author tab", async ({page}) => {
  await open(page, randomUUID())
  await button(page, "Start writing").click()
  await draft(page).fill("North")
  await saved(page, 1, 1)
  await button(page, "Publish version 1").click()
  await saved(page, 2, 1)
  await button(page, "Turn off autosave").click()
  await draft(page).fill("South")
  await expect(page.locator(".masthead")).toContainText("Unsaved changes")
  const [reader] = await Promise.all([
    page.waitForEvent("popup", {timeout: 5000}),
    page.getByRole("link", {name: "View live page"}).click(),
  ])
  await expect(reader.locator("#published")).toContainText("North")
  await expect(draft(page)).toHaveText("South")
  await button(page, "Save now").click()
  await saved(page, 3, 2)
})

test("historical tabs can be inspected while response forms stay disabled", async ({page}) => {
  await open(page, randomUUID())
  await page.getByText("Import JSON", {exact: true}).click()
  const items = [{title: "First", body: "North"}, {title: "Second", body: "South"}]
  const blocks = [
    {id: "directions", type: "tabs", attrs: {label: "Directions", items}},
    {id: "question", type: "form", attrs: {kind: "text", prompt: "Where?", submit: "Send"}},
  ]
  await page.locator("#import textarea").fill(JSON.stringify({version: 1, blocks}))
  await button(page, "Replace draft").click()
  await saved(page, 1, 1)
  await button(page, "Preview version 1").click()
  const preview = page.locator("#history-1")
  await expect(preview.getByRole("textbox")).toBeDisabled()
  await expect(button(preview, "Send")).toBeDisabled()
  const first = preview.getByRole("tab", {name: "First"})
  await expect(first).toBeEnabled()
  await first.press("ArrowRight")
  await expect(preview.getByRole("tabpanel")).toHaveText("South")
  await expect(page.locator("#main").getByRole("tabpanel")).toHaveText("North")
})
