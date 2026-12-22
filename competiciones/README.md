# Meter una competición

## Si está en la API

Las grandes ligas y la Champions llegan solas de football-data.org. Un comando las trae enteras, con horarios y resultados, y se puede repetir para actualizarlas:

```
npm run actualizar -- laliga --probar
npm run actualizar -- laliga
```

La Champions es `champions-league`. Se guarda desde la fase de liga: las rondas previas de verano no.

Sus eliminatorias se crean desde el principio como huecos sin equipos, para que el total sea correcto. Cuando la API publica un partido, ocupa el sitio de un hueco. Cada temporada hay que añadir sus fechas en `scripts/lib/footballData.js`.

### Actualización automática

GitHub actualiza cada día todas las competiciones que vienen de la API (`.github/workflows/actualizar-partidos.yml`). Al guardar una nueva, por ejemplo con `npm run actualizar -- premier-league`, se incluye sola desde el día siguiente. Las escritas a mano no se tocan.

También se puede lanzar desde **Actions > Actualizar partidos > Run workflow**. **Si falla, llega un correo:** se abre una incidencia en GitHub que menciona al dueño del repositorio y explica qué ha pasado. Se cierra sola cuando la actualización vuelve a funcionar. Para probar el aviso, marca **Simular un fallo** al lanzarla a mano.

Cada importación queda apuntada en la tabla `import_log`: fecha, competición, qué cambió y el error si lo hubo.

Necesita tres secretos en **Settings > Secrets and variables > Actions**: `SUPABASE_URL`, `SUPABASE_SECRET_KEY` y `FOOTBALL_API_KEY`.

Con `--probar` no se guarda nada. Las competiciones disponibles están en `scripts/lib/footballData.js`. Hace falta la configuración de más abajo y `FOOTBALL_API_KEY` en `.env`.

## Si se escribe a mano

Cada competición es un archivo `.json` en esta carpeta. El formato es el mismo para lo que se escribe a mano y para lo que llega de una API.

### Pasos

1. Copia `ejemplo.json` y cámbiale el nombre, por ejemplo `liga-de-naciones-2026-27.json`.
2. Rellénalo.
3. Pruébalo. No guarda nada y te dice qué está mal o qué pasaría:

   ```
   npm run importar -- competiciones/liga-de-naciones-2026-27.json --probar
   ```

4. Guárdalo con el mismo comando, sin `--probar`.

Para cambiar una fecha o poner un resultado, edita el archivo y vuelve a importarlo. Solo se cambia lo que sea distinto y nada se duplica.

## Configuración, solo la primera vez

Crea un archivo `.env.importar` en la carpeta del proyecto, con los datos de `partidos-desarrollo`:

```
SUPABASE_URL=https://CODIGO.supabase.co
SUPABASE_SECRET_KEY=sb_secret_...
```

La clave está en Supabase, en **Settings > API Keys > Secret keys**. Da acceso a toda la base: no la pongas en `.env`, no la compartas y no la subas a GitHub. Este archivo ya está en `.gitignore`.

## Los campos

**Obligatorios en todos los partidos:** `id` y `fase`. Lo que no se sepa todavía no se escribe: nada de «Por definir».

### Competición y temporada

| Campo | Qué es |
| --- | --- |
| `competicion.id` | Nombre corto en minúsculas, sin tildes y con guiones. No se cambia nunca, ni de un año a otro. |
| `competicion.tipo` | `clubes` o `selecciones` |
| `competicion.pais` | Opcional. Código de dos letras: `ES` |
| `temporada.nombre` | `2026/27`, o `2026` si empieza y acaba el mismo año |
| `temporada.inicio`, `fin` | Primer y último día. La competición sale como terminada al pasar `fin`, así que pon el día de la final aunque falten partidos por meter. |

Cada año se hace un archivo nuevo con el mismo `competicion.id` y otra `temporada.nombre`.

### Fases

En el orden en que se juegan. `tipo` es `liga`, `grupos` o `eliminatoria`.

### Equipos

Todos los que aparecen en los partidos. El `id` de un equipo tiene que ser siempre el mismo en todas las competiciones: así, al seguirlo, salen todos sus partidos. Al probar, revisa la lista de **equipos nuevos**: si aparece uno que ya existía, el `id` está escrito de otra forma.

Si el equipo ya existe, no se le cambia el nombre.

