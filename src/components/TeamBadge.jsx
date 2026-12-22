import { useState } from 'react';
import { teamColor, teamInitials, textColor } from '../utils/teamInitials';
import './TeamBadge.css';

// Escudo o bandera de un equipo. Sin imagen, o si no carga, dibuja uno con sus iniciales
// sobre el color principal del club y con el borde del segundo.
// Es decorativo: el nombre del equipo siempre va escrito al lado.
export default function TeamBadge({ name, image, colors, isFlag = false }) {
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
  const [background, border = background] = colors ?? [teamColor(name)];
  return (
    <svg className="team-badge" viewBox="0 0 32 32" aria-hidden="true">
      <path d="M16 2 28 5.7V16c0 6.9-5 11.6-12 13.9C9 27.6 4 22.9 4 16V5.7z" fill={background} stroke={border} strokeWidth="2" />
      <text x="16" y={initials.length > 2 ? 19 : 20} fill={textColor(background)} textAnchor="middle" fontSize={initials.length > 2 ? 9 : 12.5}>
        {initials}
      </text>
    </svg>
  );
}
