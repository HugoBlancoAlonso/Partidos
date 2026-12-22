import { useState } from 'react';
import { getFlagUrl, isRealTeam as isRealCountry } from '../data/countryFlags';
import { getBadgeUrl, isRealTeam as isRealClub } from '../data/teamBadges';
import { parseMatchDate, parseMatchTime, UNDEFINED_DATE_LABEL } from '../utils/matchDate';
import './MatchCard.css';

export default function MatchCard({ match, isWatched, onToggleWatched }) {
  const [expanded, setExpanded] = useState(false);

  // En eliminatorias, el equipo puede no conocerse todavía
  const localName = match.equipo_local || 'Por definir';
  const visitName = match.equipo_visitante || 'Por definir';

  const localFlag = getFlagUrl(localName) || getBadgeUrl(localName);
  const visitFlag = getFlagUrl(visitName) || getBadgeUrl(visitName);
  const localIsReal = isRealCountry(localName) || isRealClub(localName);
  const visitIsReal = isRealCountry(visitName) || isRealClub(visitName);

  // Formatear fecha y hora
  const formatDateTime = () => {
    const date = parseMatchDate(match.fecha);
    if (!date) return UNDEFINED_DATE_LABEL;
    const day = date.toLocaleDateString('es-ES', {
      weekday: 'short',
      day: 'numeric',
      month: 'short',
    });
    const time = parseMatchTime(match.hora_espana);
    return `${day} · ${time ? `${time}h` : 'hora por definir'}`;
  };

  let hasPassed = false;
  if (match.fecha && match.hora_espana && match.fecha !== 'Por definir' && match.hora_espana !== 'Por definir') {
    const matchDateStr = `${match.fecha}T${match.hora_espana.padStart(5, '0')}:00+02:00`;
    const matchDate = new Date(matchDateStr);
    if (!isNaN(matchDate.getTime())) {
      hasPassed = new Date() >= matchDate;
    }
  }

  const handleToggle = (e) => {
    e.stopPropagation();
    onToggleWatched(match.id);
  };

  return (
    <div
      className={`match-card ${isWatched ? 'match-card--watched' : ''} ${expanded ? 'match-card--expanded' : ''}`}
      onClick={() => setExpanded(!expanded)}
    >
      {/* Vista principal - una línea */}
      <div className="match-card__main">
        <div className="match-card__teams">
          {/* Equipo local */}
          <div className="match-card__team">
            {localIsReal && localFlag ? (
              <img
                className="match-card__flag"
                src={localFlag}
                alt={localName}
                loading="lazy"
                onError={(e) => {
                  e.target.onerror = null;
                  e.target.src = `https://ui-avatars.com/api/?name=${encodeURIComponent(localName)}&background=333&color=fff&rounded=true&bold=true`;
                }}
              />
            ) : (
              <div className="match-card__flag-placeholder">⚽</div>
            )}
            <span className="match-card__team-name">{localName}</span>
          </div>

          <span className="match-card__vs">vs</span>

          {/* Equipo visitante */}
          <div className="match-card__team match-card__team--away">
            <span className="match-card__team-name">{visitName}</span>
            {visitIsReal && visitFlag ? (
              <img
                className="match-card__flag"
                src={visitFlag}
                alt={visitName}
                loading="lazy"
                onError={(e) => {
                  e.target.onerror = null;
                  e.target.src = `https://ui-avatars.com/api/?name=${encodeURIComponent(visitName)}&background=333&color=fff&rounded=true&bold=true`;
                }}
              />
            ) : (
              <div className="match-card__flag-placeholder">⚽</div>
            )}
          </div>
        </div>

        {/* Toggle iOS style */}
        <button
          className={`match-card__switch ${isWatched ? 'match-card__switch--on' : ''}`}
          onClick={handleToggle}
          title={isWatched ? 'Marcar como no visto' : 'Marcar como visto'}
          role="switch"
          aria-checked={isWatched}
        >
          <span className="match-card__switch-knob" />
        </button>
      </div>

      {/* Desplegable con info expandida */}
      <div className="match-card__details">
        <div className="match-card__detail-row">
          <span className="match-card__detail-icon">🏆</span>
          <span className="match-card__detail-text">{match.detalle_fase}</span>
        </div>
        <div className="match-card__detail-row">
          <span className="match-card__detail-icon">📅</span>
          <span className="match-card__detail-text">
            {formatDateTime()}
          </span>
        </div>
        <div className="match-card__detail-row">
          <span className="match-card__detail-icon">🏟️</span>
          <span className="match-card__detail-text">{match.estadio}</span>
        </div>
        <div className="match-card__detail-row">
          <span className="match-card__detail-icon">📍</span>
          <span className="match-card__detail-text">{match.ciudad}</span>
        </div>
      </div>
    </div>
  );
}
