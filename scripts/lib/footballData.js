// Convierte lo que devuelve football-data.org al formato de competiciones/README.md

const LIGA = ['REGULAR_SEASON']

// La clave es el id de la competición en nuestra base: no se cambia nunca.
// Las fases van en el orden en que se juegan.
export const COMPETICIONES = {
  laliga: { codigo: 'PD', nombre: 'LaLiga', pais: 'ES', fases: LIGA },
  'premier-league': { codigo: 'PL', nombre: 'Premier League', pais: 'GB', fases: LIGA },
  bundesliga: { codigo: 'BL1', nombre: 'Bundesliga', pais: 'DE', fases: LIGA },
  'serie-a': { codigo: 'SA', nombre: 'Serie A', pais: 'IT', fases: LIGA },
  'ligue-1': { codigo: 'FL1', nombre: 'Ligue 1', pais: 'FR', fases: LIGA },
  'champions-league': {
    codigo: 'CL',
    nombre: 'Champions League',
    fases: ['LEAGUE_STAGE', 'PLAYOFFS', 'LAST_16', 'QUARTER_FINALS', 'SEMI_FINALS', 'FINAL'],
    idaYVuelta: ['PLAYOFFS', 'LAST_16', 'QUARTER_FINALS', 'SEMI_FINALS'],
    // La API no publica las eliminatorias hasta el sorteo. Mientras, se crean huecos con el
    // primer día posible de la ida y de la vuelta. Cada temporada hay que añadir sus fechas.
    cruces: { PLAYOFFS: 8, LAST_16: 8, QUARTER_FINALS: 4, SEMI_FINALS: 2, FINAL: 1 },
    calendario: {
      '2026/27': {
        PLAYOFFS: ['2027-02-16', '2027-02-23'],
        LAST_16: ['2027-03-09', '2027-03-16'],
        QUARTER_FINALS: ['2027-04-06', '2027-04-13'],
        SEMI_FINALS: ['2027-04-27', '2027-05-04'],
        FINAL: ['2027-06-05'],
      },
    },
  },
}

// El id de cada fase tampoco se cambia
const FASES = {
  REGULAR_SEASON: { id: 'liga', nombre: 'Liga', tipo: 'liga' },
  LEAGUE_STAGE: { id: 'fase-liga', nombre: 'Fase de liga', tipo: 'liga' },
  PLAYOFFS: { id: 'play-off', nombre: 'Play-off', tipo: 'eliminatoria' },
  LAST_16: { id: 'octavos', nombre: 'Octavos de final', tipo: 'eliminatoria' },
  QUARTER_FINALS: { id: 'cuartos', nombre: 'Cuartos de final', tipo: 'eliminatoria' },
  SEMI_FINALS: { id: 'semifinales', nombre: 'Semifinales', tipo: 'eliminatoria' },
  FINAL: { id: 'final', nombre: 'Final', tipo: 'eliminatoria' },
}

const FASE_PREVIA = /^(PRELIMINARY_ROUND|QUALIFICATION|PLAYOFF_ROUND)/

const ESTADOS = {
  SCHEDULED: 'programado',
  TIMED: 'programado',
  IN_PLAY: 'en_juego',
  PAUSED: 'en_juego',
  EXTRA_TIME: 'en_juego',
  PENALTY_SHOOTOUT: 'en_juego',
  FINISHED: 'terminado',
  AWARDED: 'terminado',
  SUSPENDED: 'suspendido',
  POSTPONED: 'aplazado',
  CANCELLED: 'cancelado',
}

const LETRAS = { ø: 'o', ł: 'l', đ: 'd', ß: 'ss', æ: 'ae', œ: 'oe', ı: 'i' } // normalize no las separa

const aId = (nombre) => nombre
  .normalize('NFD').replace(/\p{Diacritic}/gu, '')
  .toLowerCase().replace(/[øłđßæœı]/g, (letra) => LETRAS[letra])
  .replace(/[^a-z0-9]+/g, '-').replace(/^-|-$/g, '')

