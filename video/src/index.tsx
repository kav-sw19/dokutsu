import React from 'react';
import {
  AbsoluteFill,
  Composition,
  Html5Audio,
  Img,
  registerRoot,
  staticFile,
  useCurrentFrame,
  useVideoConfig,
} from 'remotion';
import { at, Brush, clamp, ease, img, mint, pop, Seal, Words } from './motion';
import { Looks, Scene, scenes, Stage } from './scenes';

const base: React.CSSProperties = {
  // Hiragino Sans draws the small 洞窟 on title cards; SF has no CJK glyphs.
  fontFamily:
    '-apple-system, BlinkMacSystemFont, Helvetica Neue, Arial, Hiragino Sans, PingFang SC, sans-serif',
  color: 'white',
  background: '#07122b',
  overflow: 'hidden',
};
function Tide({ time, top = 0, loop = false }: { time: number; top?: number; loop?: boolean }) {
  const phase = (time * Math.PI) / (loop ? 4 : 9);
  return (
    <AbsoluteFill
      style={{ top, overflow: 'hidden', borderRadius: top > 100 ? '58px 58px 0 0' : 0 }}
    >
      <Img
        src={staticFile('tide.jpg')}
        style={{
          width: '100%',
          height: '100%',
          transform: `scale(1.19) translate(${6 * Math.sin(phase)}%,${4 * Math.cos(phase)}%)`,
        }}
      />
      <AbsoluteFill
        style={{ background: 'linear-gradient(#07193120,transparent 37%,#07122bef 80%,#07122b)' }}
      />
    </AbsoluteFill>
  );
}

// The small Japanese name that accompanies the wordmark on title cards.
function Cave({ style }: { style?: React.CSSProperties }) {
  return (
    <div
      lang="ja"
      style={{
        fontWeight: 500,
        letterSpacing: '.15em',
        textIndent: '.15em',
        lineHeight: 1,
        color: '#c4d9ff',
        ...style,
      }}
    >
      洞窟
    </div>
  );
}

function Finale({ t, vertical }: { t: number; vertical: boolean }) {
  const a = pop(t - 0.27),
    b = pop(t - 0.57);
  return (
    <div style={{ ...at(0, vertical ? 548 : 211), width: '100%', textAlign: 'center' }}>
      <Img
        src={img('icon')}
        style={{
          width: vertical ? 266 : 218,
          opacity: clamp(a),
          transform: `translateY(${(a - 1) * 125}px) scale(${0.67 + a * 0.33})`,
        }}
      />
      <div
        style={{
          fontWeight: 750,
          letterSpacing: '-.065em',
          fontSize: vertical ? 163 : 137,
          lineHeight: 1,
          opacity: clamp(b),
          transform: `translateY(${32 * (1 - b)}px)`,
        }}
      >
        <span style={{ position: 'relative' }}>
          Dōkutsu
          <Seal />
        </span>
      </div>
      <Cave
        style={{
          fontSize: vertical ? 38 : 32,
          marginTop: vertical ? 18 : 14,
          opacity: clamp(b),
          transform: `translateY(${32 * (1 - b)}px)`,
        }}
      />
      <div
        style={{
          fontSize: vertical ? 59 : 58,
          fontWeight: 570,
          letterSpacing: '-.045em',
          color: mint,
          margin: '32px auto 0',
          lineHeight: 1.12,
          opacity: ease(t, 0.65, 1.06),
          position: 'relative',
          width: 'fit-content',
        }}
      >
        A little cave{vertical ? <br /> : ' '}at the top of your Mac.
        <Brush style={{ left: '4%', bottom: -14, width: '92%' }} />
      </div>
      <div
        style={{
          fontSize: vertical ? 43 : 37,
          fontWeight: 480,
          marginTop: vertical ? 100 : 64,
          opacity: ease(t, 0.92, 1.36),
          letterSpacing: '-.025em',
          lineHeight: 1.35,
        }}
      >
        Free and open source.
        <br />
        github.com/kav-sw19/dokutsu
      </div>
      <div
        style={{
          fontSize: vertical ? 30 : 26,
          color: '#c4d9ff',
          marginTop: 24,
          opacity: ease(t, 1.28, 1.69),
        }}
      >
        kav-sw19.github.io/dokutsu
      </div>
    </div>
  );
}

