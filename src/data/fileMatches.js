// Colores y resultados que la base antigua no tiene. Salen de los mismos archivos que se importan en la nueva.
// Provisional: cuando la web use la base nueva, vendrán con cada partido (paso 5.21 de la ruta).
import nationsLeague from '../../competiciones/liga-de-naciones-2026-27.json';
import primeraRfef from '../../competiciones/primera-rfef-2026-27.json';
import { parseMatchDate } from '../utils/matchDate';
import { teamColor } from '../utils/teamInitials';
import { getFlagUrl } from './countryFlags';
import provisionalColors from './provisionalColors';

const WEEK = 7 * 24 * 60 * 60 * 1000;
const colors = new Map();
const results = new Map();

for (const { equipos, partidos } of [primeraRfef, nationsLeague]) {
  const names = new Map(equipos.map(({ id, nombre }) => [id, nombre]));
  for (const { nombre, colores } of equipos) colors.set(nombre, colores);
  for (const { local, visitante, fecha, resultado, penaltis } of partidos) {
    if (resultado) {
      results.set(`${names.get(local)}|${names.get(visitante)}`, { fecha, goals: resultado, penalties: penaltis });
    }
  }
}

export function getTeamColors(name) {
  if (!name) return undefined;
  const known = colors.get(name) ?? provisionalColors[name];
  // Un club sin colores conocidos usa el mismo que su escudo con iniciales
  return known ?? (getFlagUrl(name) ? undefined : [teamColor(name)]);
}

export function getMatchResult(match) {
  const result = results.get(`${match.equipo_local}|${match.equipo_visitante}`);
  if (!result) return null;
  // Los mismos equipos pueden haberse enfrentado en otra competición
  const date = parseMatchDate(match.fecha);
  return date && Math.abs(date - parseMatchDate(result.fecha)) > WEEK ? null : result;
}
