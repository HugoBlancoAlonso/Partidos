// Palabras que no distinguen a un club de otro
const GENERIC = new Set([
  'de', 'del', 'la', 'el', 'y', 'club', 'futbol', 'football', 'deportivo', 'deportiva', 'polideportivo',
  'asociacion', 'sociedad', 'cf', 'fc', 'cd', 'ud', 'sd', 'ad', 'rc', 'rcd', 'ca', 'cp', 'ac', 'as', 'sc', 'sk', 'fk',
])

// Fondos con contraste suficiente para letras blancas
const COLORS = ['#b3261e', '#9a3412', '#854d0e', '#3f6212', '#166534', '#0f766e', '#075985', '#1d4ed8', '#5b21b6', '#9d174d']

const plain = (text) => text.normalize('NFD').replace(/\p{Diacritic}/gu, '')

// «Cultural y Deportiva Leonesa» -> CL, «Club Deportivo Lugo» -> LUG
export function teamInitials(name) {
  const words = plain(name).split(/[^\p{L}\p{N}]+/u).filter(Boolean)
  const own = words.filter((word) => !GENERIC.has(word.toLowerCase()))
  const used = own.length ? own : words
  const text = used.length === 1 ? used[0].slice(0, 3) : used.slice(0, 3).map((word) => word[0]).join('')
  return text.toUpperCase()
}

// Siempre el mismo color para el mismo equipo
export function teamColor(name) {
  let hash = 0
  for (const char of name) hash = (hash * 31 + char.codePointAt(0)) >>> 0
  return COLORS[hash % COLORS.length]
}
