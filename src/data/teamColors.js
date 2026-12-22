// Colores de los equipos, de los mismos archivos que se importan en la base.
// Provisional: cuando la web use la base nueva, vendrán con cada equipo (paso 5.21 de la ruta).
import nationsLeague from '../../competiciones/liga-de-naciones-2026-27.json';
import primeraRfef from '../../competiciones/primera-rfef-2026-27.json';

const teamColors = new Map(
  [primeraRfef, nationsLeague].flatMap(({ equipos }) => equipos.map(({ nombre, colores }) => [nombre, colores])),
);

export const getTeamColors = (name) => teamColors.get(name);
