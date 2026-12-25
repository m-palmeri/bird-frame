// fetch-lifelist: download the eBird life list CSV using a saved login.
//
//   node fetch-lifelist.mjs --login        one time, on the Pi's screen (login.sh runs this): opens a browser
//                                          window, you sign in to eBird (tick "Remember me"), then close it.
//   node fetch-lifelist.mjs <out.csv>      daily, headless: downloads the life list to out.csv.
//
// The login lives in a browser profile folder (PROFILE_DIR below), like any browser remembering a sign-in,
// so no password is stored in a file. If eBird ever signs the profile out, the daily run fails with exit
// code 10 and the frame keeps showing the last good collage until you run login.sh again.
import { chromium } from 'playwright-core'
import { existsSync, renameSync, statSync, writeFileSync } from 'node:fs'
import { homedir } from 'node:os'
import { dirname, join } from 'node:path'

const PROFILE_DIR = process.env.BIRDFRAME_PROFILE || join(homedir(), '.local/share/bird-frame/ebird-profile')
const CHROMIUM = process.env.BIRDFRAME_CHROMIUM || ['/usr/bin/chromium', '/usr/bin/chromium-browser', '/usr/bin/google-chrome'].find(existsSync)
const EXTRA_ARGS = (process.env.BIRDFRAME_CHROME_ARGS || '').split(' ').filter(Boolean)
// The life list page (for signing in) and its CSV download (eBird serves it directly to a signed-in browser).
const LIFELIST_URL = process.env.BIRDFRAME_LIFELIST_URL || 'https://ebird.org/lifelist?r=world&time=life'
const CSV_URL = process.env.BIRDFRAME_CSV_URL || `${LIFELIST_URL}&fmt=csv`

async function open(headless) {
  if (!CHROMIUM) throw new Error('No Chromium found; set BIRDFRAME_CHROMIUM to its path.')
  const ctx = await chromium.launchPersistentContext(PROFILE_DIR, {
    executablePath: CHROMIUM,
    headless,
    acceptDownloads: true,
    viewport: headless ? { width: 1600, height: 1000 } : null,
    args: [
      '--password-store=basic', // never ask for a system keyring
      ...(headless ? [] : ['--start-maximized', '--ozone-platform-hint=auto']), // a window on the Pi's screen
      ...EXTRA_ARGS,
    ],
  })
  if (headless) {
    // Look like the normal browser, not "HeadlessChrome", so eBird serves the same pages as when signing in.
    const page = ctx.pages()[0] ?? (await ctx.newPage())
    const ua = await page.evaluate(() => navigator.userAgent)
    await ctx.setExtraHTTPHeaders({ 'User-Agent': ua.replace('HeadlessChrome', 'Chrome') })
  }
  return ctx
}

async function login() {
  const ctx = await open(false)
  const page = ctx.pages()[0] ?? (await ctx.newPage())
  await page.goto(LIFELIST_URL)
  console.log('Sign in to eBird in the window (tick "Remember me"). Close the window when your life list shows.')
  await new Promise((resolve) => ctx.on('close', resolve))
  console.log('Saved.')
}

function looksLikeLifeList(text) {
  const head = text.slice(0, 2000).toLowerCase()
  return head.includes('countable') && head.includes('scientific name')
}

async function download(out) {
  const ctx = await open(true)
  const page = ctx.pages()[0] ?? (await ctx.newPage())
  try {
    // 1. Visit the life list page. Signed out, eBird sends the browser to the Cornell Lab sign-in page.
    await page.goto(LIFELIST_URL, { waitUntil: 'domcontentloaded', timeout: 60_000 })
    const landed = new URL(page.url()).hostname
    if (landed !== new URL(LIFELIST_URL).hostname) {
      console.error(`Not signed in (landed on ${landed}). Run: ~/bird-frame/login.sh`)
      process.exitCode = 10
      return
    }

    // 2. Ask for the CSV directly, with the browser's cookies.
    const res = await ctx.request.get(CSV_URL, { timeout: 60_000, maxRedirects: 5 })
    const body = await res.text()
    if (!res.ok() || !looksLikeLifeList(body)) {
      const debug = join(dirname(out), 'fetch-debug')
      writeFileSync(`${debug}.txt`, `HTTP ${res.status()} from ${res.url()}\n\n${body.slice(0, 5000)}`)
      await page.screenshot({ path: `${debug}.png`, fullPage: true }).catch(() => {})
      if (/sign.?in|log.?in|cassso/i.test(res.url())) {
        console.error(`Not signed in (the download went to ${new URL(res.url()).hostname}). Run: ~/bird-frame/login.sh`)
        process.exitCode = 10
        return
      }
      throw new Error(`The download doesn't look like a life list (HTTP ${res.status()}). Saved what came back as ${debug}.txt and a screenshot of the page as ${debug}.png`)
    }

    // 3. Only replace the last good file with something that looks like a life list.
    const tmp = `${out}.part`
    writeFileSync(tmp, body)
    renameSync(tmp, out)
    const species = body.trim().split(/\r?\n/).length - 1
    console.error(`Saved ${out} (${statSync(out).size} bytes, ${species} rows)`)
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
