import React from 'react';
import { Img } from 'remotion';
import { at, clamp, Cursor, ease, img, mint, Open, Plate, pop, track } from './motion';

export const scenes = [
  // Wide and vertical edits share action cues, not cropped frames.
  {
    id: 'open',
    wide: 4,
    short: 2,
    copy: ['Meet Dōkutsu.', 'Just hover.', 'A little cave at the top of your Mac.'],
  },
  {
    id: 'shelf',
    wide: 9,
    short: 5,
    copy: ['Drop it.', 'Drag it out.', 'The Shelf holds files between apps.'],
  },
  {
    id: 'clips',
    wide: 7,
    short: 4,
    copy: ['Pin a colour.', 'Reuse a line.', 'Pick from your last 20 copies.'],
  },
  {
    id: 'mute',
    wide: 6,
    short: 3,
    copy: ['One click.', 'Mic muted.', 'Mute your Mac’s input across apps.'],
  },
  {
    id: 'timer',
    wide: 8,
    short: 4,
    copy: ['Start a timer.', 'Stay focused.', 'The countdown stays in sight as you work.'],
  },
  {
    id: 'notes',
    wide: 6,
    short: 3.5,
    copy: ['Jot it down.', 'Keep going.', 'Your note autosaves. Esc takes you back.'],
  },
  {
    id: 'music',
    wide: 8,
    short: 2.5,
    copy: ['Press play.', 'Stay here.', 'Control your music without switching windows.'],
  },
  { id: 'looks', wide: 7, short: 3.5, copy: ['Your notch.', 'Your look.', ''] },
  {
    id: 'out',
    wide: 5,
    short: 2.5,
    copy: ['Dōkutsu.', 'Free for Mac.', 'github.com/kav-sw19/dokutsu'],
  },
] as const;
export type Scene = (typeof scenes)[number]['id'];
export type Shot = { t: number; vertical: boolean };

function Shelf({ t }: Shot) {
  const swap = ease(t, 3.27, 4.2),
    land = pop(t - 6.82);
  const drag = (t >= 0.68 && t < 2.28) || (t >= 5.5 && t < 6.82);
  const pointer = track(t, [
    [0, 282, 275],
    [0.64, 104, 211],
    [0.88, 104, 211],
    [1.75, 140, 37],
    [2.24, 174, 67],
    [2.5, 174, 67],
    [3.1, 228, 146],
    [4.42, 228, 146],
    [5.45, 76, 68],
    [5.68, 76, 68],
    [6.8, 251, 222],
    [7.06, 251, 222],
    [7.78, 419, 214],
  ]);
  const stage = (title: string, offset: number, children: React.ReactNode) => (
    <div
      style={{
        ...at(38, 169),
        width: 440,
        height: 110,
        background: '#f4f7ff',
        color: '#161f35',
        borderRadius: 15,
        boxShadow: '0 15px 38px #09173e77',
        transform: `translateX(${offset * 850}px)`,
        fontSize: 15,
      }}
    >
      <div
        style={{
          height: 29,
          display: 'flex',
          alignItems: 'center',
          justifyContent: 'center',
          fontSize: 12,
          fontWeight: 600,
          borderBottom: '1px solid #1112',
        }}
      >
        <div style={{ ...at(14, 10), display: 'flex', gap: 5 }}>
          {['#ff675c', '#ffbd44', '#30ce53'].map((color) => (
            <div key={color} style={{ width: 9, height: 9, borderRadius: 9, background: color }} />
          ))}
        </div>
        {title}
      </div>
      {children}
    </div>
  );
  return (
    <>
      {swap < 1 &&
        stage(
          'Project files',
          -swap,
          <div style={{ ...at(36, 37), width: 68, textAlign: 'center', fontSize: 11 }}>
            <Img src={img('Coast')} style={{ width: 48, borderRadius: 5 }} />
            <div>Coast.png</div>
          </div>,
        )}
      {swap > 0 &&
        stage(
          'New message',
          1 - swap,
          <div style={{ ...at(16, 40), width: 408 }}>
            <span style={{ color: '#60708b' }}>To: </span>hello@example.com
            <div
              style={{
                marginTop: 7,
                color: '#546689',
                fontSize: 13,
                borderTop: '1px solid #1112',
                paddingTop: 6,
              }}
            >
              Here’s the cover.
            </div>
            <div
              style={{
                ...at(184, 21),
                display: 'flex',
                alignItems: 'center',
                gap: 8,
                background: '#e2eaff',
                borderRadius: 9,
                padding: 5,
                transform: `scale(${land})`,
                transformOrigin: 'left',
              }}
            >
              <Img src={img('Coast')} style={{ width: 32, borderRadius: 4 }} />
              Coast.png
            </div>
          </div>,
        )}
      {t < 2.45 && <Open name="target" amount={pop(t - 1.36)} />}
      {t >= 2.28 && <Plate name="shelf" style={{ opacity: ease(t, 2.28, 2.44) }} />}
      <Cursor
        {...pointer}
        t={t}
        hits={[0.68, 2.28, 5.5, 6.82]}
        drag={drag}
        opacity={1 - ease(t, 7.73, 8.36)}
      />
    </>
  );
}

