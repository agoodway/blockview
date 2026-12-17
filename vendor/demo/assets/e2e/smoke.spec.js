const { test, expect } = require("@playwright/test")

test("the demo loads BlockView and handles a connected click", async ({ page }) => {
  const errors = []
  page.on("pageerror", error => errors.push(error))

  await page.goto("/smoke")
  await expect(page.locator("#version")).toHaveText(/BlockView \d+\./)
  await expect(page.locator("#count")).toHaveText("0")
  await page.locator(".phx-connected #ping").click()
  await expect(page.locator("#count")).toHaveText("1")
  expect(errors).toEqual([])
})