// Camera follows the point of interest instead of cropping a wide master for phones.
function camera(scene: Scene, t: number, v: boolean) {
  let zoom = 1,
    shift = 0,
    lift = 0;
  if (scene === 'open') zoom = 1 + 0.32 * (1 - ease(t, 0, 1.43)) + 0.07 * ease(t, 1.4, 4);
  if (scene === 'shelf') zoom = (v ? 0.97 : 0.84) + 0.035 * Math.sin(t * 0.72) ** 2;
  if (scene === 'clips') {
    const a = ease(t, 1.88, 3.26) * (1 - ease(t, 3.54, 4.14));
    zoom = 1 + 0.05 * Math.sin(t * 0.53) + a * (v ? 0.64 : 0.29);
    shift = 85 * a;
  }
  if (scene === 'mute') {
    const a = ease(t, 0.02, 1.65) * (1 - ease(t, 2.58, 3.51));
    zoom = 1 + (v ? 0.76 : 0.78) * a;
    shift = 71 * a;
    lift = v ? 0 : -55 * a;
  }
  if (scene === 'timer') zoom = 1 + 0.13 * ease(t, 0, 1.53) + 0.27 * ease(t, 2.37, 4.16);
  if (scene === 'notes') {
    const a = ease(t, 0.28, 1.52) * (1 - ease(t, 4.29, 5.08));
    zoom = 1 + (v ? 1.07 : 0.46) * a;
    shift = (v ? 130 : 73) * a;
  }
  if (scene === 'music') zoom = t < 3.5 ? 1 + 0.2 * Math.sin(t * 0.88) : t < 6.5 ? 1.13 : 0.83;
  if (scene === 'looks') zoom = 1 + 0.048 * Math.sin(t * 0.448);
  return { zoom, shift, lift };
}

function Film() {
  const frame = useCurrentFrame(),
    { fps, width, height } = useVideoConfig();
  const v = height > width,
    time = frame / fps,
    key = v ? 'short' : 'wide';
  let local = time;
  const scene = scenes.find((s) => {
    if (local < s[key]) return true;
    local -= s[key];
    return false;
  })!;
  const { id, wide } = scene,
    duration = scene[key];
  const t = (local * (v && id === 'music' ? 3.45 : wide)) / duration;
  const { zoom, shift, lift } = camera(id, t, v);
  const scale = (v ? 1.86 : 2.55) * zoom;
  const top = v ? 311 : 50;
  const exit = ease(local, duration - 0.19, duration);
  const arrive = id === 'open' || id === 'out' ? 1 : ease(local, 0, 0.19);
  const hud = id === 'music' && t >= 3.5;
  const [first, last, sub] = hud
    ? ['Live updates.', 'At a glance.', 'Volume, battery levels and approval requests.']
    : scene.copy;
  const capTime = hud ? local - 3.5 : local + (id === 'open' ? 0.47 : 0);
  const capY = v ? 1084 : 763;
  return (
    <AbsoluteFill style={base}>
      <Html5Audio src={staticFile(v ? 'short.wav' : 'film.wav')} />
      <Tide time={time} top={top} />
      <div
        style={{
          ...at(0, top),
          width: '100%',
          height: v ? 58 : 79,
          background: '#0f1a3a26',
          borderRadius: v ? '58px 58px 0 0' : 0,
        }}
      />
      {!v && (
        <div
          style={{
            ...at(72, top + 22),
            right: 72,
            fontSize: 28,
            fontWeight: 520,
            display: 'flex',
            justifyContent: 'space-between',
            letterSpacing: '-.02em',
            opacity: clamp(1 - (zoom - 1) * 4),
          }}
        >
          <span>{id === 'shelf' && t > 3.76 ? 'Mail' : 'Finder'}　 File</span>
          <span>Wed 　9:41</span>
        </div>
      )}
      {v && id !== 'out' && (
        <div
          style={{
            ...at(0, 151),
            width,
            display: 'flex',
            justifyContent: 'center',
            alignItems: 'center',
            gap: 14,
            fontSize: 51,
            fontWeight: 670,
            letterSpacing: '-.05em',
          }}
        >
          <Img src={img('icon')} style={{ width: 73 }} />
          <span style={{ position: 'relative' }}>
            Dōkutsu
            <Seal />
          </span>
        </div>
      )}
      <div
        style={{
          ...at(width / 2, top),
          transformOrigin: 'top left',
          transform: `scale(${scale}) translate(${shift - 258}px,${lift}px)`,
          width: 516,
          opacity: (0.45 + 0.55 * arrive) * (id === 'out' || id === 'looks' ? 1 : 1 - 0.53 * exit),
          filter: 'drop-shadow(0px 9px 13px #04142750)',
        }}
      >
        <Stage scene={id} t={t} vertical={v} />
      </div>
      {id === 'out' ? (
        <Finale t={t} vertical={v} />
      ) : (
        <div style={{ opacity: 1 - exit, transform: `translateY(${-24 * exit}px)` }}>
          <Words t={capTime} first={first} last={last} sub={sub} vertical={v} y={capY} />
          {id === 'notes' && (
            <div
              style={{
                ...at(0, v ? 855 : 554),
                width,
                textAlign: 'center',
                opacity: ease(t, 4.54, 4.89),
                transform: `scale(${1 - 0.12 * Math.exp(-(((t - 5) / 0.12) ** 2))})`,
              }}
            >
              <span
                style={{
                  padding: '9px 26px',
                  fontSize: 40,
                  borderRadius: 18,
                  background: '#f8fbff',
                  color: '#112445',
                  boxShadow: '0 7px 0 #a5b0c9',
                }}
              >
                esc
              </span>
            </div>
          )}
        </div>
      )}
    </AbsoluteFill>
  );
}

