import React from 'react';
import { Img, spring, staticFile } from 'remotion';

export const clamp = (x: number) => Math.max(0, Math.min(1, x));
export const ease = (t: number, start: number, end: number) => {
  const p = clamp((t - start) / (end - start));
  return p * p * (3 - 2 * p);
};
export const pop = (seconds: number) =>
  spring({
    frame: Math.max(0, seconds * 60),
    fps: 60,
    config: { damping: 24, stiffness: 225, mass: 1 },
  });
export const mint = '#80ffe3';
export const img = (name: string) => staticFile(`${name}.png`);
export const at = (left: number | string, top: number | string): React.CSSProperties => ({
  position: 'absolute',
  left,
  top,
});
// Vermilion hanko beside a wordmark, about 0.6× its cap height (0.42em of the wordmark's font size).
// The zero-width anchor keeps centred text centred and sits the seal on the baseline.
export function Seal({ gap = 0.16 }: { gap?: number }) {
  return (
    <span style={{ display: 'inline-block', width: 0, whiteSpace: 'nowrap' }}>
      <Img
        src={img('seal')}
        style={{
          width: '0.42em',
          height: '0.42em',
          marginLeft: `${gap}em`,
          transform: 'rotate(-3deg)',
        }}
      />
    </span>
  );
}

// A faint paper-coloured brush stroke, thick at the left and tapering to the right.
export function Brush({ style }: { style?: React.CSSProperties }) {
  return (
    <svg
      viewBox="0 0 600 24"
      preserveAspectRatio="none"
      style={{ position: 'absolute', height: 14, overflow: 'visible', ...style }}
    >
      <path
        d="M6 9 C150 3 380 4 596 10 C400 11 200 17 40 19 C14 20 2 14 6 9 Z"
        fill="#F3EDE2"
        fillOpacity={0.22}
      />
    </svg>
  );
}
export type Point = [number, number, number]; // seconds, x, y in the 516pt native view
export function track(t: number, points: Point[]) {
  let [, x, y] = points[0];
  for (let i = 1; i < points.length; i++) {
    const [end, a, b] = points[i],
      p = ease(t, points[i - 1][0], end);
    x += (a - x) * p;
    y += (b - y) * p;
  }
  return { x, y };
}
export function Cursor({
  x,
  y,
  t,
  hits,
  opacity = 1,
  drag = false,
}: {
  x: number;
  y: number;
  t: number;
  hits: number[];
  opacity?: number;
  drag?: boolean;
}) {
  const age = t - Math.max(-10, ...hits.filter((h) => h <= t));
  const press = 1 - 0.2 * Math.sin(Math.PI * clamp(age / 0.19));
  return (
    <div style={{ ...at(x, y), opacity }}>
      {age < 0.42 && (
        <div
          style={{
            ...at(-15, -15),
            width: 30,
            height: 30,
            border: '1.4px solid white',
            borderRadius: '50%',
            transform: `scale(${0.25 + 1.2 * ease(age, 0, 0.42)})`,
            opacity: 1 - age / 0.42,
          }}
        />
      )}
      {drag && (
        <Img
          src={img('Coast')}
          style={{
            ...at(5, 6),
            width: 50,
            borderRadius: 7,
            boxShadow: '0 7px 15px #00132966',
            transform: 'rotate(-7deg)',
          }}
        />
      )}
      <svg
        width="26"
        height="33"
        viewBox="-3 -3 26 33"
        style={{
          ...at(-3, -3),
          transformOrigin: '3px 3px',
          transform: `scale(${press})`,
          filter: 'drop-shadow(0 1px 2px #0008)',
        }}
      >
        <path
          d="M0 0V23L6.1 17.5L10.4 27L15 25L10.5 15.5L19 15.4Z"
          fill="#0c1220"
          stroke="white"
          strokeWidth="1.6"
          strokeLinejoin="round"
        />
      </svg>
    </div>
  );
}

const widths: Record<string, number> = {
  idle: 156,
  live: 252,
  mic: 476,
  volume: 324,
  airpods: 412,
  charge: 380,
};
export function Plate({ name, style }: { name: string; style?: React.CSSProperties }) {
  const w = widths[name] ?? (name.startsWith('tick') ? 308 : 516);
  return <Img src={img(name)} style={{ ...at(258 - w / 2, 0), width: w, ...style }} />;
}

// Reveal content at its natural scale. Only the container changes shape.
export function Open({ amount, name = 'home' }: { amount: number; name?: string }) {
  const a = clamp(amount),
    h = name === 'target' ? 142 : 185;
  return (
    <>
      {a < 1 && (
        <Plate
          name="idle"
          style={{
            transformOrigin: 'top',
            transform: `scale(${1 + a * 2.18},${1 + a * (h / 32 - 1)})`,
          }}
        />
      )}
      <Plate
        name={name}
        style={{
          opacity: ease(a, 0.3, 1),
          clipPath: `inset(0 ${(1 - a) * 35}% ${(1 - a) * 80}% round 0 0 21px 21px)`,
          transformOrigin: 'top',
          transform: `scale(${1 + Math.max(0, amount - 1)})`,
        }}
      />
    </>
  );
}

export function Words({
  t,
  first,
  last,
  sub,
  vertical,
  y,
}: {
  t: number;
  first: string;
  last: string;
  sub: string;
  vertical: boolean;
  y: number;
}) {
  const lines = [first, last];
  // The seal after "Dōkutsu" takes 0.58em; leave room so it never touches the next phrase on one line.
  const stamped = first.includes('Dōkutsu');
  return (
    <div
      style={{
        ...at(0, y),
        width: '100%',
        textAlign: 'center',
        fontWeight: 680,
        fontSize: vertical ? 89 : 94,
        lineHeight: 1.04,
        letterSpacing: '-.039em',
        textShadow: '0 4px 35px #040c2633',
      }}
    >
      {lines.map((word, i) => {
        const q = pop(t - 0.095 * i);
        return (
          <span
            key={word}
            style={{
              display: vertical ? 'block' : 'inline-block',
              color: i ? mint : 'white',
              marginLeft: i && !vertical ? (stamped ? '0.8em' : '0.2em') : 0,
              opacity: clamp(q),
              transform: `translateY(${(1 - q) * 48}px)`,
            }}
          >
            {word.includes('Dōkutsu') ? (
              <span style={{ position: 'relative' }}>
                {word}
                <Seal />
              </span>
            ) : (
              word
            )}
          </span>
        );
      })}
      <div
        style={{
          margin: '32px auto 0',
          maxWidth: vertical ? 850 : 1630,
          color: '#d9e7ff',
          letterSpacing: '-.012em',
          fontSize: vertical ? 47 : 42,
          lineHeight: 1.24,
          fontWeight: 440,
          opacity: ease(t, 0.18, 0.52),
          transform: `translateY(${16 * (1 - pop(t - 0.18))}px)`,
        }}
      >
        {sub}
      </div>
    </div>
  );
}
