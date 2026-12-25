// fetch-lifelist: download the eBird life list CSV using a saved login.
//
//   node fetch-lifelist.mjs --login        one time, on the Pi's screen: opens a browser window,
//                                          you sign in to eBird (tick "Remember me"), then close it.
//   node fetch-lifelist.mjs <out.csv>      daily, headless: downloads the life list to out.csv.
//
// The login lives in a browser profile folder (PROFILE_DIR below), like any browser remembering a
// sign-in, so no password is stored in a file. If eBird ever signs the profile out, the daily run
// fails with exit code 10 and the frame keeps showing the last good collage until you run --login again.
import { chromium } from 'playwright-core'
import { existsSync, renameSync, statSync } from 'node:fs'
import { homedir } from 'node:os'
import { join } from 'node:path'

const PROFILE_DIR = process.env.BIRDFRAME_PROFILE || join(homedir(), '.local/share/bird-frame/ebird-profile')
const CHROMIUM = process.env.BIRDFRAME_CHROMIUM || ['/usr/bin/chromium', '/usr/bin/chromium-browser', '/usr/bin/google-chrome'].find(existsSync)
const EXTRA_ARGS = (process.env.BIRDFRAME_CHROME_ARGS || '').split(' ').filter(Boolean)
const LIFELIST_URL = process.env.BIRDFRAME_LIFELIST_URL || 'https://ebird.org/lifelist?r=world&time=life'

async function open(headless) {
  if (!CHROMIUM) throw new Error('No Chromium found; set BIRDFRAME_CHROMIUM to its path.')
  return chromium.launchPersistentContext(PROFILE_DIR, {
    executablePath: CHROMIUM,
    headless,
    acceptDownloads: true,
    viewport: headless ? { width: 1280, height: 900 } : null,
    args: [...(headless ? ['--password-store=basic'] : ['--password-store=basic', '--start-maximized', '--ozone-platform-hint=auto']), ...EXTRA_ARGS],
  })
}

async function login() {
  const ctx = await open(false)
  const page = ctx.pages()[0] ?? (await ctx.newPage())
  await page.goto(LIFELIST_URL)
  console.log('Sign in to eBird in the window (tick "Remember me"). Close the window when your life list shows.')
  await new Promise((resolve) => ctx.on('close', resolve))
  console.log('Saved. Test it with: node fetch-lifelist.mjs /tmp/test.csv')
}

async function download(out) {
  const ctx = await open(true)
  try {
    const page = await ctx.newPage()
    await page.goto(LIFELIST_URL, { waitUntil: 'domcontentloaded', timeout: 60_000 })
    // Signed out: eBird sends you to the Cornell Lab sign-in page.
    if (new URL(page.url()).hostname !== new URL(LIFELIST_URL).hostname) {
      console.error(`Not signed in (landed on ${new URL(page.url()).hostname}). Run: node fetch-lifelist.mjs --login`)
      process.exitCode = 10
      return
    }
    // The life list page's own download link. Matched loosely so a small redesign doesn't break it.
    const link = page.locator('a[href*="fmt=csv"], a:has-text("Download")').first()
    await link.waitFor({ timeout: 30_000 })
    const tmp = `${out}.part`
    const href = await link.getAttribute('href')
    if (href && !/^(#|javascript:)/i.test(href)) {
      // A plain link: fetch it with the browser's cookies (steadier than a click-download).
      const res = await ctx.request.get(new URL(href, page.url()).href, { timeout: 60_000 })
      if (!res.ok()) throw new Error(`Download failed: HTTP ${res.status()}`)
      const { writeFileSync } = await import('node:fs')
      writeFileSync(tmp, await res.body())
    } else {
      const [dl] = await Promise.all([page.waitForEvent('download', { timeout: 60_000 }), link.click()])
      await dl.saveAs(tmp)
    }
    // Only replace the last good file with something that looks like a life list.
    const { readFileSync } = await import('node:fs')
    const head = readFileSync(tmp, 'utf8').slice(0, 2000).toLowerCase()
    if (!head.includes('countable') || statSync(tmp).size < 50) {
      throw new Error(`The download doesn't look like a life list CSV (kept as ${tmp}).`)
    }
    renameSync(tmp, out)
    console.error(`Saved ${out} (${statSync(out).size} bytes)`)
  } finally {
    await ctx.close()
  }
}

const arg = process.argv[2]
if (arg === '--login') await login()
else if (arg && !arg.startsWith('-')) await download(arg)
else {
  console.error('usage: node fetch-lifelist.mjs --login | node fetch-lifelist.mjs <out.csv>')
  process.exit(2)
}
