#!/usr/bin/env bash
# Lo usa la tarea diaria de GitHub. Si la actualización falla, abre una incidencia que menciona
# al dueño del repositorio (GitHub se la envía por correo). Cuando vuelve a funcionar, la cierra.
set -euo pipefail

titulo='La actualización de partidos ha fallado'
abierta=$(gh issue list --state open --limit 100 --json number,title,author \
  --jq "[.[] | select(.title == \"$titulo\" and .author.is_bot)][0].number // empty")

if [ "$RESULTADO" = success ]; then
  if [ -n "$abierta" ]; then
    gh issue close "$abierta" --comment "Ya vuelve a funcionar: $EJECUCION"
  fi
  exit 0
fi

# Cada error con su competición delante, hasta la primera línea en blanco
errores=$(awk '
  /^──── /  { nombre = $0 }
  /^✗/      { if (nombre) print nombre; nombre = ""; dentro = 1 }
  /^$/      { dentro = 0 }
  dentro
' salida.txt 2>/dev/null | head -40 || true)
texto="@$DUENO la actualización automática de los partidos ha fallado.

\`\`\`
${errores:-No ha llegado a empezar. El motivo está en el registro.}
\`\`\`

Los datos que ya estaban guardados no se han perdido, y mañana lo volverá a intentar.

Registro completo: $EJECUCION"

if [ -n "$abierta" ]; then
  gh issue comment "$abierta" --body "$texto"
else
  gh issue create --title "$titulo" --body "$texto"
fi
