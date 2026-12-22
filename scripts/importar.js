// Importa una competición desde un archivo. Guía: competiciones/README.md
import { existsSync, readFileSync } from 'node:fs'

const args = process.argv.slice(2)
const probar = args.includes('--probar')
const [archivo, ...resto] = args.filter((arg) => arg !== '--probar')

const salir = (mensaje) => {
  console.error(`\n✗ ${mensaje}\n`)
  process.exit(1)
}

if (!archivo || resto.length > 0) {
  salir('Uso: npm run importar -- competiciones/archivo.json [--probar]')
}

if (existsSync('.env.importar')) process.loadEnvFile('.env.importar')
const url = process.env.SUPABASE_URL?.trim().replace(/\/+$/, '')
const clave = process.env.SUPABASE_SECRET_KEY?.trim()
if (!url || !clave) {
  salir('Faltan SUPABASE_URL y SUPABASE_SECRET_KEY en .env.importar. Mira competiciones/README.md.')
}
if (clave.startsWith('sb_publishable_')) {
  salir('Esa clave es la pública. Hace falta la que empieza por sb_secret_.')
}

let datos
try {
  datos = JSON.parse(readFileSync(archivo, 'utf8').replace(/^\uFEFF/, ''))
} catch (error) {
  salir(error.code === 'ENOENT'
    ? `No existe el archivo ${archivo}`
    : `El archivo no es un JSON válido. Suele faltar o sobrar una coma.\n  ${error.message}`)
}

console.log(`\nProyecto: ${new URL(url).hostname.split('.')[0]}`)

let respuesta
try {
  respuesta = await fetch(`${url}/rest/v1/rpc/import_season`, {
    method: 'POST',
    headers: {
      apikey: clave,
      // Las claves antiguas son JWT y también van aquí
      ...(clave.startsWith('ey') && { Authorization: `Bearer ${clave}` }),
      'Content-Type': 'application/json',
    },
    body: JSON.stringify({ p: datos, p_probar: probar }),
    signal: AbortSignal.timeout(60_000),
  })
} catch (error) {
  salir(`No se ha podido conectar con Supabase: ${error.cause?.message ?? error.message}`)
}

const cuerpo = await respuesta.json().catch(() => ({}))
if (!respuesta.ok) {
  if (respuesta.status === 401) salir('Supabase no acepta la clave de .env.importar.')
  if (cuerpo.code === 'PGRST202') salir('A esta base le falta el importador. Ejecuta antes: npm run db:push')
  const detalle = cuerpo.details ? `\n  - ${cuerpo.details.split('\n').join('\n  - ')}` : ''
  salir(`${cuerpo.message ?? `Error ${respuesta.status}`}${detalle}`)
}

const r = cuerpo
console.log(`${r.competicion} ${r.temporada}`)
console.log(`  Partidos nuevos:       ${r.nuevos}`)
console.log(`  Partidos actualizados: ${r.actualizados}`)
console.log(`  Partidos sin cambios:  ${r.sin_cambios}`)
if (r.equipos_nuevos.length) console.log(`  Equipos nuevos (${r.equipos_nuevos.length}): ${r.equipos_nuevos.join(', ')}`)
if (r.no_estan_en_el_archivo.length) {
  console.log(`  ⚠ Siguen en la base pero no en el archivo: ${r.no_estan_en_el_archivo.join(', ')}`)
}
console.log(probar ? '\n✓ Prueba correcta. No se ha guardado nada.\n' : '\n✓ Guardado.\n')
