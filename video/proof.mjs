import { bundle } from '@remotion/bundler';
import { getCompositions, openBrowser, renderStill } from '@remotion/renderer';
import { mkdirSync } from 'node:fs';
const dest = '../build/promo/proof';
mkdirSync(dest, { recursive: true });
const serveUrl = await bundle({ entryPoint: 'src/index.tsx' });
const browserInstance = await openBrowser('chrome');
const times = {
  Film: [
    0, 2, 5.6, 7, 10.3, 11.8, 15, 16.7, 17, 17.22, 19, 22.2, 22.61, 24.8, 27.7, 31, 36.3,
    39.6, 42, 44.8, 47, 51.6, 58,
  ],
  Short: [1.5, 3, 5.65, 9.2, 9.46, 12.1, 12.31, 13.25, 17, 19.8, 21.15, 22.7, 26.3, 29],
  Loop: [0, 4.6],
};
try {
  for (const composition of await getCompositions(serveUrl, { browserInstance })) {
    for (const [i, time] of times[composition.id].entries()) {
      const output = `${dest}/${composition.id}-${String(i).padStart(2, '0')}.png`;
      await renderStill({
        composition,
        serveUrl,
        browserInstance,
        output,
        frame: Math.round(time * composition.fps),
        scale: 0.5,
      });
    }
  }
} finally {
  await browserInstance.close({ silent: true });
}
