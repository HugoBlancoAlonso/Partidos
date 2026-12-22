import { useState } from 'react';
import { teamColor, teamInitials } from '../utils/teamInitials';
import './TeamBadge.css';

// Escudo o bandera de un equipo. Sin imagen, o si no carga, dibuja uno con sus iniciales.
// Es decorativo: el nombre del equipo siempre va escrito al lado.
export default function TeamBadge({ name, image, isFlag = false }) {
  const [failedImage, setFailedImage] = useState(null);

  if (!name) {
    return <span className="team-badge team-badge--unknown" aria-hidden="true">?</span>;
  }

  if (image && image !== failedImage) {
    return (
      <img
        className={`team-badge ${isFlag ? 'team-badge--flag' : ''}`}
        src={image}
        alt=""
        loading="lazy"
        onError={() => setFailedImage(image)}
      />
    );
  }

  const initials = teamInitials(name);
  return (
    <svg className="team-badge" viewBox="0 0 32 32" aria-hidden="true">
      <path d="M16 1 29 5v11c0 7.5-5.4 12.6-13 15C8.4 28.6 3 23.5 3 16V5z" fill={teamColor(name)} />
      <text x="16" y={initials.length > 2 ? 19 : 20} textAnchor="middle" fontSize={initials.length > 2 ? 10 : 13}>
        {initials}
      </text>
    </svg>
  );
}