function Loop() {
  const t = useCurrentFrame() / 24;
  return (
    <AbsoluteFill style={base}>
      <Tide time={t} loop />
      <div
        style={{
          ...at(24, 0),
          transformOrigin: 'top left',
          transform: `scale(${1.65 + 0.032 * Math.sin((t * Math.PI) / 4)}) translateX(${-5 * Math.sin((t * Math.PI) / 4)}px)`,
        }}
      >
        <Looks t={t} loop />
      </div>
      <div
        style={{
          ...at(0, 345),
          width: '100%',
          textAlign: 'center',
          fontSize: 40,
          letterSpacing: '-.05em',
          fontWeight: 600,
        }}
      >
        Dōkutsu <span style={{ color: mint }}>for Mac</span>
      </div>
    </AbsoluteFill>
  );
}

// GitHub social preview (1280×640). Keep text inside the centre-safe area, as sites crop the edges.
function Social() {
  const card = (name: string, style: React.CSSProperties) => (
    <Img
      src={img(name)}
      style={{
        position: 'absolute',
        width: 600,
        borderRadius: 26,
        boxShadow: '0 30px 60px #020a1f99',
        ...style,
      }}
    />
  );
  return (
    <AbsoluteFill style={base}>
      <Tide time={2} />
      <AbsoluteFill
        style={{ background: 'linear-gradient(90deg,#07122bf5 0%,#07122bd0 42%,#07122b20 75%)' }}
      />
      {card('shelf', { left: 700, top: 430, transform: 'rotate(4deg)', opacity: 0.95 })}
      {card('clips', { left: 760, top: 64, transform: 'rotate(-3deg)', opacity: 0.95 })}
      {card('scene-blossom', { left: 610, top: 196, width: 640 })}
      <div style={{ ...at(84, 118), width: 560 }}>
        <div style={{ display: 'flex', alignItems: 'center', gap: 22 }}>
          <Img src={img('icon')} style={{ width: 104 }} />
          <div>
            <div style={{ fontSize: 98, fontWeight: 760, letterSpacing: '-.06em', lineHeight: 1 }}>
              Dōkutsu
              <Seal />
            </div>
            <Cave style={{ fontSize: 24, marginTop: 8, textIndent: 0, paddingLeft: 4 }} />
          </div>
        </div>
        <div
          style={{
            fontSize: 50,
            fontWeight: 680,
            lineHeight: 1.08,
            letterSpacing: '-.04em',
            marginTop: 34,
            position: 'relative',
            width: 'fit-content',
          }}
        >
          A little cave
          <br />
          <span style={{ color: mint }}>at the top of your Mac.</span>
          <Brush style={{ left: 0, bottom: -12, width: '100%' }} />
        </div>
        <div
          style={{
            fontSize: 25,
            color: '#c9d8f5',
            marginTop: 26,
            lineHeight: 1.4,
            letterSpacing: '-.01em',
          }}
        >
          The free, open-source notch app. Music, files, clipboard, timers, notes and more.
          <br />
          No account, no trial, no subscription.
        </div>
        <div
          style={{ fontSize: 22, color: '#8fa6cf', marginTop: 34, fontFamily: 'Menlo, monospace' }}
        >
          github.com/kav-sw19/dokutsu
        </div>
      </div>
    </AbsoluteFill>
  );
}

registerRoot(() => (
  <>
    <Composition
      id="Film"
      component={Film}
      fps={60}
      durationInFrames={3600}
      width={1920}
      height={1080}
    />
    <Composition
      id="Short"
      component={Film}
      fps={60}
      durationInFrames={1800}
      width={1080}
      height={1920}
    />
    <Composition
      id="Loop"
      component={Loop}
      fps={24}
      durationInFrames={192}
      width={900}
      height={420}
    />
    <Composition
      id="Social"
      component={Social}
      fps={30}
      durationInFrames={1}
      width={1280}
      height={640}
    />
  </>
));
