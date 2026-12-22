// Trae una competición entera de football-data.org y la guarda. Se puede repetir cuando se quiera.
import { cargarEntorno, leerArgumentos, salir } from './lib/consola.js'
import { COMPETICIONES, convertir } from './lib/footballData.js'
import { guardar } from './lib/guardar.js'

const { probar, valores: [id, ...resto] } = leerArgumentos()
if (!Object.hasOwn(COMPETICIONES, id ?? '') || resto.length > 0) {
  salir(`Uso: npm run actualizar -- COMPETICION [--probar]\n  Competiciones: ${Object.keys(COMPETICIONES).join(', ')}`)
}

cargarEntorno()
const clave = process.env.FOOTBALL_API_KEY?.trim()
if (!clave) salir('Falta FOOTBALL_API_KEY en .env')

async function pedir(ruta) {
  let respuesta
  try {
    respuesta = await fetch(`https://api.football-data.org/v4/competitions/${COMPETICIONES[id].codigo}/${ruta}`, {
      headers: { 'X-Auth-Token': clave },
      signal: AbortSignal.timeout(30_000),
    })
  } catch (error) {
    salir(`No se ha podido conectar con football-data.org: ${error.cause?.message ?? error.message}`)
  }
  const datos = await respuesta.json().catch(() => ({}))
  if (respuesta.status === 429) salir('Demasiadas peticiones a football-data.org. Espera un minuto y repite.')
  if (!respuesta.ok) salir(`football-data.org responde ${respuesta.status}: ${datos.message ?? 'sin explicación'}`)
  return datos
}

let datos
try {
  // Sin indicar temporada, la API devuelve la actual
  const [partidos, equipos] = await Promise.all([pedir('matches'), pedir('teams')])
  datos = convertir(id, partidos, equipos)
} catch (error) {
  salir(`Los datos de football-data.org no son los esperados. No se ha guardado nada.\n  ${error.message}`)
}

if (!datos) {
  console.log('\nDe la temporada nueva solo se han publicado las rondas previas. No hay nada que guardar todavía.\n')
  process.exit(0)
}

console.log(`\n${datos.partidos.length} partidos, del ${datos.temporada.inicio} al ${datos.temporada.fin}`)
for (const fase of datos.fases) {
  const partidos = datos.partidos.filter((p) => p.fase === fase.id)
  const huecos = partidos.filter((p) => p.id.startsWith('hueco-')).length
  const sinHora = partidos.filter((p) => !p.comienzo && p.estado === 'programado').length
  const sinEquipo = partidos.filter((p) => !p.local || !p.visitante).length - huecos
  console.log(`  ${`${fase.nombre}:`.padEnd(18)} ${partidos.length}`
    + (sinHora ? `, ${sinHora} con la hora por confirmar` : '')
    + (sinEquipo ? `, ${sinEquipo} sin equipos todavía` : '')
    + (huecos ? `, ${huecos} por publicar` : ''))
}
await guardar(datos, { probar })
