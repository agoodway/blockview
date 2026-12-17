import {test, expect} from "@playwright/test"

const button = (within, name) => within.getByRole("button", {name, exact: true})

test("checklist edits survive form submissions on a narrow screen", async ({page}) => {
  await page.setViewportSize({width: 360, height: 800})
  await page.goto("/writing-blocks")
  await page.locator(".phx-connected").first().waitFor()
  const row = page.locator('[data-block-id="checklist"]')
  await button(page, "Edit").click()
  await row.locator("ul").click()
  await row.getByLabel("Task 2 done").press("Space")
  await button(row, "Add task").click()
  await row.getByRole("textbox", {name: "Task 3"}).fill("Write a draft")
  await button(row, "Remove task 1").click()
  await expect(row.getByRole("textbox")).toHaveCount(2)
  await expect(row.getByLabel("Task 1 done")).toBeChecked()
  await expect(row.getByLabel("Task 2 done")).not.toBeChecked()
  await button(row, "Settings").click()
  await row.getByRole("combobox").selectOption("keep")
  await page.getByRole("button", {name: "Apply", exact: true}).click()
  await button(page, "View").click()
  await expect(row.locator("ul")).toHaveAttribute("data-completed", "keep")
  await expect(row.locator("li").last()).toContainText("Write a draft")
  await expect(row.getByRole("checkbox")).toHaveCount(0)
  expect(await page.evaluate(() => document.documentElement.scrollWidth)).toBeLessThanOrEqual(360)
})

test("dark marketing links use a contrasting foreground", async ({page}) => {
  await page.goto("/writing-blocks")
  await page.locator(".phx-connected").first().waitFor()
  const link = page.getByRole("link", {name: "Explore the workshop"})
  await link.evaluate(el => el.closest("[data-bv-theme]").dataset.bvTheme = "dark")
  const contrast = await link.evaluate(el => {
    function luminance(color) {
      const [r, g, b] = color.match(/\d+/g).map(channel => {
        const c = Number(channel) / 255
        return c <= 0.04045 ? c / 12.92 : ((c + 0.055) / 1.055) ** 2.4
      })
      return 0.2126 * r + 0.7152 * g + 0.0722 * b
    }
    const {color, backgroundColor} = getComputedStyle(el)
    const a = luminance(color), b = luminance(backgroundColor)
    return (Math.max(a, b) + 0.05) / (Math.min(a, b) + 0.05)
  })
  expect(contrast).toBeGreaterThanOrEqual(4.5)
})

test("marketing links validate and gallery callouts stay distinct", async ({page}) => {
  await page.goto("/writing-blocks")
  await page.locator(".phx-connected").first().waitFor()
  await button(page, "Edit").click()
  await page.locator('[data-block-id="hero"] h2').click()
  const link = page.getByLabel("Destination (HTTPS)")
  await link.fill("javascript:alert(1)")
  await expect(page.getByRole("alert")).toContainText("HTTPS")
  await link.fill("https://example.org/new")
  await expect(page.getByRole("alert")).toHaveCount(0)
  await button(page, "Add block").click()
  await expect(page.getByRole("option", {name: "Writing callout", exact: true})).toBeVisible()
  await page.getByRole("option", {name: "Callout", exact: true}).click()
  await page.locator(".callout textarea").fill("Demo note")
  await button(page, "View").click()
  await expect(page.getByRole("link", {name: "Explore the workshop"})).toHaveAttribute("href", "https://example.org/new")
  await expect(page.locator(".callout")).toContainText("Demo note")
  await expect(page.locator(".bv-writing-callout")).toContainText("Bring an umbrella")
})

test("a newly inserted checklist supports adding and removing its only task", async ({page}) => {
  await page.goto("/writing-blocks")
  await page.locator(".phx-connected").first().waitFor()
  await button(page, "Edit").click()
  await button(page, "Add block").click()
  await page.getByRole("option", {name: "Checklist", exact: true}).click()
  const group = page.getByRole("group", {name: "Checklist", exact: true})
  await button(group, "Add task").press("Enter")
  await group.getByRole("textbox").fill("First draft")
  await button(group, "Remove task 1").press("Enter")
  await expect(group.getByRole("textbox")).toHaveCount(0)
  await expect(group.getByRole("status")).toHaveText("0 of 100 tasks")
})
