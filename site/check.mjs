import assert from "node:assert/strict"
import { existsSync, readFileSync, readdirSync } from "node:fs"

const base = "https://kav-sw19.github.io/dokutsu/"
const pages = [base, base + "compare/"]
const read = (name) => readFileSync("dist/" + name, "utf8")
const sitemap = read("sitemap.xml")
for (const url of pages) {
  const html = read(url.slice(base.length) + "index.html")
  assert.ok(sitemap.includes("<loc>" + url + "</loc>"))
  assert.ok(html.includes('rel="canonical" href="' + url + '"'))
  assert.ok(html.includes('property="og:image" content="' + base + 'share.jpg"'))
  assert.equal(html.match(/<h1\b/g)?.length, 1)
  assert.doesNotMatch(html, /<script(?! type="application\/ld\+json")|\/Users\/|localhost|\.env/)
  for (const [, value] of html.matchAll(/(?:href|src|poster)="([^"]+)"/g)) {
    const link = new URL(value, url)
    assert.equal(link.protocol, "https:")
    if (link.origin !== new URL(base).origin) continue
    assert.ok(link.href.startsWith(base), "Missing Pages prefix: " + value)
    let path = link.pathname.slice("/dokutsu/".length)
    if (!path || path.endsWith("/")) path += "index.html"
    assert.ok(existsSync("dist/" + path), "Broken link: " + value)
    if (link.hash) assert.ok(read(path).includes('id="' + link.hash.slice(1) + '"'), value)
  }
}
const schema = JSON.parse(read("index.html").match(/application\/ld\+json">([^<]+)<\/script>/)[1])
assert.equal(schema.offers.price, "0")
assert.equal(schema.downloadUrl,"https://github.com/kav-sw19/dokutsu/releases/latest/download/Dokutsu.dmg")
for (const path of readdirSync("dist", { recursive: true })) {
  assert.doesNotMatch(path, /(?:^|\/)(\.|state|build|node_modules|Dashboard|Campaign|Weekly)|\.(?:md|json|map)$/i)
}
console.log("Checked static pages, local links, anchors, sitemap, card metadata and download target.")