// La API da los colores como «Red / Navy Blue / Orange»
const COLORES = {
  red: '#c8102e', claret: '#7b1e3a', maroon: '#7b1e3a', burgundy: '#7b1e3a', garnet: '#7b1e3a',
  blue: '#1d4ed8', 'royal blue': '#1d4ed8', 'navy blue': '#1e3a8a', navy: '#1e3a8a', 'dark blue': '#1e3a8a',
  'sky blue': '#7dd3fc', 'light blue': '#7dd3fc', green: '#15803d', 'dark green': '#14532d',
  yellow: '#facc15', gold: '#d4a017', orange: '#ea580c', purple: '#6d28d9', violet: '#6d28d9', pink: '#ec4899',
  white: '#ffffff', black: '#1a1a1a', grey: '#6b7280', gray: '#6b7280', silver: '#9ca3af', brown: '#78350f',
}

function convertirColores(clubColors) {
  const colores = (clubColors ?? '').split('/').map((color) => COLORES[color.trim().toLowerCase()]).filter(Boolean)
  return colores.length ? [...new Set(colores)].slice(0, 2) : undefined
}

const formatoDia = new Intl.DateTimeFormat('en-CA', {
  timeZone: 'Europe/Madrid', year: 'numeric', month: '2-digit', day: '2-digit',
})
const diaEnEspana = (utc) => formatoDia.format(new Date(utc))

const porFecha = (a, b) => (a.utcDate ?? '').localeCompare(b.utcDate ?? '') || a.id - b.id

// Quita las rondas previas. La API llama PLAYOFFS tanto al play-off de agosto como al de febrero.
function sinFasePrevia(matches) {
  const inicioLiga = matches.filter((m) => m.stage === 'LEAGUE_STAGE' && m.utcDate).map((m) => m.utcDate).sort()[0]
  return matches.filter((m) => !FASE_PREVIA.test(m.stage)
    && !(m.stage === 'PLAYOFFS' && inicioLiga && m.utcDate && m.utcDate < inicioLiga))
}

// Une los partidos de una misma eliminatoria: id del partido -> cruce, y si es ida o vuelta
function buscarCruces(matches, idaYVuelta) {
  const cruces = new Map()
  const parejas = new Map()
  for (const m of matches) {
    if (FASES[m.stage].tipo !== 'eliminatoria') continue
    if (!idaYVuelta.includes(m.stage)) {
      cruces.set(m.id, { cruce: `${FASES[m.stage].id}-${m.id}` })
    } else if (m.homeTeam?.id && m.awayTeam?.id) {
      const pareja = [m.stage, ...[m.homeTeam.id, m.awayTeam.id].sort((a, b) => a - b)].join('-')
      parejas.set(pareja, [...(parejas.get(pareja) ?? []), m])
    }
  }
  for (const partidos of parejas.values()) {
    if (partidos.length !== 2) continue // aún falta uno de los dos
    const [ida, vuelta] = partidos.sort(porFecha)
    if (ida.homeTeam.id !== vuelta.awayTeam.id) continue // no han cambiado de campo: no es ida y vuelta
    const cruce = `${FASES[ida.stage].id}-${ida.id}`
    cruces.set(ida.id, { cruce, ida_vuelta: 'ida' })
    cruces.set(vuelta.id, { cruce, ida_vuelta: 'vuelta' })
  }
  return cruces
}

// Los partidos que faltan por publicar en cada eliminatoria
function crearHuecos(matches, cruces, calendario) {
  return Object.entries(calendario).flatMap(([stage, dias]) => {
    const { id } = FASES[stage]
    const reales = matches.filter((m) => m.stage === stage)
    const esVuelta = (m) => dias.length === 2 && m.utcDate && diaEnEspana(m.utcDate) >= dias[1]
    const huecos = dias.flatMap((fecha, i) => {
      const publicados = reales.filter((m) => Boolean(esVuelta(m)) === (i === 1)).length
      const vuelta = dias.length === 1 ? '' : ['-ida', '-vuelta'][i]
      return Array.from({ length: cruces[stage] }, (_, n) => ({ id: `hueco-${id}${vuelta}-${n + 1}`, fase: id, fecha }))
        .slice(publicados)
    })
    return huecos.slice(0, Math.max(0, cruces[stage] * dias.length - reales.length))
  })
}

// En la API, fullTime también suma los goles de la tanda de penaltis
function convertirResultado({ duration, fullTime, regularTime, extraTime, penalties }) {
  const tanda = duration === 'PENALTY_SHOOTOUT' && penalties?.home != null && penalties?.away != null
  const goles = (lado) => {
    if (!tanda) return fullTime[lado]
    if (regularTime?.[lado] != null) return regularTime[lado] + (extraTime?.[lado] ?? 0)
    return fullTime[lado] - penalties[lado]
  }
  return {
    resultado: [goles('home'), goles('away')],
    prorroga: ['EXTRA_TIME', 'PENALTY_SHOOTOUT'].includes(duration) || undefined,
    penaltis: tanda ? [penalties.home, penalties.away] : undefined,
  }
}

