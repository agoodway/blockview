import {test, expect} from "@playwright/test"
import {randomUUID} from "node:crypto"

const button = (page, name) => page.getByRole("button", {name, exact: true})

test("autosave survives reload and a second tab can recover its stale draft", async ({page, context}) => {
  test.skip(process.env.BLOCK_VIEW_SQLITE !== "1", "Run with BLOCK_VIEW_SQLITE=1")
  const path = "/persistence?id=" + randomUUID()
  await page.goto(path)
  await page.locator(".phx-connected").first().waitFor()
  await button(page, "Start writing").click()
  await page.locator("#main .bv-writing").fill("Original")
  await expect(page.locator(".masthead [role=status]")).toContainText("Saved")
  await page.reload()
  await page.locator(".phx-connected").first().waitFor()
  await expect(page.locator("[data-block-id]")).toContainText("Original")

  const second = await context.newPage()
  await second.goto(path)
  await second.locator(".phx-connected").first().waitFor()
  for (const tab of [page, second]) {
    await button(tab, "Edit").click()
    await tab.getByText("Original", {exact: true}).click()
  }
  await page.locator("#main .bv-writing").fill("First tab")
  await expect(button(page, "Save now")).toBeEnabled()
  await button(page, "Save now").click()
  await expect(page.locator(".masthead [role=status]")).toContainText("Saved")
  await second.locator("#main .bv-writing").fill("Second tab")
  await expect(second.getByText(/Autosave is paused/)).toBeVisible()
  await button(second, "Export draft").click()
  const backup = JSON.parse(await second.locator("#export").inputValue())
  expect(backup.document.blocks[0].attrs.content).toBe("Second tab")
  await button(second, "Discard draft and reload").click()
  await expect(second.locator("[data-block-id]")).toContainText("First tab")
  await second.getByText("Import JSON", {exact: true}).click()
  await second.locator("#import textarea").fill('{"version":99}')
  await button(second, "Replace draft").click()
  await expect(second.getByText(/Import failed/)).toBeVisible()
  await second.reload()
  await second.locator(".phx-connected").first().waitFor()
  await expect(second.locator("[data-block-id]")).toContainText("First tab")
})
