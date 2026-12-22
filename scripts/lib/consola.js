import { existsSync } from 'node:fs'

// Un fallo que se explica con su mensaje, sin enseñar el código
export class Fallo extends Error {}

export function avisar(error) {
  console.error(`\n✗ ${error instanceof Fallo ? error.message : error.stack}\n`)
  process.exitCode = 1
}

// Lee los datos de conexión. Si uno está repetido, manda el primer archivo.
export function cargarEntorno() {
  for (const archivo of ['.env.importar', '.env']) {
    if (existsSync(archivo)) process.loadEnvFile(archivo)
  }
}

// Separa --probar del resto de lo escrito en la terminal
export function leerArgumentos() {
  const args = process.argv.slice(2)
  return {
    probar: args.includes('--probar'),
    valores: args.filter((arg) => arg !== '--probar'),
  }
}
