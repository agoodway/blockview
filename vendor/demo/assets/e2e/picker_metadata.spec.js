import {test, expect} from "@playwright/test"
import {randomUUID} from "node:crypto"

test("keyboard insertion matches across category and description", async ({page}) => {
  await page.goto("/editor/" + randomUUID())
  await page.locator(".phx-connected #main").waitFor()
  await page.getByRole("button", {name: "Add block", exact: true}).click()
  const query = page.getByRole("combobox", {name: "Search blocks"})
  await query.fill("TITLE   core")
  await expect(page.getByRole("option", {name: "Heading", exact: true})).toHaveAttribute("aria-selected", "true")
  await query.press("Enter")
  await expect(page.getByRole("textbox", {name: "Heading", exact: true})).toBeFocused()
})

test("slash search uses the same category and description terms", async ({page}) => {
  await page.goto("/editor/" + randomUUID())
  await page.locator(".phx-connected #main").waitFor()
  await page.getByRole("button", {name: "Start writing", exact: true}).click()
  await expect(page.getByRole("textbox", {name: "Text", exact: true})).toBeFocused()
  await page.keyboard.type("/TITLE   core")
  const heading = page.getByRole("option", {name: "Heading", exact: true})
  await expect(heading).toHaveAttribute("aria-selected", "true")
  await expect(heading).toContainText("Section title")
  await page.keyboard.press("Enter")
  await expect(page.getByRole("textbox", {name: "Heading", exact: true})).toBeFocused()
})
