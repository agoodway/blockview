const { defineConfig } = require("@playwright/test")

const port = process.env.BLOCK_VIEW_TEST_PORT || "4101"
const baseURL = `http://127.0.0.1:${port}`

module.exports = defineConfig({
  testDir: "./e2e",
  workers: 2,
  forbidOnly: !!process.env.CI,
  use: { baseURL, trace: "retain-on-failure" },
  webServer: {
    command: "mix phx.server",
    cwd: "..",
    env: { PHX_SERVER: "true", PORT: port },
    url: baseURL + "/smoke",
    timeout: 120_000,
  },
})
