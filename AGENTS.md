# AGENTS.md

Dōkutsu (formerly Isola) is a native macOS notch utility with a separate static website.

## Repository

On macOS use `swift test` and `./scripts/build-app.sh` from the repository root. Run the built app bundle for media testing. Packaging and release signing are maintainer operations described in docs/Development.md. The website builds separately.

## How to navigate

| Path | Purpose |
| --- | --- |
| Sources/Dokutsu/ | App, panel and settings |
| Resources/ | App assets and media bridge script |
| docs/Guide.md | User-facing behaviour and setup |
| video/ | Demo film sources and capture instructions |
| site/ | Public site; see site/AGENTS.md |

## Boundaries

Development builds use the installed app’s preferences. Do not interrupt a running copy for a site change. Keep signing identities, personal captures and private reports out of version control.
