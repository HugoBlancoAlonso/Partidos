import assert from 'node:assert/strict'
import { test } from 'node:test'
import { teamColor, teamInitials, textColor } from './teamInitials.js'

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

test('las letras se leen sobre cualquier color', () => {
  for (const claro of ['#ffffff', '#facc15', '#7dd3fc']) assert.equal(textColor(claro), '#111111')
  for (const oscuro of ['#c8102e', '#1e3a8a', '#15803d', '#1a1a1a']) assert.equal(textColor(oscuro), '#ffffff')
})
