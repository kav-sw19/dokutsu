# Dōkutsu for Mac · public site

Static Astro pages at https://kav-sw19.github.io/dokutsu/. The Swift app does not require Node. The site uses local assets, no analytics and no client-side framework runtime.

From this directory, using Node 24 LTS and npm:

```sh
npm ci --ignore-scripts
npm run dev
npm run typecheck
npm run lint
npm run build && node check.mjs
npm run preview
```

Open the local URL with **/dokutsu/** appended. Check the landing page, /dokutsu/compare/ and the installation instructions at phone and desktop widths. The download follows the current stable GitHub release. The demo targets the release containing the film. The css-what override avoids affected parser versions in the SVG build dependency; remove when the upstream chain supports a patched version.

## Publishing

The maintainer publishes the **contents** of a reviewed, clean `dist/` to the root of the separate `gh-pages` branch, alongside an empty `.nojekyll` so `_astro/` is served. Use a temporary checkout of that branch, inspect the diff and push normally. A push to main alone does not deploy. Do not publish the repository root, build directory, private reports or API keys.

The hero uses the Alpine Express scene and a capture of the Dōkutsu player. The demo and thumbnails use staged content. Keep the checksum and signing caveat visible until the app is notarised. Update the comparison date and sitemap when changing the corresponding pages.
