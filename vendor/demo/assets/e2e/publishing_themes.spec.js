import {test, expect} from "@playwright/test"

const readers = {
  open: "Open Margin",
  editorial: "Editorial",
  docs: "Documentation",
  marketing: "Marketing",
  minimal: "Minimal",
  app: "Application-defined",
  headless: "Headless",
}
const allReaders = text => Object.keys(readers).map(() => text)
const published = (page, id) => page.locator(`[id^="reader-"][id$="-content-${id}"]`)

async function openThemes(page, width = 1440) {
  await page.setViewportSize({width, height: 900})
  const response = await page.goto("/playground/themes")
  expect(response.status()).toBe(200)
  await expect(page.locator(".phx-connected #theme-draft")).toBeVisible()
}

async function uniqueIds(page) {
  const ids = await page.locator("[id]").evaluateAll(nodes => nodes.map(node => node.id))
  expect(new Set(ids).size).toBe(ids.length)
}

function typography(heading) {
  return heading.evaluate(node => {
    const {fontFamily, fontSize, fontWeight, lineHeight} = getComputedStyle(node)
    return {fontFamily, fontSize, fontWeight, lineHeight}
  })
}

test("heading and nested edits, undo and selection stay in sync with seven readers", async ({page}) => {
  await openThemes(page)
  const draft = page.locator("#theme-draft")
  const title = draft.locator(".bv-heading")
  const originalTitle = await title.innerText()
  const initialStyle = await typography(title)
  const editorial = await typography(page.locator("#reader-editorial-content-heading"))
  expect(await typography(page.locator("#reader-docs-content-heading"))).not.toEqual(editorial)
  await expect(page.locator("[data-publication-figure]")).toHaveCount(1)
  await expect(page.locator("#reader-app [data-publication-figure]")).toBeVisible()
  await expect(page.locator("#theme-draft [data-publication-figure]")).toHaveCount(0)
  await expect(page.locator('figure.bv-image[id^="reader-"]')).toHaveCount(6)

  await title.click()
  const heading = draft.locator('[data-block-id="heading"] .bv-writing')
  await expect(heading).toBeFocused()
  await heading.fill("Across the sound")
  await expect(published(page, "heading")).toHaveText(allReaders("Across the sound"))
  await expect(heading).toBeFocused()

  await heading.press("Control+z")
  await expect(published(page, "heading")).toHaveText(allReaders(originalTitle))
  await heading.press("Control+Shift+z")
  await expect(published(page, "heading")).toHaveText(allReaders("Across the sound"))

  const nested = draft.locator('[data-block-id="nested"]')
  const original = await nested.locator(".bv-text").innerText()
  await nested.locator(".bv-text").click()
  const field = nested.locator(".bv-writing")
  await expect(field).toBeFocused()
  await field.fill("A distant ferry")
  const paragraphs = published(page, "nested")
  await expect(paragraphs).toHaveText(allReaders("A distant ferry"))
  await expect(field).toBeFocused()
  await field.press("Control+z")
  await expect(paragraphs).toHaveText(allReaders(original))
  await expect(field).toHaveText(original)
  await expect(field).toBeFocused()
  await expect(published(page, "heading")).toHaveText(allReaders("Across the sound"))

  await field.press("Control+a")
  await field.press("Control+b")
  await expect(paragraphs.locator("strong")).toHaveText(allReaders(original))
  await expect(field).toBeFocused()
  expect(await page.evaluate(() => getSelection().toString())).toBe(original)
  expect(await typography(title)).toEqual(initialStyle)
  await uniqueIds(page)
})

test("headless headings and photos match plain HTML with editor styles loaded", async ({page}) => {
  await openThemes(page)
  const plain = page.locator('#reader-headless[data-bv-reader="headless"]')
  const control = page.locator("#unstyled-sample")
  await plain.evaluate(async root => {
    const sample = document.createElement("div")
    sample.id = "unstyled-sample"
    const title = document.createElement("h1")
    title.textContent = root.querySelector("h1").textContent
    const figure = document.createElement("figure")
    const image = root.querySelector("img").cloneNode()
    figure.append(image)
    sample.append(title, figure)
    root.after(sample)
    await image.decode()
  })
  const size = image => image.evaluate(node => {
    const {width, height, maxWidth} = getComputedStyle(node)
    return {width, height, maxWidth}
  })
  expect(await typography(plain.locator("h1"))).toEqual(await typography(control.locator("h1")))
  expect(await size(plain.locator("img"))).toEqual(await size(control.locator("img")))
})

test("tabs, Cheers and submission receipts stay local through an edit", async ({page}) => {
  await openThemes(page)
  const reader = page.locator("#reader-headless")
  await reader.getByRole("tab", {name: "Trail"}).click()
  await expect(page.locator("#panel-draft")).toBeInViewport()
  await reader.getByRole("button", {name: "Cheer"}).click()
  await expect(reader.locator("output")).toHaveText("1 cheers")
  const form = reader.locator("form")
  await form.getByRole("textbox").fill("Where is the ferry?")
  await form.getByRole("button").click()
  await expect(page.locator("#panel-headless")).toContainText("Response received")
  await expect(page.getByText(/Response received/)).toHaveCount(1)

  const draft = page.locator("#theme-draft")
  await draft.locator('[data-block-id="text"] .bv-text').click()
  await draft.locator(".bv-writing").fill("Another route")
  await expect(published(page, "text")).toHaveText(allReaders("Another route"))
  for (const key of Object.keys(readers)) {
    const pane = page.locator("#reader-" + key)
    const active = key === "headless"
    await expect(pane.getByRole("tabpanel", {name: active ? "Trail" : "Ferry"})).toBeVisible()
    await expect(pane.locator("output")).toHaveText(active ? "1 cheers" : "0 cheers")
  }
  await expect(draft.locator("output")).toHaveText("0 cheers")
  await uniqueIds(page)
})

test("phone layout displays every labeled preview without horizontal scrolling", async ({page}) => {
  await openThemes(page, 375)
  for (const [key, label] of Object.entries(readers)) {
    await expect(page.locator("#panel-" + key).getByRole("heading", {name: label, exact: true})).toBeVisible()
    await expect(page.locator("#reader-" + key)).toBeVisible()
  }
  expect(await page.evaluate(() => document.documentElement.scrollWidth)).toBeLessThanOrEqual(375)
})

test("editors with matching block IDs keep separate undo histories", async ({page}) => {
  await page.goto("/two-editors")
  await expect(page.locator(".phx-connected #left")).toBeVisible()
  const left = page.locator("#sheet-left")
  const right = page.locator("#sheet-right")
  const original = await left.locator(".bv-text").innerText()
  await right.locator(".bv-text").click()
  await right.locator(".bv-writing").fill("Right draft")
  await left.locator(".bv-text").click()
  await left.locator(".bv-writing").fill("Left draft")
  await left.getByRole("button", {name: "Undo", exact: true}).click()
  await expect(left.locator(".bv-writing")).toHaveText(original)
  await expect(right.locator(".bv-writing")).toHaveText("Right draft")
  await uniqueIds(page)
})