function Clipboard({ t }: Shot) {
  const pointer = track(t, [
    [0, 265, 199],
    [1.42, 475, 52],
    [1.84, 475, 52],
    [3.44, 167, 117],
    [3.73, 164, 88],
    [3.9, 164, 88],
    [4.55, 188, 205],
    [5.3, 188, 205],
    [6, 331, 242],
  ]);
  const paste = pop(t - 5.02);
  return (
    <>
      <Plate name={t < 1.5 ? 'clips' : t < 3.52 ? 'pinned' : 'recalled'} />
      <div
        style={{
          ...at(26, 38),
          width: 464,
          height: 28,
          borderRadius: 11,
          boxShadow: `inset 0 0 0 1.5px ${mint}`,
          opacity: ease(t, 0.87, 1.25) * (1 - ease(t, 1.85, 2.45)),
        }}
      />
      <div
        style={{
          ...at(26, 102 - 32 * ease(t, 3.52, 3.73)),
          width: 464,
          height: 28,
          borderRadius: 11,
          boxShadow: `inset 0 0 0 1.5px ${mint}`,
          opacity: ease(t, 3.12, 3.34) * (1 - ease(t, 4, 4.5)),
        }}
      />
      <div
        style={{
          ...at(52, 188),
          width: 412,
          height: 44,
          boxSizing: 'border-box',
          padding: '12px 16px',
          fontSize: 16,
          borderRadius: 12,
          background: '#f6f8ff',
          boxShadow: '0 14px 30px #040d3077',
          color: '#546689',
          transform: `translateY(${10 * (1 - pop(t - 4.06))}px)`,
          opacity: clamp(pop(t - 4.06)),
        }}
      >
        Subject:{' '}
        <span
          style={{
            color: '#162441',
            display: 'inline-block',
            opacity: clamp(paste),
            transform: `translateY(${(1 - paste) * 7}px)`,
          }}
        >
          Coast • Summer edition
        </span>
        {t >= 4.45 && t < 5.38 && <span style={{ borderRight: '1px solid #06f' }} />}
        <b
          style={{
            float: 'right',
            color: '#1454be',
            opacity: ease(t, 4.8, 5.05) * (1 - ease(t, 5.8, 6.3)),
          }}
        >
          ⌘ V
        </b>
      </div>
      <Cursor {...pointer} t={t} hits={[1.5, 3.52, 4.57]} opacity={1 - ease(t, 5.36, 6)} />
    </>
  );
}

