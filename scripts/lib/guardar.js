import { Fallo } from './consola.js'

function conexion() {
  const url = process.env.SUPABASE_URL?.trim().replace(/\/+$/, '')
  const clave = process.env.SUPABASE_SECRET_KEY?.trim()
  if (!url || !clave) {
    throw new Fallo('Faltan SUPABASE_URL y SUPABASE_SECRET_KEY en .env.importar. Mira competiciones/README.md.')
  }
  if (clave.startsWith('sb_publishable_')) {
    throw new Fallo('Esa clave es la pública. Hace falta la que empieza por sb_secret_.')
  }
  return { url, clave }
}

async function pedir(ruta, opciones) {
  const { url, clave } = conexion()
  let respuesta
  try {
    respuesta = await fetch(`${url}/rest/v1/${ruta}`, {
      ...opciones,
      headers: {
        apikey: clave,
        // Las claves antiguas son JWT y también van aquí
        ...(clave.startsWith('ey') && { Authorization: `Bearer ${clave}` }),
        'Content-Type': 'application/json',
      },
      signal: AbortSignal.timeout(60_000),
    })
  } catch (error) {
    throw new Fallo(`No se ha podido conectar con Supabase: ${error.cause?.message ?? error.message}`)
  }

  if (respuesta.status === 201) return null // guardado, sin respuesta
  const datos = await respuesta.json().catch(() => ({}))
  if (respuesta.ok) return datos
  if (respuesta.status === 401) throw new Fallo('Supabase no acepta la clave SUPABASE_SECRET_KEY.')
  if (datos.code === 'PGRST202') throw new Fallo('A esta base le falta el importador. Ejecuta antes: npm run db:push')
  const detalle = datos.details ? `\n  - ${datos.details.split('\n').join('\n  - ')}` : ''
  throw new Fallo(`${datos.message ?? `Error ${respuesta.status}`}${detalle}`)
}

// Las competiciones guardadas que vienen de la API
export async function competicionesDeLaApi() {
  const filas = await pedir('competitions?select=slug,seasons!inner(source)&seasons.source=eq.football-data&order=id')
  return filas.map((fila) => fila.slug)
}

// Apunta en la base cómo ha ido una importación. Si no se puede, se avisa pero no se da por fallida.
export async function registrar(competition, { summary = null, error = null }) {
  try {
    await pedir('import_log', {
      method: 'POST',
      body: JSON.stringify({ competition, ok: !error, summary, error: error?.message ?? null }),
    })
  } catch (fallo) {
    console.warn(`⚠ No se ha podido apuntar en el registro: ${fallo.message}`)
  }
}

// Envía una temporada al importador de la base y enseña el resultado
export async function guardar(datos, { probar }) {
  console.log(`\nProyecto: ${new URL(conexion().url).hostname.split('.')[0]}`)
  const r = await pedir('rpc/import_season', {
    method: 'POST',
    body: JSON.stringify({ p: datos, p_probar: probar }),
  })

  console.log(`${r.competicion} ${r.temporada}`)
  console.log(`  Partidos nuevos:       ${r.nuevos}`)
  console.log(`  Partidos actualizados: ${r.actualizados}`)
  console.log(`  Partidos sin cambios:  ${r.sin_cambios}`)
  if (r.huecos_quitados) console.log(`  Huecos sustituidos:    ${r.huecos_quitados}`)
  if (r.cruces_rellenados) console.log(`  Cruces rellenados:     ${r.cruces_rellenados}`)
  if (r.equipos_nuevos.length) {
    console.log(`  Equipos nuevos (${r.equipos_nuevos.length}): ${r.equipos_nuevos.join(', ')}`)
  }
  if (r.no_estan_en_el_archivo.length) {
    console.log(`  ⚠ Siguen en la base pero ya no vienen: ${r.no_estan_en_el_archivo.join(', ')}`)
  }
  console.log(probar ? '\n✓ Prueba correcta. No se ha guardado nada.\n' : '\n✓ Guardado.\n')
  return r
}
