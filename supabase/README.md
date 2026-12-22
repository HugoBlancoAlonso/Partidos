# Base de datos

La estructura vive en `migrations/`. Cada archivo se aplica una sola vez y en orden.

| Archivo | Qué crea |
| --- | --- |
| `…_catalogo.sql` | Competiciones, temporadas, fases y equipos |
| `…_partidos.sql` | Partidos |
| `…_usuarios.sql` | Perfiles, qué sigue cada uno y partidos vistos |
| `…_permisos.sql` | Quién puede leer y cambiar cada tabla |
| `…_progreso.sql` | Temporada actual y totales para la pantalla de inicio |
| `…_importador.sql` | Entrada de partidos, con sus comprobaciones. Guía en `competiciones/README.md` |
| `…_huecos.sql` | Eliminatorias sin publicar que se sustituyen solas |
| `…_eliminatorias_y_banderas.sql` | Clasificados que se colocan solos y banderas de las selecciones |
| `…_colores.sql` | Colores de cada equipo |
| `…_registro.sql` | Registro de importaciones |
| `…_cambio_de_temporada.sql` | Protecciones al añadir una temporada nueva |

## Crearla en un proyecto de Supabase

La primera vez, para conectar con el proyecto de **desarrollo**:

```
npx supabase@3.7.0 login
npx supabase@3.7.0 link --project-ref CODIGO_DEL_PROYECTO
```

Y cada vez que haya migraciones nuevas:

```
npm run db:push
```

## Cambiar algo

1. No edites una migración que ya se haya aplicado: crea otra con `npx supabase@3.7.0 migration new nombre`.
2. Si añades una tabla, activa RLS y da sus permisos en la misma migración. Nada se publica solo.
3. Añade su prueba en `tests/`. GitHub crea la base desde cero y ejecuta las pruebas en cada pull request.

`rls_policies.sql` es de la base de datos antigua, la que usa la web publicada. Se borrará cuando la web pase a la nueva.