function Notes({ t }: Shot) {
  // The glyphs and character counter are revealed separately to match typing cadence.
  const steps = [
    0, 8, 15.5, 22.5, 31, 34, 39, 46, 54, 57, 65, 72, 79, 86, 91, 95, 102, 109, 113, 120, 125, 128,
    136, 143, 149, 153,
  ];
  const count = steps.filter(
    (_, i) => i > 0 && t > 0.9 + i * 0.129 + Math.floor(i / 5) * 0.052,
  ).length;
  const x = 37 + steps[count];
  const close = ease(t, 5, 5.43);
  return (
    <>
      {close > 0 && <Plate name="idle" />}
      <div
        style={{
          ...at(0, 0),
          width: 516,
          height: 170,
          opacity: 1 - close,
          transform: `scale(${1 - 0.7 * close},${1 - 0.81 * close})`,
          transformOrigin: 'top',
        }}
      >
        <Plate name="blank" />
        <Plate name="notes" style={{ clipPath: `inset(43px ${516 - x}px 102px 34px)` }} />
        <div
          style={{
            ...at(x, 46),
            width: 1.3,
            height: 16,
            background: mint,
            opacity: count === 25 ? 0.5 + 0.5 * Math.sin(t * 10) : 1,
          }}
        />
        <span style={{ ...at(26, 141), fontSize: 11, color: '#ffffffa6' }}>
          {count > 0 ? `${count} characters` : ''}
        </span>
      </div>
    </>
  );
}

const looks = [
  ['scene-torii', 'Torii at Dusk'],
  ['scene-blossom', 'Cherry Blossom'],
  ['scene-lantern', 'Snow Lantern'],
  ['scene-koi', 'Koi Pond'],
  ['sumi', 'Sumi'],
  ['scene-aurora', 'Aurora'],
  ['scene-fox', 'Autumn Fox'],
];
export function Looks({ t, loop = false }: { t: number; loop?: boolean }) {
  const i = Math.floor(t) % looks.length,
    p = ease(t % 1, 0.02, 0.43);
  const previous = t < 1 && loop ? 0 : (i + looks.length - 1) % looks.length;
  return (
    <>
      {p < 1 && <Plate name={looks[previous][0]} />}
      <Plate name={looks[i][0]} style={{ clipPath: `inset(0 ${(1 - p) * 100}% 0 0)` }} />
      {!loop && (
        <div
          style={{
            ...at(0, 208),
            width: 516,
            textAlign: 'center',
            fontSize: 19,
            fontWeight: 520,
            letterSpacing: '-.025em',
            opacity: ease(t % 1, 0.01, 0.2) * (1 - ease(t % 1, 0.83, 1)),
            transform: `translateY(${(1 - p) * 8}px)`,
          }}
        >
          {looks[i][1]}
        </div>
      )}
    </>
  );
}

// Background work continues underneath the collapsed island.
function Draft({ t }: { t: number }) {
  const intro = pop(t - 2.65);
  const copy = 'The first light of summer. A quiet stretch of coast.';
  const n = Math.max(0, Math.floor((t - 3.2) * 12.6));
  return (
    <div
      style={{
        ...at(79, 67),
        width: 358,
        height: 104,
        boxSizing: 'border-box',
        padding: '15px 18px',
        background: '#fafbff',
        color: '#152341',
        borderRadius: 12,
        boxShadow: '0 8px 28px #07173555',
        opacity: clamp(intro),
        transform: `translateY(${(1 - intro) * 50}px)`,
      }}
    >
      <div style={{ fontWeight: 640, fontSize: 16, letterSpacing: '-.03em' }}>
        Coast • Summer edition
      </div>
      <div style={{ fontSize: 14, lineHeight: 1.45, marginTop: 8, color: '#485575' }}>
        {copy.slice(0, n)}
        <span style={{ borderRight: '1px solid #06f' }} />
      </div>
    </div>
  );
}

function SoundWave({ t }: { t: number }) {
  const appear = pop(t - 3.33),
    level = 1 - ease(t, 3.45, 4.24);
  return (
    <div
      style={{
        ...at(68, 109),
        width: 380,
        display: 'flex',
        justifyContent: 'space-between',
        alignItems: 'center',
        height: 68,
        opacity: clamp(appear),
      }}
    >
      {Array.from({ length: 49 }, (_, i) => {
        const length = Math.sin((i / 48) * Math.PI) * (30 + 28 * Math.cos(t * 18 + i * 0.85));
        return (
          <div
            key={i}
            style={{
              width: 4,
              height: 4,
              borderRadius: 2,
              background: level > 0.4 ? '#ffffff' : '#ff8888',
              transform: `scaleY(${1 + (length * level) / 4})`,
            }}
          />
        );
      })}
    </div>
  );
}

