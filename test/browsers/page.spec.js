const http = require("node:http");
const { test, expect } = require("@playwright/test");

// From a server, not page.setContent: a browser that sends localhost to the
// sandbox's proxy fails here.
test("a page served on localhost runs its script", async ({ page }) => {
  const server = http.createServer((_, response) => {
    response.setHeader("content-type", "text/html");
    response.end('<h1>loading</h1><script>document.querySelector("h1").textContent = "ready"</script>');
  });
  await new Promise((resolve) => server.listen(0, "localhost", resolve));
  try {
    await page.goto(`http://localhost:${server.address().port}/`);
    await expect(page.getByRole("heading")).toHaveText("ready");
  } finally {
    server.close();
  }
});
