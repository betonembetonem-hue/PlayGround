#!/usr/bin/env bash
set -euo pipefail

PROJECT_DIR="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)"
cd "$PROJECT_DIR"
: "${RUNTIME_DIR:?RUNTIME_DIR must point to the OpenCode runtime}"
: "${CAPTURE_URL:?CAPTURE_URL must be the exact preview URL}"
: "${CAPTURE_DIR:?CAPTURE_DIR must be an evidence directory}"
run() { /usr/bin/time -p "$@"; }
run mkdir -p "$CAPTURE_DIR"
run node --input-type=module <<'NODE'
import { createRequire } from 'node:module'
import { join } from 'node:path'
import { access } from 'node:fs/promises'

const started = performance.now()
const url = process.env.CAPTURE_URL
const output = process.env.CAPTURE_DIR
const runtime = join(process.env.HOME, '.local/share/omgithub-playwright')
const temporary = (message, cause) => Object.assign(new Error(message, { cause }), { exitCode: 75 })
const defect = message => Object.assign(new Error(message), { exitCode: 1 })
async function timed(label, task) {
  const start = performance.now()
  try { return await task() }
  finally { console.log(`${label}: real ${((performance.now() - start) / 1000).toFixed(2)}s`) }
}
let browser
let exitCode = 0

try {
  let chromium
  try {
    const require = createRequire(join(runtime, 'package.json'))
    ;({ chromium } = require('playwright'))
  } catch (error) {
    throw temporary('Playwright browser tooling is unavailable', error)
  }
  const executablePath = process.env.CHROMIUM_PATH || '/usr/bin/chromium'
  await access(executablePath).catch(error => { throw temporary(`Browser executable unavailable: ${executablePath}`, error) })
  browser = await timed('Launch browser', () => chromium.launch({
    executablePath,
    headless: true,
    timeout: 30000,
    args: ['--no-sandbox', '--disable-dev-shm-usage', '--disable-gpu']
  }).catch(error => { throw temporary('Unable to launch Chromium', error) }))

  for (const [name, width, height] of [['desktop', 1440, 900], ['mobile', 390, 844]]) {
    const page = await timed(`Create ${name} page`, () => browser.newPage({ viewport: { width, height }, deviceScaleFactor: 1 })
      .catch(error => { throw temporary(`Unable to create ${name} browser page`, error) }))
    const pageErrors = []
    page.on('pageerror', error => pageErrors.push(error.message))
    try {
      page.setDefaultTimeout(20000)
      const response = await timed(`Navigate ${name}`, () => page.goto(url, { waitUntil: 'load', timeout: 45000 }).catch(error => {
        throw temporary(`Navigation failed for ${name} capture at ${url}`, error)
      }))
      if (!response) throw temporary(`No response while opening ${url}`)
      if (!response.ok()) {
        const status = response.status()
        if ([408, 425, 429, 500, 502, 503, 504].includes(status)) throw temporary(`Preview temporarily returned HTTP ${status}`)
        throw defect(`Preview returned HTTP ${status} at ${url}`)
      }
      await timed(`Wait for ${name} interface`, () => page.waitForFunction(() => {
        const body = document.body
        if (!body || getComputedStyle(body).display === 'none' || getComputedStyle(body).visibility === 'hidden') return false
        const canvas = document.querySelector('#world')
        return !!canvas && canvas.width > 0 && canvas.height > 0 && !!document.querySelector('.topbar')
      }, { timeout: 20000 }).catch(error => { throw defect(`${name} view did not render the game interface: ${error.message}`) }))
      await page.evaluate(() => document.fonts.ready)
      await page.waitForTimeout(300)
      await timed(`Verify ${name} canvas`, () => page.waitForFunction(() => {
        const canvas = document.querySelector('#world')
        if (!canvas) return false
        try {
          const ctx = canvas.getContext('2d')
          const pixels = ctx.getImageData(20, 20, Math.min(64, canvas.width - 20), Math.min(64, canvas.height - 20)).data
          for (let i = 0; i < pixels.length; i += 4) if (pixels[i + 3] !== 0) return true
        } catch {}
        return false
      }, { timeout: 15000 }).catch(error => { throw defect(`${name} game canvas remained blank: ${error.message}`) }))
      if (pageErrors.length) throw defect(`${name} page raised a runtime error: ${pageErrors.join('; ')}`)
      await timed(`Screenshot ${name}`, () => page.screenshot({ path: join(output, `final-${name}.png`), fullPage: false, timeout: 30000 }))
      console.log(`Captured ${name} (${width}x${height}) from ${url}`)
    } catch (error) {
      if (error.exitCode) throw error
      if (error.name === 'TimeoutError') throw defect(`${name} capture timed out while waiting for rendered content`)
      throw error
    } finally {
      await timed(`Close ${name} page`, () => page.close().catch(error => { console.error(`Closing ${name} page failed: ${error.message}`) }))
    }
  }
} catch (error) {
  console.error(error)
  exitCode = error.exitCode || 1
} finally {
  await browser?.close().catch(error => {
    console.error(`Closing capture browser failed: ${error.message}`)
    exitCode ||= 75
  })
  console.log(`Capture run: ${(performance.now() - started).toFixed(0)}ms`)
}
process.exitCode = exitCode
NODE
