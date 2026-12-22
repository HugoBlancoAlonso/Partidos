// Importa una competición desde un archivo. Guía: competiciones/README.md
import { readFileSync } from 'node:fs'
import { avisar, cargarEntorno, Fallo, leerArgumentos } from './lib/consola.js'
import { guardar, registrar } from './lib/guardar.js'

function leer(archivo) {
  try {
    return JSON.parse(readFileSync(archivo, 'utf8').replace(/^\uFEFF/, ''))
  } catch (error) {
    throw new Fallo(error.code === 'ENOENT'
      ? `No existe el archivo ${archivo}`
      : `El archivo no es un JSON válido. Suele faltar o sobrar una coma.\n  ${error.message}`)
  }
}

try {
  const { probar, valores: [archivo, ...resto] } = leerArgumentos()
  if (!archivo || resto.length > 0) {
    throw new Fallo('Uso: npm run importar -- competiciones/archivo.json [--probar]')
  }
  cargarEntorno()
  const datos = leer(archivo)
  const id = datos.competicion?.id ?? archivo
  try {
    const summary = await guardar(datos, { probar })
    if (!probar) await registrar(id, { summary })
  } catch (error) {
    if (!probar) await registrar(id, { error })
    throw error
  }
} catch (error) {
  avisar(error)
}
