// Trae competiciones enteras de football-data.org y las guarda. Se puede repetir cuando se quiera.
import { setTimeout as esperar } from 'node:timers/promises'
import { avisar, cargarEntorno, Fallo, leerArgumentos } from './lib/consola.js'
import { COMPETICIONES, convertir } from './lib/footballData.js'
import { competicionesDeLaApi, guardar, registrar } from './lib/guardar.js'

// Cada competición son 2 peticiones y la API permite 10 por minuto
const PAUSA = 15_000

async function pedir(codigo, ruta) {
  const clave = process.env.FOOTBALL_API_KEY?.trim()
  if (!clave) throw new Fallo('Falta FOOTBALL_API_KEY en .env')

  let respuesta
  try {
    respuesta = await fetch(`https://api.football-data.org/v4/competitions/${codigo}/${ruta}`, {
      headers: { 'X-Auth-Token': clave },
      signal: AbortSignal.timeout(30_000),
    })
  } catch (error) {
    throw new Fallo(`No se ha podido conectar con football-data.org: ${error.cause?.message ?? error.message}`)
  }
  const datos = await respuesta.json().catch(() => ({}))
  if (respuesta.status === 429) throw new Fallo('Demasiadas peticiones a football-data.org. Espera un minuto y repite.')
  if (!respuesta.ok) throw new Fallo(`football-data.org responde ${respuesta.status}: ${datos.message ?? 'sin explicación'}`)
  return datos
}

function resumir({ temporada, fases, partidos }) {
  console.log(`\n${partidos.length} partidos, del ${temporada.inicio} al ${temporada.fin}`)
  for (const fase of fases) {
    const suyos = partidos.filter((p) => p.fase === fase.id)
    const huecos = suyos.filter((p) => p.id.startsWith('hueco-')).length
    const sinHora = suyos.filter((p) => !p.comienzo && p.estado === 'programado').length
    const sinEquipo = suyos.filter((p) => !p.local || !p.visitante).length - huecos
    console.log(`  ${`${fase.nombre}:`.padEnd(18)} ${suyos.length}`
      + (sinHora ? `, ${sinHora} con la hora por confirmar` : '')
      + (sinEquipo ? `, ${sinEquipo} sin equipos todavía` : '')
      + (huecos ? `, ${huecos} por publicar` : ''))
  }
}

async function actualizar(id, opciones) {
  const { codigo } = COMPETICIONES[id]
  // Sin indicar temporada, la API devuelve la actual
  const [partidos, equipos] = await Promise.all([pedir(codigo, 'matches'), pedir(codigo, 'teams')])
  let datos
  try {
    datos = convertir(id, partidos, equipos)
  } catch (error) {
    throw new Fallo(`Los datos de football-data.org no son los esperados. No se ha guardado nada.\n  ${error.message}`)
  }
  if (!datos) {
    console.log('\nDe la temporada nueva solo se han publicado las rondas previas. No hay nada que guardar todavía.')
    return null
  }
  resumir(datos)
  return guardar(datos, opciones)
}

try {
  const { probar, valores: [pedida, ...resto] } = leerArgumentos()
  if ((pedida !== 'todas' && !Object.hasOwn(COMPETICIONES, pedida ?? '')) || resto.length > 0) {
    throw new Fallo('Uso: npm run actualizar -- COMPETICION [--probar]\n'
      + '  todas: las que ya están guardadas y vienen de la API\n'
      + `  o una: ${Object.keys(COMPETICIONES).join(', ')}`)
  }
  cargarEntorno()

  const ids = pedida === 'todas' ? await competicionesDeLaApi() : [pedida]
  if (ids.length === 0) throw new Fallo('Todavía no hay ninguna competición de la API guardada.')
  for (const [i, id] of ids.entries()) {
    if (i > 0) await esperar(PAUSA)
    if (ids.length > 1) console.log(`\n──── ${id} ────`)
    try {
      if (!COMPETICIONES[id]) throw new Fallo(`Falta «${id}» en scripts/lib/footballData.js`)
      const summary = await actualizar(id, { probar })
      if (!probar) await registrar(id, { summary })
    } catch (error) {
      avisar(error) // sigue con las demás y al final termina en error
      if (!probar) await registrar(id, { error })
    }
  }
} catch (error) {
  avisar(error)
}
