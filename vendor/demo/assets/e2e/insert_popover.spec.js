import {test, expect} from "@playwright/test"
import {randomUUID} from "node:crypto"

test("a block's insert button opens an anchored popover, the toolbar opens the full picker", async ({page}) => {
  const errors = []
  page.on("pageerror", error => errors.push(error.message))
  await page.setViewportSize({width: 1100, height: 760})
  await page.goto("/editor/" + randomUUID())
  const editor = page.locator(".phx-connected #main[data-block-view]")
  await editor.getByRole("button", {name: "Start writing", exact: true}).click()
  await editor.locator(".bv-writing").fill("First")
  await page.keyboard.press("Escape")
  const row = editor.locator("[data-block-id]").first()
  const picker = editor.locator(".bv-picker")
  const plus = row.getByRole("button", {name: "Insert after Text"})

  await row.hover()
  await plus.click()
  await expect(picker).toHaveAttribute("data-anchored", "")
  expect(await picker.evaluate(dialog => dialog.open && !dialog.matches(":modal"))).toBe(true)
  await expect(picker.getByRole("combobox", {name: "Search blocks"})).toBeFocused()
  const [rowBox, pickerBox] = [await row.boundingBox(), await picker.boundingBox()]
  expect(pickerBox.y).toBeGreaterThanOrEqual(rowBox.y + rowBox.height)
  await expect(picker.locator(".bv-categories")).toBeHidden()

  await page.keyboard.press("Escape")
  await expect(picker).toHaveCount(0)
  await expect(plus).toBeFocused()

  await row.hover()
  await plus.click()
  await expect(picker.getByRole("combobox", {name: "Search blocks"})).toBeFocused()
  await page.keyboard.type("quote")
  await page.keyboard.press("Enter")
  await expect(editor.locator("[data-block-type=quote]")).toHaveCount(1)

  await editor.locator("[id^=bv-add-]").click()
  expect(await picker.evaluate(dialog => dialog.matches(":modal"))).toBe(true)
  await expect(picker).not.toHaveAttribute("data-anchored")
  await page.keyboard.press("Escape")
  expect(errors).toEqual([])
})
