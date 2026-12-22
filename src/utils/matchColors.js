import { textColor } from './teamInitials.js';

const rgb = (color) => [1, 3, 5].map((i) => parseInt(color.slice(i, i + 2), 16));
const distance = (a, b) => Math.hypot(...rgb(a).map((value, i) => value - rgb(b)[i]));
const areAlike = (a, b) => distance(a, b) < 90;

// Los colores claros van más suaves para que el texto blanco se lea encima
const tint = (color) => (color ? { color, strength: textColor(color) === '#ffffff' ? '45%' : '22%' } : null);

// Un color para cada equipo. Si los dos visten igual, el visitante usa su segundo color.
export function matchColors(home, away) {
  const homeColor = home?.[0];
  let awayColor = away?.[0];
  if (homeColor && awayColor && areAlike(homeColor, awayColor)) {
    awayColor = away.find((color) => !areAlike(homeColor, color)) ?? awayColor;
  }
  return { home: tint(homeColor), away: tint(awayColor) };
}
