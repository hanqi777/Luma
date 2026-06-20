const path = require("path");
const { chromium } = require("../../../boss_recruiter/node_modules/playwright");

const concepts = ["arctic", "tide", "frost", "aurora", "mineral", "polar", "cobalt", "mist", "sonic", "lunar"];
const names = {
  arctic: "16-arctic-glass.png",
  tide: "17-deep-tide.png",
  frost: "18-frosted-panel.png",
  aurora: "19-aurora-arc.png",
  mineral: "20-mineral-blue.png",
  polar: "21-polar-white.png",
  cobalt: "22-cobalt-studio.png",
  mist: "23-mist-frame.png",
  sonic: "24-sonic-blue.png",
  lunar: "25-lunar-silver.png"
};

async function main() {
  const outDir = __dirname;
  let browser;
  try {
    browser = await chromium.launch({ headless: true });
  } catch (error) {
    const chromePath = "/Applications/Google Chrome.app/Contents/MacOS/Google Chrome";
    browser = await chromium.launch({
      headless: true,
      executablePath: chromePath
    });
  }
  const page = await browser.newPage({
    viewport: { width: 1170, height: 2532 },
    deviceScaleFactor: 1
  });

  for (const concept of concepts) {
    const url = `file://${path.join(outDir, "index.html")}?concept=${concept}`;
    await page.goto(url, { waitUntil: "networkidle" });
    await page.screenshot({
      path: path.join(outDir, names[concept]),
      fullPage: false,
      type: "png"
    });
    console.log(path.join(outDir, names[concept]));
  }

  await browser.close();
}

main().catch((error) => {
  console.error(error);
  process.exit(1);
});
