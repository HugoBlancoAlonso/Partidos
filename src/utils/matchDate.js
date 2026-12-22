// La fecha o la hora de un partido pueden venir vacías o como "Por definir".
export const UNDEFINED_DATE_LABEL = 'Fecha por definir';

// "2026-12-22" -> Date (hora local). Devuelve null si no es una fecha válida.
export function parseMatchDate(fecha) {
  const parts = /^(\d{4})-(\d{2})-(\d{2})/.exec(fecha || '');
  if (!parts) return null;
  const [year, month, day] = parts.slice(1).map(Number);
  const date = new Date(year, month - 1, day);
  // Descarta fechas imposibles, como el 31 de febrero
  return date.getMonth() === month - 1 && date.getDate() === day ? date : null;
}

// "21:00" o "21:00:00" -> "21:00". Devuelve null si no es una hora válida.
export function parseMatchTime(hora) {
  const parts = /^(\d{1,2}):(\d{2})/.exec(hora || '');
  if (!parts || Number(parts[1]) > 23 || Number(parts[2]) > 59) return null;
  return `${parts[1].padStart(2, '0')}:${parts[2]}`;
}

// Orden cronológico: sin fecha, al final; sin hora, al final de su día.
export function compareMatchDates(a, b) {
  const key = (match) => {
    const date = parseMatchDate(match.fecha);
    if (!date) return Infinity;
    const time = parseMatchTime(match.hora_espana);
    const [hours, minutes] = time ? time.split(':').map(Number) : [23, 59];
    return date.setHours(hours, minutes, time ? 0 : 59);
  };
  const keyA = key(a);
  const keyB = key(b);
  return keyA === keyB ? 0 : keyA < keyB ? -1 : 1;
}

// "2027-01-02" -> ['Faltan', '11 días']. Devuelve null si no hay fecha.
export function daysLabel(fecha, now = new Date()) {
  const date = parseMatchDate(fecha);
  if (!date) return null;
  const today = new Date(now.getFullYear(), now.getMonth(), now.getDate());
  const days = Math.round((date - today) / 86_400_000); // redondeado por los cambios de hora
  if (days === 0) return ['', 'Hoy'];
  if (days === 1) return ['', 'Mañana'];
  if (days === -1) return ['', 'Ayer'];
  return [days > 0 ? 'Faltan' : 'Hace', `${Math.abs(days)} días`];
}