function convertirPartido(m, { estadios, cruces }) {
  const estado = ESTADOS[m.status]
  if (!estado) throw new Error(`Partido ${m.id}: estado desconocido «${m.status}»`)
  const fase = FASES[m.stage]

  const conResultado = m.score?.fullTime?.home != null && m.score.fullTime.away != null
    && ['terminado', 'en_juego', 'suspendido'].includes(estado)
  // SCHEDULED y POSTPONED traen un día orientativo y una hora que no vale
  const conHora = !['SCHEDULED', 'POSTPONED'].includes(m.status)
  // La final es en campo neutral: no vale el estadio del local
  const estadioLocal = m.stage === 'FINAL' ? undefined : estadios.get(m.homeTeam?.id)

  return {
    id: String(m.id),
    fase: fase.id,
    jornada: fase.tipo === 'liga' ? m.matchday ?? undefined : undefined,
    local: m.homeTeam?.name ? aId(m.homeTeam.name) : undefined,
    visitante: m.awayTeam?.name ? aId(m.awayTeam.name) : undefined,
    ...cruces.get(m.id),
    ...(m.utcDate && (conHora ? { comienzo: m.utcDate } : { fecha: diaEnEspana(m.utcDate) })),
    // A veces el final llega unos minutos antes que el resultado
    estado: estado === 'terminado' && !conResultado ? 'en_juego' : estado,
    ...(conResultado && convertirResultado(m.score)),
    estadio: m.venue ?? estadioLocal ?? undefined,
  }
}

// Devuelve null si de la temporada nueva solo están las rondas previas
export function convertir(id, { matches: todos, competition }, { teams = [] }) {
  const { codigo, nombre, pais, fases, idaYVuelta = [], cruces, calendario } = COMPETICIONES[id]
  if (!todos?.length) throw new Error('La API no ha devuelto partidos de esta temporada')
  const matches = sinFasePrevia(todos)
  if (!matches.length) return null

  const ajeno = matches.find((m) => !fases.includes(m.stage))
  if (ajeno) throw new Error(`Partido ${ajeno.id}: fase no prevista «${ajeno.stage}»`)

  const { startDate, endDate } = matches[0].season
  const [a, b] = [startDate.slice(0, 4), endDate.slice(0, 4)]
  const temporada = a === b ? a : `${a}/${b.slice(2)}`
  if (calendario && !calendario[temporada]) {
    throw new Error(`Falta el calendario de eliminatorias de ${temporada} en scripts/lib/footballData.js`)
  }
  const huecos = calendario ? crearHuecos(matches, cruces, calendario[temporada]) : []
  const dias = [
    ...matches.filter((m) => m.utcDate).map((m) => diaEnEspana(m.utcDate)),
    ...Object.values(calendario?.[temporada] ?? {}).flat(),
  ].sort()

  const colores = new Map(teams.map((equipo) => [equipo.id, convertirColores(equipo.clubColors)]))
  const equipos = new Map()
  for (const equipo of matches.flatMap((m) => [m.homeTeam, m.awayTeam])) {
    if (!equipo?.name) continue
    equipos.set(equipo.id, {
      id: aId(equipo.name),
      id_fuente: String(equipo.id),
      nombre: equipo.name,
      nombre_corto: equipo.shortName ?? undefined,
      escudo: equipo.crest ?? undefined,
      colores: colores.get(equipo.id),
    })
  }

  const contexto = {
    estadios: new Map(teams.map((equipo) => [equipo.id, equipo.venue])),
    cruces: buscarCruces(matches, idaYVuelta),
  }
  return {
    fuente: 'football-data',
    competicion: { id, nombre, tipo: 'clubes', pais, escudo: competition?.emblem ?? undefined },
    temporada: {
      nombre: temporada,
      inicio: dias[0] ?? startDate,
      fin: [endDate, ...dias].sort().at(-1),
      codigo_fuente: codigo,
    },
    // Todas, aunque alguna no tenga partidos todavía
    fases: fases.map((fase) => FASES[fase]),
    equipos: [...equipos.values()],
    partidos: [...matches.map((m) => convertirPartido(m, contexto)), ...huecos],
  }
}
