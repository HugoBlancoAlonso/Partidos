import assert from 'node:assert/strict'
import { test } from 'node:test'
import { matchColors } from './matchColors.js'
import { daysLabel } from './matchDate.js'

const colores = (a, b) => { const { home, away } = matchColors(a, b); return [home?.color, away?.color] }

test('cada equipo pone su color principal', () => {
  assert.deepEqual(colores(['#ffffff', '#c8102e'], ['#1d4ed8', '#ffffff']), ['#ffffff', '#1d4ed8'])
  assert.deepEqual(colores(undefined, ['#1d4ed8']), [undefined, '#1d4ed8'])
})

test('si visten igual, el visitante usa el segundo', () => {
  assert.deepEqual(colores(['#c8102e', '#ffffff'], ['#c8102e', '#1a1a1a']), ['#c8102e', '#1a1a1a'])
  assert.deepEqual(colores(['#c8102e'], ['#c8102e']), ['#c8102e', '#c8102e'])
})

test('los colores claros van más suaves', () => {
  const { home, away } = matchColors(['#ffffff'], ['#1d4ed8'])
  assert.deepEqual([home.strength, away.strength], ['22%', '45%'])
})

test('cuánto falta para un partido', () => {
  const hoy = new Date(2026, 11, 22, 23, 50)
  const casos = {
    '2026-12-22': ['', 'Hoy'], '2026-12-23': ['', 'Mañana'], '2026-12-21': ['', 'Ayer'],
    '2027-01-02': ['Faltan', '11 días'], '2026-12-19': ['Hace', '3 días'], 'Por definir': null,
  }
  for (const [fecha, esperado] of Object.entries(casos)) assert.deepEqual(daysLabel(fecha, hoy), esperado, fecha)
})
