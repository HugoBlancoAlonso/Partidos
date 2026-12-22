// Convierte lo que devuelve football-data.org al formato de competiciones/README.md

// La clave es el id de la competición en nuestra base: no se cambia nunca
export const COMPETICIONES = {
  laliga: { codigo: 'PD', nombre: 'LaLiga', pais: 'ES' },
  'premier-league': { codigo: 'PL', nombre: 'Premier League', pais: 'GB' },
  bundesliga: { codigo: 'BL1', nombre: 'Bundesliga', pais: 'DE' },
  'serie-a': { codigo: 'SA', nombre: 'Serie A', pais: 'IT' },
  'ligue-1': { codigo: 'FL1', nombre: 'Ligue 1', pais: 'FR' },
}

const ESTADOS = {
  SCHEDULED: 'programado',
  TIMED: 'programado',
  IN_PLAY: 'en_juego',
  PAUSED: 'en_juego',
  FINISHED: 'terminado',
  AWARDED: 'terminado',
  SUSPENDED: 'suspendido',
  POSTPONED: 'aplazado',
  CANCELLED: 'cancelado',
}

const aId = (nombre) => nombre
  .normalize('NFD').replace(/\p{Diacritic}/gu, '')
  .toLowerCase().replace(/[^a-z0-9]+/g, '-').replace(/^-|-$/g, '')

const formatoDia = new Intl.DateTimeFormat('en-CA', {
  timeZone: 'Europe/Madrid', year: 'numeric', month: '2-digit', day: '2-digit',
})
const diaEnEspana = (utc) => formatoDia.format(new Date(utc))

function convertirPartido(m, estadios) {
  const estado = ESTADOS[m.status]
  if (!estado) throw new Error(`Partido ${m.id}: estado desconocido «${m.status}»`)
  if (m.stage !== 'REGULAR_SEASON') throw new Error(`Partido ${m.id}: fase todavía no preparada «${m.stage}»`)

  const { home, away } = m.score?.fullTime ?? {}
  const conResultado = home != null && away != null && ['terminado', 'en_juego', 'suspendido'].includes(estado)
  // SCHEDULED y POSTPONED traen un día orientativo y una hora que no vale
  const conHora = !['SCHEDULED', 'POSTPONED'].includes(m.status)

  return {
    id: String(m.id),
    fase: 'liga',
    jornada: m.matchday ?? undefined,
    local: aId(m.homeTeam.name),
    visitante: aId(m.awayTeam.name),
    ...(m.utcDate && (conHora ? { comienzo: m.utcDate } : { fecha: diaEnEspana(m.utcDate) })),
    // A veces el final llega unos minutos antes que el resultado
    estado: estado === 'terminado' && !conResultado ? 'en_juego' : estado,
    resultado: conResultado ? [home, away] : undefined,
    estadio: m.venue ?? estadios.get(m.homeTeam.id) ?? undefined,
  }
}

export function convertirLiga(id, { matches, competition }, { teams = [] }) {
  const { codigo, nombre, pais } = COMPETICIONES[id]
  if (!matches?.length) throw new Error('La API no ha devuelto partidos de esta temporada')

  const { startDate, endDate } = matches[0].season
  const dias = matches.filter((m) => m.utcDate).map((m) => diaEnEspana(m.utcDate))
  const [inicio] = [startDate, ...dias].sort()
  const fin = [endDate, ...dias].sort().at(-1)
  const [a, b] = [startDate.slice(0, 4), endDate.slice(0, 4)]

  const equipos = new Map()
  for (const equipo of matches.flatMap((m) => [m.homeTeam, m.awayTeam])) {
    if (!equipo?.name) throw new Error('La API ha devuelto un partido de liga sin equipo')
    equipos.set(equipo.id, {
      id: aId(equipo.name),
      id_fuente: String(equipo.id),
      nombre: equipo.name,
      nombre_corto: equipo.shortName ?? undefined,
      escudo: equipo.crest ?? undefined,
    })
  }

  const estadios = new Map(teams.map((equipo) => [equipo.id, equipo.venue]))
  return {
    fuente: 'football-data',
    competicion: { id, nombre, tipo: 'clubes', pais, escudo: competition?.emblem ?? undefined },
    temporada: { nombre: a === b ? a : `${a}/${b.slice(2)}`, inicio, fin, codigo_fuente: codigo },
    fases: [{ id: 'liga', nombre: 'Liga', tipo: 'liga' }],
    equipos: [...equipos.values()],
    partidos: matches.map((m) => convertirPartido(m, estadios)),
  }
}
