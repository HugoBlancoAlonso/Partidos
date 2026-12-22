// Importa una competición desde un archivo. Guía: competiciones/README.md
import { readFileSync } from 'node:fs'
import { cargarEntorno, leerArgumentos, salir } from './lib/consola.js'
import { guardar } from './lib/guardar.js'

const { probar, valores: [archivo, ...resto] } = leerArgumentos()
if (!archivo || resto.length > 0) {
  salir('Uso: npm run importar -- competiciones/archivo.json [--probar]')
}

let datos
try {
  datos = JSON.parse(readFileSync(archivo, 'utf8').replace(/^\uFEFF/, ''))
} catch (error) {
  salir(error.code === 'ENOENT'
    ? `No existe el archivo ${archivo}`
    : `El archivo no es un JSON válido. Suele faltar o sobrar una coma.\n  ${error.message}`)
}

cargarEntorno()
await guardar(datos, { probar })