export function Stage({ scene, t, vertical }: Shot & { scene: Scene }) {
  if (scene === 'open')
    return (
      <>
        {t < 0.86 && <Plate name="live" style={{ opacity: 1 - ease(t, 0.67, 0.86) }} />}
        <div style={{ opacity: ease(t, 0.65, 0.76) }}>
          <Open amount={pop(t - 0.67)} />
        </div>
        <Cursor
          {...track(t, [
            [0, 419, 142],
            [0.58, 270, 17],
            [1, 270, 17],
            [1.91, 412, 205],
          ])}
          t={t}
          hits={[]}
          opacity={1 - ease(t, 1.78, 2.38)}
        />
      </>
    );
  if (scene === 'shelf') return <Shelf t={t} vertical={vertical} />;
  if (scene === 'clips') return <Clipboard t={t} vertical={vertical} />;
  if (scene === 'notes') return <Notes t={t} vertical={vertical} />;
  if (scene === 'looks') return <Looks t={t} />;
  if (scene === 'mute') {
    const close = ease(t, 3.1, 3.55);
    return (
      <>
        {close > 0 && <SoundWave t={t} />}
        {close > 0 && <Plate name="mic" style={{ opacity: close }} />}
        {close < 1 && (
          <Plate
            name={t < 1.96 ? 'home' : 'muted'}
            style={{
              transform: `scale(${1 - close * 0.08},${1 - close * 0.82})`,
              transformOrigin: 'top',
              opacity: 1 - close,
            }}
          />
        )}
        <Cursor
          {...track(t, [
            [0, 375, 218],
            [0.7, 347, 208],
            [1.88, 187, 160],
            [2.13, 187, 160],
            [2.91, 271, 188],
          ])}
          t={t}
          hits={[1.96]}
          opacity={1 - ease(t, 2.3, 2.65)}
        />
      </>
    );
  }
  if (scene === 'timer') {
    const close = ease(t, 2.25, 2.63);
    return (
      <>
        {close > 0 && <Draft t={t} />}
        {close > 0 && (
          <Plate
            name={'tick' + Math.min(6, 1 + Math.floor((t - 2.25) / (vertical ? 2 : 1)))}
            style={{ opacity: close }}
          />
        )}
        {close < 1 && (
          <Plate
            name={t < 1.35 ? 'timer' : 'running'}
            style={{
              transformOrigin: 'top',
              transform: `scale(${1 - 0.4 * close},${1 - 0.78 * close})`,
              opacity: 1 - close,
            }}
          />
        )}
        <Cursor
          {...track(t, [
            [0, 389, 181],
            [1.31, 283, 90],
            [1.5, 283, 90],
            [2.16, 264, 188],
          ])}
          t={t}
          hits={[1.35]}
          opacity={1 - ease(t, 1.83, 2.18)}
        />
      </>
    );
  }
  if (scene === 'music') {
    const id =
      t < 1
        ? 'home'
        : t < 3.5
          ? 'playing'
          : t < 4.5
            ? 'volume'
            : t < 5.5
              ? 'airpods'
              : t < 6.5
                ? 'charge'
                : 'approval';
    const age = t - (t < 3.5 ? 0 : t < 6.5 ? Math.floor(t - 0.5) + 0.5 : 6.5);
    return (
      <>
        <Plate
          name={id}
          style={{
            transform: `scale(${t < 3.5 ? 1 : 0.88 + 0.12 * pop(age)})`,
            transformOrigin: 'top',
          }}
        />
        {id === 'playing' && (
          <div
            style={{ ...at(118, 84), width: 372, height: 3, overflow: 'hidden', borderRadius: 2 }}
          >
            <div style={{ width: 75 + (t - 1) * 1.74, height: 3, background: mint }} />
          </div>
        )}
        <Cursor
          {...track(t, [
            [0, 416, 214],
            [0.94, 306, 124],
            [1.23, 306, 124],
            [2, 411, 196],
          ])}
          t={t}
          hits={[1]}
          opacity={1 - ease(t, 1.55, 1.9)}
        />
      </>
    );
  }
  return <Open name="scene-fox" amount={1 - ease(t, 0, 0.49)} />;
}
