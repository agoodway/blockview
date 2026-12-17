import {test, expect} from "@playwright/test"
import {randomUUID} from "node:crypto"

async function tabTo(page, target) {
  await expect(target).toBeVisible()
  for (let i = 0; i < 30; i++) {
    if (await target.evaluate(el => el === document.activeElement)) return
    await page.keyboard.press("Tab")
  }
  await expect(target).toBeFocused()
}

test("keyboard alone can find, insert, edit and save a block", async ({page}) => {
  const button = name => page.getByRole("button", {name, exact: true})
  const key = name => page.keyboard.press(name)
  await page.goto("/editor/" + randomUUID())
  await page.locator(".phx-connected #main").waitFor()
  await tabTo(page, button("Add block"))
  await key("Space")
  await expect(page.getByRole("combobox", {name: "Search blocks"})).toBeFocused()
  await page.keyboard.type("heading")
  await expect(page.getByRole("option", {name: "Divider", exact: true})).toHaveCount(0)
  await expect(page.getByRole("option", {name: "Heading", exact: true})).toHaveAttribute("aria-selected", "true")
  await key("Enter")
  await expect(page.locator(".bv-writing")).toBeFocused()
  await key("Control+a")
  await page.keyboard.type("Written from the keyboard")
  await tabTo(page, button("Save"))
  await key("Enter")
  await expect(page.getByText("Saved", {exact: true})).toBeVisible()
  await page.reload()
  await expect(page.getByRole("heading", {name: "Written from the keyboard"})).toBeVisible()
})