| Campo | Ejemplo | Qué es |
| --- | --- | --- |
| `nombre_corto` | `"Cultural"` | Opcional |
| `pais` | `"ES"` | En las selecciones, sirve para poner la bandera. Inglaterra es `GB-ENG`. |
| `escudo` | `"/escudos/cultural.png"` | Opcional. Una dirección web o una imagen de la carpeta `public/`. Sin él, la web dibuja uno con las iniciales. |
| `colores` | `["#ffffff", "#c8102e"]` | Opcional. Uno o dos: el principal es el fondo del escudo con iniciales. |

### Partidos

| Campo | Ejemplo | Qué es |
| --- | --- | --- |
| `id` | `"1"` | Distinto para cada partido de la temporada. No lo cambies después de importar. |
| `fase` | `"liga"` | El `id` de una de las fases |
| `jornada` | `1` | |
| `grupo` | `"Grupo A"` | Solo en fases de grupos |
| `local`, `visitante` | `"cd-marisma"` | El `id` de cada equipo |
| `fecha` | `"2026-09-06"` | Puede ir sin hora |
| `hora` | `"18:30"` | Hora de España |
| `estadio`, `ciudad` | `"León"` | |
| `estado` | `"terminado"` | `programado` (si no pones nada), `en_juego`, `terminado`, `aplazado`, `suspendido` o `cancelado` |
| `resultado` | `[2, 1]` | Goles del local y del visitante, con la prórroga incluida y sin los penaltis |
| `prorroga` | `true` | Solo si la hubo |
| `penaltis` | `[4, 3]` | Solo si los hubo |

### Eliminatorias

| Campo | Ejemplo | Qué es |
| --- | --- | --- |
| `cruce` | `"SF1"` | Nombre del cruce. La ida y la vuelta llevan el mismo. |
| `ida_vuelta` | `"ida"` | `ida` o `vuelta`. Si es a un partido, no se pone. |
| `local_texto`, `visitante_texto` | `"Ganador semifinal 1"` | Lo que se lee mientras no hay equipo |
| `local_de`, `visitante_de` | `"ganador:SF1"` | De qué cruce sale el equipo: `ganador:` o `perdedor:` |

Con `local_de` y `visitante_de`, **el clasificado se coloca solo** al importar los resultados del cruce anterior. Cuenta el global de la ida y la vuelta, y si hay empate, los penaltis. Si corriges un resultado, también se corrige la ronda siguiente.

Si sabes el equipo, escribe `local` en lugar de `local_de`: no pueden ir los dos.

### Solo para las API

`fuente`, `temporada.codigo_fuente`, `id_fuente` en cada equipo y `comienzo` en cada partido (la hora exacta, `2026-08-15T19:00:00Z`, en lugar de `fecha` y `hora`). A mano no se usan.

## Cambio de temporada

La competición y los equipos son los mismos: solo se añade una temporada. Lo que cada uno sigue y lo que ha visto se conserva. La web muestra la temporada anterior, como terminada, hasta el día en que empieza la nueva.

### Cada verano

- [ ] **Ligas de la API (LaLiga, Premier…):** nada. La temporada nueva entra sola cuando la publica la API.
- [ ] **Champions:** añadir sus fechas en `calendario`, en `scripts/lib/footballData.js`. Son el primer día de cada ida y de cada vuelta, y la final. La UEFA las publica antes del verano. Si faltan, la actualización diaria avisa por correo y no guarda la Champions hasta que estén.
- [ ] **Primera RFEF y Liga de Naciones:** copiar el archivo del año anterior con otro nombre y cambiar:
  - `temporada.nombre`, `inicio` y `fin`.
  - Los equipos que suben y bajan. Los que siguen, con el mismo `id`.
  - Los partidos, sin resultados. Los `id` se pueden repetir, porque son de otra temporada.
- [ ] Probar con `--probar` y revisar los **equipos nuevos**: solo deberían salir los que no habían estado nunca.

No borres los archivos de años anteriores.

Si se te olvida cambiar el nombre de la temporada, o lo escribes de otra forma, el importador lo detecta y no guarda nada.

## Qué no hace

- No borra partidos reales. Si quitas un partido del archivo, avisa de que sigue en la base.
- No sabe quién pasa de una fase de grupos. Esos equipos se escriben a mano.
