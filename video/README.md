# Dōkutsu films

The 60-second trailer and 30-second portrait cut are separate Remotion compositions. Both use native SwiftUI stills with staged data. The camera, cursor, drag gestures, typing, app windows and transitions are animated in Remotion, not recordings of a desktop. The 8-second silent README loop uses the same theme views.

## Rebuild

Use macOS with Xcode and Swift, npm, Python 3 and FFmpeg. This is separate from building or running Dōkutsu. From `video/`:

```sh
npm ci
python3 -m venv .venv
source .venv/bin/activate
python -m pip install numpy pillow
python art.py
bash capture.sh
python blank.py
python score.py
npm run check
node proof.mjs
```

`capture.sh` builds a disposable copy under `build/promo/offscreen/`. Its replacement entry point uses a private pasteboard and a temporary preferences suite. It never runs the app delegate or puts a window on screen. `public/` contains the rendered assets locally; only the icon is needed in Git. Regenerate the assets after changing the app. Inspect `../build/promo/proof` for positioning, content and accidental personal data before exporting. Native layout can change between SDKs.

```sh
npm run studio       # optional live preview
npm run film         # Dokutsu.mp4, 1920×1080, 60 fps
npm run short        # Dokutsu-vertical.mp4, 1080×1920, 60 fps
npm run loop         # Loop.mp4, 900×420, 24 fps
python loop.py       # dokutsu.webp, 810×378, 12 fps
npx remotion still src/index.tsx Social ../build/promo/social-preview.png  # 1280×640
```

All exports go to `../build/promo/`. The project ZIP also includes staged assets and sound, so you can skip the Python and capture steps to re-cut it. For the final MP4s, avoid an extra AAC padding frame at the end and put the index first for streaming:

```sh
out=../build/promo
ffmpeg -i "$out/Dokutsu.mp4" -i public/film.wav -t 60 -map 0:v -map 1:a -c:v copy -c:a aac -b:a 256k -movflags +faststart "$out/wide-final.mp4"
ffmpeg -i "$out/Dokutsu-vertical.mp4" -i public/short.wav -t 30 -map 0:v -map 1:a -c:v copy -c:a aac -b:a 256k -movflags +faststart "$out/portrait-final.mp4"
```

Review before copying the hero into `docs/images/` or uploading videos. No release or app settings are changed by these commands.

## Re-cut

- `src/scenes.tsx`: shot order, independent durations, captions and pointer paths. Coordinates are in the captured island’s 516-point space.
- `src/index.tsx`: framing, camera and compositions. Keep the sum of shot durations equal to each composition length. The portrait cut omits the rapid status pop-ups.
- `Capture.swift`: sample data and named states. The artwork, file and text are fictional. `art.py` draws the cover and wallpaper. `blank.py` prepares a clean plate under the typed note.
- `score.py`: original synthesised instrumental and interface sounds. Update the two event lists if actions move; cue times are in seconds from the start of each edit.

Remotion has its own [licensing terms](https://www.remotion.dev/license). It is not a dependency of the macOS app.
