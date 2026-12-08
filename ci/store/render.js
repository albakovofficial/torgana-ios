// Рендер HTML-кадров в PNG точного размера (Chrome без окна).
const { chromium } = require('playwright');
(async () => {
  const [jobs, w, h] = [JSON.parse(process.argv[2]), Number(process.argv[3]), Number(process.argv[4])];
  const browser = await chromium.launch({ executablePath: process.env.CHROME || undefined, args: ['--allow-file-access-from-files'] });
  const page = await browser.newPage({ viewport: { width: w, height: h }, deviceScaleFactor: 1 });
  for (const [html, png] of jobs) {
    await page.goto(`file://${html}`);
    await page.evaluate(() => document.fonts.ready);
    await page.waitForFunction(() => [...document.images].every((i) => i.complete && i.naturalWidth > 0));
    await page.screenshot({ path: png });
  }
  await browser.close();
})().catch((e) => { console.error(e); process.exit(1); });
