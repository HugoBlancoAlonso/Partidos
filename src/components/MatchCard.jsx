import { useState } from 'react';
import MatchSummary from './MatchSummary';
import TeamBadge from './TeamBadge';
import { getFlagUrl } from '../data/countryFlags';
import { getTeamColors } from '../data/fileMatches';
import { matchColors } from '../utils/matchColors';
import { parseMatchDate, parseMatchTime, UNDEFINED_DATE_LABEL } from '../utils/matchDate';
import './MatchCard.css';

const UNDEFINED_TEAM = 'Por definir';

export default function MatchCard({ match, isWatched, onToggleWatched }) {
  const [expanded, setExpanded] = useState(false);
  const [opened, setOpened] = useState(false); // el contenido se crea la primera vez que se abre

  // En eliminatorias, el equipo puede no conocerse todavía
  const teamName = (name) => (name === UNDEFINED_TEAM ? null : name);
  const localTeam = teamName(match.equipo_local);
  const visitTeam = teamName(match.equipo_visitante);
  const localColors = getTeamColors(localTeam);
  const visitColors = getTeamColors(visitTeam);

  // Algunos partidos antiguos traen aquí el estado de la API («FINISHED»), que no es una fase
  const isRawStatus = /^[A-Z_]+$/.test(match.detalle_fase || '');
  const stage = (isRawStatus ? null : match.detalle_fase) || (match.jornada ? `Jornada ${match.jornada}` : null);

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

  const tints = opened ? matchColors(localColors, visitColors) : {};
  const tintStyle = {
    '--home-color': tints.home?.color,
    '--home-strength': tints.home?.strength,
    '--away-color': tints.away?.color,
    '--away-strength': tints.away?.strength,
  };

  return (
    <div
      className={`match-card ${isWatched ? 'match-card--watched' : ''} ${expanded ? 'match-card--expanded' : ''}`}
      onClick={() => {
        setOpened(true);
        setExpanded(!expanded);
      }}
    >
      {/* Vista principal - una línea */}
      <div className="match-card__main">
        <div className="match-card__teams">
          {/* Equipo local */}
          <div className="match-card__team">
            <TeamBadge name={localTeam} image={getFlagUrl(localTeam)} colors={localColors} isFlag />
            <span className="match-card__team-name">{localTeam ?? UNDEFINED_TEAM}</span>
          </div>

          <span className="match-card__vs">vs</span>

          {/* Equipo visitante */}
          <div className="match-card__team match-card__team--away">
            <span className="match-card__team-name">{visitTeam ?? UNDEFINED_TEAM}</span>
            <TeamBadge name={visitTeam} image={getFlagUrl(visitTeam)} colors={visitColors} isFlag />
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
      <div className="match-card__details" style={tintStyle} inert={!expanded}>
        {opened && (
          <div className="match-card__details-content">
            <div>
              {stage && (
                <div className="match-card__detail-row">
                  <span className="match-card__detail-icon">🏆</span>
                  <span className="match-card__detail-text">{stage}</span>
                </div>
              )}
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
            <MatchSummary match={match} isWatched={isWatched} />
          </div>
        )}
      </div>
    </div>
  );
}
