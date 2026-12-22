import assert from 'node:assert/strict'
import { test } from 'node:test'
import { convertir as convertirDatos } from './footballData.js'

const barca = { id: 81, name: 'FC Barcelona', shortName: 'Barça', crest: 'https://crests.football-data.org/81.png' }
const alaves = { id: 263, name: 'Deportivo Alavés', shortName: 'Alavés', crest: null }
const partido = (cambios) => ({
  id: 1, utcDate: '2026-08-15T19:00:00Z', status: 'TIMED', matchday: 1, stage: 'REGULAR_SEASON',
  season: { startDate: '2026-08-15', endDate: '2027-05-30' },
  homeTeam: barca, awayTeam: alaves, score: { duration: 'REGULAR', fullTime: { home: null, away: null } }, ...cambios,
})
const convertir = (...cambios) => convertirDatos('laliga', { matches: cambios.map(partido) }, { teams: [{ id: 81, venue: 'Camp Nou' }] })
const primero = (cambios) => JSON.parse(JSON.stringify(convertir(cambios).partidos[0]))

test('un partido con hora confirmada', () => {
  assert.deepEqual(primero({}), {
    id: '1', fase: 'liga', jornada: 1, local: 'fc-barcelona', visitante: 'deportivo-alaves',
    comienzo: '2026-08-15T19:00:00Z', estado: 'programado', estadio: 'Camp Nou',
  })
})

test('sin confirmar o aplazado: solo el día, el de España', () => {
  for (const status of ['SCHEDULED', 'POSTPONED']) {
    const p = primero({ status, utcDate: '2027-01-09T23:30:00Z' })
    assert.equal(p.fecha, '2027-01-10')
    assert.equal(p.comienzo, undefined)
  }
})

test('resultados', () => {
  const score = { fullTime: { home: 2, away: 0 } }
  assert.deepEqual(primero({ status: 'FINISHED', score }).resultado, [2, 0])
  assert.equal(primero({ status: 'PAUSED', score }).estado, 'en_juego')
  assert.equal(primero({ status: 'FINISHED' }).estado, 'en_juego', 'terminado sin resultado todavía')
})

test('temporada y equipos', () => {
  const { temporada, equipos } = convertir({}, { id: 2, utcDate: '2027-06-02T19:00:00Z' })
  assert.deepEqual([temporada.nombre, temporada.inicio, temporada.fin], ['2026/27', '2026-08-15', '2027-06-02'])
  assert.deepEqual(equipos.map((e) => [e.id, e.id_fuente]), [['fc-barcelona', '81'], ['deportivo-alaves', '263']])
})

test('lo que no se entiende da error en vez de guardarse mal', () => {
  assert.throws(() => convertir({ status: 'OTRO' }), /estado desconocido/)
  assert.throws(() => convertir({ stage: 'FINAL' }), /fase no prevista/)
  assert.throws(() => convertir(), /no ha devuelto partidos/)
})

// Champions --------------------------------------------------------------------
const nadie = { id: null, name: null, shortName: null, crest: null }
const championsConHuecos = (...cambios) => JSON.parse(JSON.stringify(convertirDatos(
  'champions-league',
  { matches: cambios.map((c, i) => partido({ id: i + 1, season: { startDate: '2026-07-07', endDate: '2027-01-27' }, ...c })) },
  { teams: [{ id: 81, venue: 'Camp Nou' }] },
)))
const esHueco = (p) => p.id.startsWith('hueco-')
const champions = (...cambios) => {
  const datos = championsConHuecos(...cambios)
  return { ...datos, partidos: datos.partidos.filter((p) => !esHueco(p)) }
}
const liga = { stage: 'LEAGUE_STAGE', utcDate: '2026-09-08T19:00:00Z' }

test('Champions: la final va la última y no usa el estadio del local', () => {
  const { fases, partidos: [, final] } = champions(liga, { stage: 'FINAL', matchday: 1, utcDate: '2027-06-05T19:00:00Z' })
  assert.deepEqual([fases.at(-1).id, fases.at(-1).tipo], ['final', 'eliminatoria'])
  assert.deepEqual([final.fase, final.cruce, final.estadio, final.jornada], ['final', 'final-2', undefined, undefined])
})

test('Champions: cruces sin equipos', () => {
  const { partidos: [, p], equipos } = champions(liga, { stage: 'LAST_16', status: 'SCHEDULED', utcDate: '2027-03-09T00:00:00Z', homeTeam: nadie, awayTeam: nadie })
  assert.deepEqual(p, { id: '2', fase: 'octavos', fecha: '2027-03-09', estado: 'programado' })
  assert.equal(equipos.length, 2)
})

