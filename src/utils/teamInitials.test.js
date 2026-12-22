import assert from 'node:assert/strict'
import { test } from 'node:test'
import { teamColor, teamInitials } from './teamInitials.js'

test('iniciales de los equipos', () => {
  const casos = {
    'Cultural y Deportiva Leonesa': 'CL', 'Club Deportivo Lugo': 'LUG', 'Real Unión Club': 'RU',
    'Unión Deportiva Logroñés': 'UL', 'Real Avilés Industrial Club de Fútbol': 'RAI', 'España': 'ESP', 'FC': 'FC',
  }
  for (const [nombre, esperado] of Object.entries(casos)) assert.equal(teamInitials(nombre), esperado, nombre)
})

test('el color de un equipo no cambia', () => {
  assert.match(teamColor('España'), /^#[0-9a-f]{6}$/)
  assert.equal(teamColor('España'), teamColor('España'))
})
