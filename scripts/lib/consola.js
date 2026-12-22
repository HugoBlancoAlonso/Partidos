import { existsSync } from 'node:fs'

export const salir = (mensaje) => {
  console.error(`\n✗ ${mensaje}\n`)
  process.exit(1)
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