test('Champions: une la ida y la vuelta aunque lleguen desordenadas', () => {
  const { partidos } = champions(liga,
    { stage: 'SEMI_FINALS', utcDate: '2027-05-04T19:00:00Z', homeTeam: alaves, awayTeam: barca },
    { stage: 'SEMI_FINALS', utcDate: '2027-04-27T19:00:00Z' })
  assert.deepEqual(partidos.slice(1).map((p) => [p.cruce, p.ida_vuelta]), [['semifinales-3', 'vuelta'], ['semifinales-3', 'ida']])
  assert.equal(champions(liga, { stage: 'SEMI_FINALS' }).partidos[1].cruce, undefined, 'con un solo partido, espera')
})

test('Champions: los penaltis no se suman al resultado', () => {
  const con = (score) => champions({ ...liga, stage: 'FINAL', status: 'FINISHED', score }).partidos[0]
  const p = con({ duration: 'PENALTY_SHOOTOUT', fullTime: { home: 7, away: 6 }, regularTime: { home: 1, away: 1 }, extraTime: { home: 0, away: 0 }, penalties: { home: 6, away: 5 } })
  assert.deepEqual([p.resultado, p.prorroga, p.penaltis], [[1, 1], true, [6, 5]])
  const q = con({ duration: 'EXTRA_TIME', fullTime: { home: 2, away: 1 }, regularTime: { home: 1, away: 1 }, extraTime: { home: 1, away: 0 }, penalties: { home: 0, away: 0 } })
  assert.deepEqual([q.resultado, q.prorroga, q.penaltis], [[2, 1], true, undefined])
})

test('Champions: deja fuera las rondas previas', () => {
  const { partidos, temporada } = champions(
    { stage: 'QUALIFICATION_ROUND_1', utcDate: '2026-07-07T19:00:00Z' }, { stage: 'PLAYOFFS', utcDate: '2026-08-18T19:00:00Z' },
    liga, { stage: 'PLAYOFFS', utcDate: '2027-02-16T20:00:00Z' })
  assert.deepEqual(partidos.map((p) => p.fase), ['fase-liga', 'play-off'])
  assert.deepEqual([temporada.nombre, temporada.inicio, temporada.fin], ['2026/27', '2026-09-08', '2027-06-05'])
})

test('Champions: huecos hasta que la API publica los cruces', () => {
  const contar = (...cambios) => {
    const datos = championsConHuecos(...cambios)
    const huecos = datos.partidos.filter(esHueco)
    assert.equal(new Set(huecos.map((p) => p.id)).size, huecos.length)
    return { datos, huecos, de: (fase) => datos.partidos.filter((p) => p.fase === fase).length }
  }
  const { datos, huecos } = contar(liga)
  assert.equal(huecos.length, 45)
  assert.equal(datos.temporada.fin, '2027-06-05')
  assert.deepEqual(huecos.at(-1), { id: 'hueco-final-1', fase: 'final', fecha: '2027-06-05' })

  // Publicada una ida y la final: sus huecos se van y el total no cambia
  const parte = contar(liga, { stage: 'LAST_16', utcDate: '2027-03-10T20:00:00Z' }, { stage: 'FINAL', utcDate: '2027-06-05T19:00:00Z' })
  assert.deepEqual([parte.huecos.length, parte.de('octavos'), parte.de('final')], [43, 16, 1])
  assert.equal(parte.huecos.filter((p) => p.id.includes('octavos-ida')).length, 7)

  // Una ida aplazada a los días de la vuelta tampoco descuadra el total
  const semis = ['2027-04-27', '2027-05-06', '2027-05-04', '2027-05-05'].map((dia) => ({ stage: 'SEMI_FINALS', utcDate: `${dia}T19:00:00Z` }))
  assert.equal(contar(liga, ...semis).de('semifinales'), 4)
})

test('Champions: cambio de temporada', () => {
  const season = { startDate: '2027-07-06', endDate: '2028-06-03' }
  assert.equal(championsConHuecos({ season, stage: 'QUALIFICATION_ROUND_1', utcDate: '2027-07-06T19:00:00Z' }), null)
  assert.throws(() => championsConHuecos({ ...liga, season }), /Falta el calendario de eliminatorias de 2027\/28/)
})

test('letras que no son del español', () => {
  const { equipos } = convertir({ homeTeam: { id: 1, name: 'FK Bodø/Glimt' }, awayTeam: { id: 2, name: 'ŠK Slovan Bratislava' } })
  assert.deepEqual(equipos.map((e) => e.id), ['fk-bodo-glimt', 'sk-slovan-bratislava'])
})

test('colores de los clubes', () => {
  const colores = (clubColors) => convertirDatos('laliga', { matches: [partido()] }, { teams: [{ id: 81, clubColors }] }).equipos[0].colores
  assert.deepEqual(colores('Red / Navy Blue / Orange'), ['#c8102e', '#1e3a8a'])
  assert.deepEqual(colores('White / Turquesa'), ['#ffffff'])
  assert.equal(colores(null), undefined)
})
