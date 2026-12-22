import { useState } from 'react';
import { getMatchResult } from '../data/fileMatches';
import { daysLabel } from '../utils/matchDate';

// Lado derecho del desplegable: el resultado o cuánto falta.
export default function MatchSummary({ match, isWatched }) {
  const [revealed, setRevealed] = useState(false);
  const result = getMatchResult(match);

  if (result && !isWatched && !revealed) {
    // Sin marcar como visto, no se desvela el resultado sin pedirlo
    return (
      <div className="match-card__summary">
        <button
          type="button"
          className="match-card__reveal"
          onClick={(e) => {
            e.stopPropagation();
            setRevealed(true);
          }}
        >
          Ver resultado
        </button>
      </div>
    );
  }

  if (result) {
    return (
      <div className="match-card__summary">
        <span className="match-card__summary-label">Resultado</span>
        <span className="match-card__summary-value">{result.goals.join(' - ')}</span>
        {result.penalties && (
          <span className="match-card__summary-label">Penaltis {result.penalties.join(' - ')}</span>
        )}
      </div>
    );
  }

  const days = daysLabel(match.fecha);
  if (!days) return null;
  const [label, value] = days;
  return (
    <div className="match-card__summary">
      {label && <span className="match-card__summary-label">{label}</span>}
      <span className="match-card__summary-value">{value}</span>
    </div>
  );
}
