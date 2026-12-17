# AGENTS.md

**Parent:** see the root AGENTS.md. This directory contains only public Dōkutsu pages.

## Repository

Use npm from site/: `npm ci --ignore-scripts`, `npm run dev`, `npm run typecheck`, `npm run lint`, `npm run build && node check.mjs`, then `npm run preview`. Maintainers publish static files on gh-pages as described in README.md.

## How to navigate

| Path | Purpose |
| --- | --- |
| src/layouts/main.astro | Metadata and shared navigation |
| src/lib/links.ts | Project base, guide and release links |
| src/pages/ | Home and comparison |
| src/styles/global.css | Theme and responsive layout |
| public/ | Served verbatim, including demo and sitemap |

## Conventions

Use the /dokutsu/ base for internal URLs; root-relative paths outside it break project Pages. Use real links with buttonVariants rather than interactive islands. Keep the site usable without JavaScript.

## Boundaries

Only staged demo media belongs in public/. No social queue, reporting data, analytics scripts or credentials. Do not change app signing, releases or update feeds when publishing the site.
