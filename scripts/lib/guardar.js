import { salir } from './consola.js'

// Envía una temporada al importador de la base y enseña el resultado
export async function guardar(datos, { probar }) {
  const url = process.env.SUPABASE_URL?.trim().replace(/\/+$/, '')
  const clave = process.env.SUPABASE_SECRET_KEY?.trim()
  if (!url || !clave) {
    salir('Faltan SUPABASE_URL y SUPABASE_SECRET_KEY en .env.importar. Mira competiciones/README.md.')
  }
  if (clave.startsWith('sb_publishable_')) {
    salir('Esa clave es la pública. Hace falta la que empieza por sb_secret_.')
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

  const r = await respuesta.json().catch(() => ({}))
  if (!respuesta.ok) {
    if (respuesta.status === 401) salir('Supabase no acepta la clave de .env.importar.')
    if (r.code === 'PGRST202') salir('A esta base le falta el importador. Ejecuta antes: npm run db:push')
    const detalle = r.details ? `\n  - ${r.details.split('\n').join('\n  - ')}` : ''
    salir(`${r.message ?? `Error ${respuesta.status}`}${detalle}`)
  }

  console.log(`${r.competicion} ${r.temporada}`)
  console.log(`  Partidos nuevos:       ${r.nuevos}`)
  console.log(`  Partidos actualizados: ${r.actualizados}`)
  console.log(`  Partidos sin cambios:  ${r.sin_cambios}`)
  if (r.huecos_quitados) console.log(`  Huecos sustituidos:    ${r.huecos_quitados}`)
  if (r.equipos_nuevos.length) {
    console.log(`  Equipos nuevos (${r.equipos_nuevos.length}): ${r.equipos_nuevos.join(', ')}`)
  }
  if (r.no_estan_en_el_archivo.length) {
    console.log(`  ⚠ Siguen en la base pero ya no vienen: ${r.no_estan_en_el_archivo.join(', ')}`)
  }
  console.log(probar ? '\n✓ Prueba correcta. No se ha guardado nada.\n' : '\n✓ Guardado.\n')
}
