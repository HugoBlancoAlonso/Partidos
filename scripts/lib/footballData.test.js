import assert from 'node:assert/strict'
import { test } from 'node:test'
import { convertirLiga } from './footballData.js'

const barca = { id: 81, name: 'FC Barcelona', shortName: 'Barça', crest: 'https://crests.football-data.org/81.png' }
const alaves = { id: 263, name: 'Deportivo Alavés', shortName: 'Alavés', crest: null }
const partido = (cambios) => ({
  id: 1, utcDate: '2026-08-15T19:00:00Z', status: 'TIMED', matchday: 1, stage: 'REGULAR_SEASON',
  season: { startDate: '2026-08-15', endDate: '2027-05-30' },
  homeTeam: barca, awayTeam: alaves, score: { duration: 'REGULAR', fullTime: { home: null, away: null } }, ...cambios,
})
const convertir = (...cambios) => convertirLiga('laliga', { matches: cambios.map(partido) }, { teams: [{ id: 81, venue: 'Camp Nou' }] })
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
  assert.throws(() => convertir({ stage: 'FINAL' }), /fase todavía no preparada/)
  assert.throws(() => convertir(), /no ha devuelto partidos/)
})
