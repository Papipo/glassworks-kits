const { defineConfig } = require("@playwright/test");

module.exports = defineConfig({
  projects: ["chromium", "webkit"].map((name) => ({ name, use: { browserName: name } })),
});
