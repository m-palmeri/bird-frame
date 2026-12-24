// make-link: turn an eBird life list CSV into an Everybird share link.
//
//   node make-link.mjs <lifelist.csv> [--title "Sam's life list"]
//
// Prints the URL on stdout and a one-line summary on stderr. Built from Everybird's own code
// (MIT, https://github.com/yusuftaleb/everybird) by build.sh, so the link is exactly what the site's
// "Copy link" button would make for the same file.
import { readFileSync } from 'node:fs'
import { parseEbirdLifeList } from '@/lib/import/ebird-lifelist'
import { buildTaxonomyIndex } from '@/lib/species/load'
import { buildList } from '@/lib/list/build-list'
import { EMPTY_EDITS, DEFAULT_RULES } from '@/lib/list/model'
import { makeShareLink } from '@/lib/share/make-link'
import { SHARE_ORIGIN } from '@/lib/share/origin'
import type { Regions } from '@/lib/species/types'
import taxonomyFile from '@data/taxonomy.v1.json'
import regionsFile from '@data/regions.v1.json'

function main() {
  const args = process.argv.slice(2)
  const ti = args.indexOf('--title')
  const title = ti >= 0 ? args[ti + 1] : undefined
  const file = args.find((a, i) => !a.startsWith('--') && (ti < 0 || i !== ti + 1))
  if (!file) {
    console.error('usage: node make-link.mjs <lifelist.csv> [--title "Her life list"]')
    process.exit(2)
  }

  const csv = readFileSync(file, 'utf8')
  const header = csv.replace(/^\uFEFF/, '').split(/\r?\n/, 1)[0].toLowerCase()
  if (!header.includes('countable')) {
    console.error(`${file} doesn't look like an eBird life list download (no "Countable" column).`)
    process.exit(3)
  }

  const taxonomy = buildTaxonomyIndex((taxonomyFile as { taxa: Parameters<typeof buildTaxonomyIndex>[0] }).taxa)
  const regions = regionsFile as unknown as Regions
  const result = parseEbirdLifeList(csv, taxonomy, regions)
  if (result.records.length === 0) {
    console.error('No birds found in the file.')
    process.exit(4)
  }

  // Sort by taxonomic order, as the site does.
  const order = new Map(taxonomy.rows.map((r) => [r.code, r.to] as const))
  const list = buildList(result.records, EMPTY_EDITS, DEFAULT_RULES, (c) => order.get(c) ?? 0)
  const { url, level, dropped } = makeShareLink(list, regions, title, SHARE_ORIGIN)

  console.log(url)
  console.error(
    `${list.length} species` +
      (result.unmatched.length ? `, ${result.unmatched.length} unmatched` : '') +
      (dropped ? `, ${dropped} not in the link index` : '') +
      `, link detail: ${level}, ${url.length} chars`,
  )
}

main()
