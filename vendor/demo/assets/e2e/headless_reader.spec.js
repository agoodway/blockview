import {test, expect} from "@playwright/test"

function styles(root) {
  return root.locator("a, code, span, img").evaluateAll(nodes => nodes.map(node => {
    const {fontFamily, fontSize, color, backgroundColor, padding, textUnderlineOffset, maxWidth, width} = getComputedStyle(node)
    return {fontFamily, fontSize, color, backgroundColor, padding, textUnderlineOffset, maxWidth, width}
  }))
}

test("the stylesheet leaves headless links, code, marks and image sizes alone", async ({page}) => {
  await page.goto("/smoke")
  await page.locator(".phx-connected #ping").waitFor()
  await page.evaluate(async () => {
    const fixture = document.createElement("div")
    const content = `
      <p class="bv-text">
        <a href="/smoke">Link</a>
        <code>Example</code>
        <span data-bv-color="pine">Color</span>
        <span data-bv-highlight="plum">Highlight</span>
      </p>
      <figure class="bv-image" data-size="small"><img alt="Card" src="/images/pricing-card.svg"></figure>
    `
    fixture.innerHTML = `
      <div id="control">${content}</div>
      <div id="plain" data-bv-reader="headless">${content}</div>
      <div id="styled" data-block-view data-bv-theme="light">${content}</div>
      <div id="editor" data-bv-headless>${content}</div>
    `
    for (const node of fixture.querySelectorAll("#control *")) {
      for (const name of ["class", "data-bv-color", "data-bv-highlight"]) node.removeAttribute(name)
    }
    document.body.append(fixture)
    await Promise.all([...fixture.querySelectorAll("img")].map(img => img.decode()))
  })

  const control = await styles(page.locator("#control"))
  expect(await styles(page.locator("#plain"))).toEqual(control)
  const styled = await styles(page.locator("#styled"))
  const editor = await styles(page.locator("#editor"))
  expect(styled[0].textUnderlineOffset).not.toEqual(control[0].textUnderlineOffset)
  expect(styled[1].padding).not.toEqual(control[1].padding)
  expect(styled[2].color).not.toEqual(control[2].color)
  expect(styled[3].backgroundColor).not.toEqual(control[3].backgroundColor)
  expect(styled[4].width).not.toEqual(control[4].width)
  expect(editor[2].color).toEqual(styled[2].color)
})
