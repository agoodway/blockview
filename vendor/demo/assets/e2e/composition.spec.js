import {test, expect} from "@playwright/test"
import {randomUUID} from "node:crypto"

const button = (page, name) => page.getByRole("button", {name, exact: true})

async function section(page, path) {
  await page.goto(path)
  await page.locator(".phx-connected #main").waitFor()
  await button(page, "Add block").click()
  await page.getByRole("option", {name: "Section", exact: true}).click()
  await expect(page.locator('[data-layout="section"]')).toBeVisible()
}

async function insertChild(page, type) {
  const form = page.locator('form[phx-value-slot="content"]')
  await form.locator("select").selectOption(type)
  await button(form, "Add").click()
  await expect(page.locator('[data-block-type="' + type + '"]')).toHaveCount(1)
}

test("nested formatted text survives split, history, autosave and SQLite reload", async ({page}) => {
  test.skip(process.env.BLOCK_VIEW_SQLITE !== "1", "Run with BLOCK_VIEW_SQLITE=1")
  await section(page, "/persistence?id=" + randomUUID())
  await insertChild(page, "text")
  const field = page.locator(".bv-writing")
  await expect(field).toBeFocused()
  await page.keyboard.type("Abcd")
  await field.press("Control+a")
  await field.press("Control+b")
  await expect(field.locator("strong")).toHaveText("Abcd")
  await field.press("Home")
  await field.press("ArrowRight")
  await field.press("Enter")
  await expect(field.locator("strong")).toHaveText("bcd")
  await field.press("Control+z")
  await expect(field.locator("strong")).toHaveText("Abcd")
  await expect(field).toBeFocused()
  await field.press("Control+Shift+z")
  await expect(field.locator("strong")).toHaveText("bcd")
  await expect(page.locator("header [role=status]")).toContainText("Saved")
  await page.reload()
  await expect(page.locator('[data-layout=section] strong')).toHaveText(["A", "bcd"])
  await button(page, "Export draft").click()
  const {document} = JSON.parse(await page.locator("#export").inputValue())
  expect(document.version).toBe(2)
  expect(document.blocks[0].slots.content).toHaveLength(2)
})

test("saved nested forms work in preview without editor controls", async ({page}) => {
  await section(page, "/editor/" + randomUUID())
  await insertChild(page, "form")
  await page.getByLabel("Question", {exact: true}).fill("What did you learn?")
  await button(page, "Save").click()
  await expect(page.getByText("Saved", {exact: true})).toBeVisible()
  const opened = page.waitForEvent("popup")
  await page.getByRole("link", {name: "Preview"}).click()
  const preview = await opened
  await preview.locator(".phx-connected").first().waitFor()
  await preview.getByRole("textbox", {name: "What did you learn?"}).fill("Layout editing")
  await button(preview, "Send").click()
  await expect(preview.getByRole("status")).toContainText("Response received")
  await expect(preview.locator("[data-bv-grip], .bv-actions, [data-editing=true]")).toHaveCount(0)
  await expect(page.getByLabel("Question", {exact: true})).toHaveValue("What did you learn?")
})
