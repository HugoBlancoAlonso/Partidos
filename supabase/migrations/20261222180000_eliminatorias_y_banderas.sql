-- Eliminatorias que se rellenan solas y banderas de las selecciones.

-- Pone en cada partido al ganador o al perdedor del cruce del que sale.
-- Si el cruce no está decidido, el hueco queda vacío: así, corregir un resultado también corrige lo que venía detrás.
-- Devuelve cuántas veces ha cambiado un partido.
create function public.resolve_bracket(p_season bigint)
returns int
language plpgsql
set search_path = ''
as $$
declare
  n int;
  total int := 0;
begin
  -- Una vuelta por ronda: el ganador de cuartos puede decidir a su vez la semifinal
  for vuelta in 1..20 loop
    with equipos as (
      -- goles de cada equipo en todo el cruce, y su tanda de penaltis
      select t.tie_key, e.team_id, sum(e.goals) goals, max(e.penalties) penalties,
        bool_and(t.status = 'finished') and (max(t.leg) is null or count(*) = 2) complete
      from public.matches t, lateral (values
        (t.home_team_id, t.home_score, t.home_penalties),
        (t.away_team_id, t.away_score, t.away_penalties)
      ) e (team_id, goals, penalties)
      where t.season_id = p_season and t.tie_key is not null and e.team_id is not null
      group by t.tie_key, e.team_id
    ),
    cruces as (
      select tie_key, array_agg(team_id order by goals desc, penalties desc nulls last) orden
      from equipos
      group by tie_key
      having count(*) = 2 and bool_and(complete)
        and (max(goals) <> min(goals) or (count(penalties) = 2 and max(penalties) <> min(penalties)))
    ),
    salidas as (
      select 'winner:' || tie_key origen, orden[1] team_id from cruces
      union all
      select 'loser:' || tie_key, orden[2] from cruces
    ),
    colocados as (
      select t.id,
        case when t.home_from is null then t.home_team_id else h.team_id end home_team_id,
        case when t.away_from is null then t.away_team_id else a.team_id end away_team_id
      from public.matches t
      left join salidas h on h.origen = t.home_from
      left join salidas a on a.origen = t.away_from
      where t.season_id = p_season and (t.home_from is not null or t.away_from is not null)
    )
    update public.matches t
    set home_team_id = c.home_team_id, away_team_id = c.away_team_id
    from colocados c
    where t.id = c.id
      and (t.home_team_id, t.away_team_id) is distinct from (c.home_team_id, c.away_team_id);
    get diagnostics n = row_count;
    total := total + n;
    exit when n = 0;
  end loop;
  return total;
end;
$$;

-- Bandera de un país a partir de su código: ES, GB-ENG
create function public.flag_url(p_code text)
returns text
language sql
immutable
set search_path = ''
as $$
  select 'https://flagcdn.com/w80/' || lower(p_code) || '.png';
$$;

update public.teams set crest_url = public.flag_url(country_code)
where kind = 'national' and crest_url is null and country_code is not null;

-- Revisa el archivo y devuelve todos los errores que encuentra, en español.
create or replace function public.import_season_errors(p jsonb)
returns setof text
language plpgsql
stable
set search_path = ''
as $$
declare
  k text;
  mal boolean := false;
  inicio date;
  fin date;
begin
  -- 1. La forma general. Si falla, no se puede mirar el resto.
  foreach k in array array['competicion', 'temporada'] loop
    if jsonb_typeof(p -> k) is distinct from 'object' then
      return next format('Falta «%s» o no es un objeto { }', k);
      mal := true;
    end if;
  end loop;
  foreach k in array array['fases', 'equipos', 'partidos'] loop
    if jsonb_typeof(p -> k) is distinct from 'array' then
      return next format('Falta «%s» o no es una lista [ ]', k);
      mal := true;
    elsif p -> k = '[]' then
      return next format('La lista «%s» está vacía', k);
      mal := true;
    elsif exists (select 1 from jsonb_array_elements(p -> k) e where jsonb_typeof(e) <> 'object') then
      return next format('En «%s» todos los elementos tienen que ser objetos { }', k);
      mal := true;
    end if;
  end loop;
  if mal then
    return;
  end if;

  -- 2. Campos mal escritos, que si no pasarían sin avisar
  return query
  select format('%s: el campo «%s» no existe', o.lugar, c)
  from (
    select 'Archivo' lugar, p v, array['fuente', 'competicion', 'temporada', 'fases', 'equipos', 'partidos'] campos
    union all select 'Competición', p -> 'competicion', array['id', 'nombre', 'tipo', 'pais', 'escudo']
    union all select 'Temporada', p -> 'temporada', array['nombre', 'inicio', 'fin', 'codigo_fuente']
    union all select format('Fase %s', coalesce(e ->> 'id', 'nº ' || n)), e, array['id', 'nombre', 'tipo']
      from jsonb_array_elements(p -> 'fases') with ordinality f (e, n)
    union all select format('Equipo %s', coalesce(e ->> 'id', 'nº ' || n)), e,
        array['id', 'id_fuente', 'nombre', 'nombre_corto', 'pais', 'escudo']
      from jsonb_array_elements(p -> 'equipos') with ordinality f (e, n)
    union all select format('Partido %s', coalesce(e ->> 'id', 'nº ' || n)), e,
        array['id', 'fase', 'jornada', 'grupo', 'local', 'visitante', 'local_texto', 'visitante_texto',
          'local_de', 'visitante_de', 'cruce', 'ida_vuelta', 'fecha', 'hora', 'comienzo', 'estado',
          'resultado', 'penaltis', 'prorroga', 'estadio', 'ciudad']
      from jsonb_array_elements(p -> 'partidos') with ordinality f (e, n)
  ) o, jsonb_object_keys(o.v) c
  where c <> all (o.campos);

  -- 3. Competición, temporada, fases y equipos
  return query
  select e.texto from (values
    (coalesce(p ->> 'fuente', 'manual') not in ('manual', 'football-data'), '«fuente» tiene que ser manual o football-data'),
    (coalesce(p #>> '{competicion,id}', '') !~ '^[a-z0-9]+(-[a-z0-9]+)*$', 'Competición: el «id» va en minúsculas, sin tildes y con guiones'),
    (coalesce(p #>> '{competicion,nombre}', '') = '', 'Competición: falta el «nombre»'),
    (coalesce(p #>> '{competicion,tipo}', '') not in ('clubes', 'selecciones'), 'Competición: «tipo» tiene que ser clubes o selecciones'),
    (coalesce(p #>> '{temporada,nombre}', '') = '', 'Temporada: falta el «nombre»')
  ) e (falla, texto) where e.falla;

  foreach k in array array['inicio', 'fin'] loop
    if coalesce(p -> 'temporada' ->> k, '') !~ '^\d{4}-\d{2}-\d{2}$' or not pg_input_is_valid(p -> 'temporada' ->> k, 'date') then
      return next format('Temporada: «%s» tiene que ser una fecha como 2026-08-15', k);
    end if;
  end loop;
  if pg_input_is_valid(p #>> '{temporada,inicio}', 'date') and pg_input_is_valid(p #>> '{temporada,fin}', 'date') then
    inicio := p #>> '{temporada,inicio}';
    fin := p #>> '{temporada,fin}';
    if fin < inicio then
      return next 'Temporada: «fin» es anterior a «inicio»';
    end if;
  end if;

  return query
  select format('Fase %s: %s', coalesce(f ->> 'id', 'nº ' || n), e.texto)
  from jsonb_array_elements(p -> 'fases') with ordinality x (f, n), lateral (values
    (coalesce(f ->> 'id', '') = '', 'falta el «id»'),
    (coalesce(f ->> 'nombre', '') = '', 'falta el «nombre»'),
    (coalesce(f ->> 'tipo', '') not in ('liga', 'grupos', 'eliminatoria'), '«tipo» tiene que ser liga, grupos o eliminatoria')
  ) e (falla, texto) where e.falla;

  return query
  select format('Equipo %s: %s', coalesce(q ->> 'id', 'nº ' || n), e.texto)
  from jsonb_array_elements(p -> 'equipos') with ordinality x (q, n), lateral (values
    (coalesce(q ->> 'id', '') !~ '^[a-z0-9]+(-[a-z0-9]+)*$', 'el «id» va en minúsculas, sin tildes y con guiones'),
    (coalesce(q ->> 'nombre', '') = '', 'falta el «nombre»'),
    (coalesce(p ->> 'fuente', 'manual') <> 'manual' and coalesce(q ->> 'id_fuente', '') = '', 'falta «id_fuente»')
  ) e (falla, texto) where e.falla;

  return query
  select format('En «%s» hay más de uno con el id «%s»', l.lista, e ->> 'id')
  from (values ('fases'), ('equipos'), ('partidos')) l (lista), jsonb_array_elements(p -> l.lista) e
  where e ->> 'id' is not null
  group by l.lista, e ->> 'id' having count(*) > 1;

  -- 4. Partidos
  return query
  select format('Partido %s: %s', coalesce(m ->> 'id', 'nº ' || n), e.texto)
  from jsonb_array_elements(p -> 'partidos') with ordinality x (m, n),
  lateral (select
    coalesce(m ->> 'fecha' ~ '^\d{4}-\d{2}-\d{2}$' and pg_input_is_valid(m ->> 'fecha', 'date'), false) fecha_ok,
    coalesce(m ->> 'comienzo' ~ '^\d{4}-\d{2}-\d{2}T\d{2}:\d{2}(:\d{2})?(Z|[+-]\d{2}:\d{2})$'
      and pg_input_is_valid(m ->> 'comienzo', 'timestamptz'), false) comienzo_ok
  ) f,
  lateral (select case
    when f.comienzo_ok then ((m ->> 'comienzo')::timestamptz at time zone 'Europe/Madrid')::date
    when f.fecha_ok then (m ->> 'fecha')::date
  end dia) d,
  lateral (values
    (coalesce(m ->> 'id', '') = '', 'falta el «id»'),
    (m ->> 'fase' is null, 'falta la «fase»'),
    (m ->> 'fase' is not null and not exists (select 1 from jsonb_array_elements(p -> 'fases') z where z ->> 'id' = m ->> 'fase'),
      format('la fase «%s» no está en la lista de fases', m ->> 'fase')),
    (m ->> 'local' is not null and not exists (select 1 from jsonb_array_elements(p -> 'equipos') z where z ->> 'id' = m ->> 'local'),
      format('el equipo «%s» no está en la lista de equipos', m ->> 'local')),
    (m ->> 'visitante' is not null and not exists (select 1 from jsonb_array_elements(p -> 'equipos') z where z ->> 'id' = m ->> 'visitante'),
      format('el equipo «%s» no está en la lista de equipos', m ->> 'visitante')),
    (m ->> 'local' = m ->> 'visitante', 'el local y el visitante son el mismo equipo'),
    (m ->> 'local' is not null and m ->> 'local_de' is not null, 'usa «local» o «local_de», no los dos'),
    (m ->> 'visitante' is not null and m ->> 'visitante_de' is not null, 'usa «visitante» o «visitante_de», no los dos'),
    (m ->> 'local_de' = m ->> 'visitante_de', '«local_de» y «visitante_de» son el mismo'),
    (m ->> 'jornada' !~ '^[1-9]\d{0,2}$', '«jornada» tiene que ser un número'),
    (m ->> 'fecha' is not null and not f.fecha_ok, '«fecha» tiene que ser como 2026-08-15 (si no se sabe, quita el campo)'),
    (m ->> 'hora' !~ '^([01]\d|2[0-3]):[0-5]\d$', '«hora» tiene que ser como 21:00 (si no se sabe, quita el campo)'),
    (m ->> 'hora' is not null and m ->> 'fecha' is null, 'tiene «hora» pero no «fecha»'),
    (m ->> 'comienzo' is not null and not f.comienzo_ok, '«comienzo» tiene que ser como 2026-08-15T19:00:00Z'),
    (m ->> 'comienzo' is not null and (m ->> 'fecha' is not null or m ->> 'hora' is not null), 'usa «comienzo» o «fecha» y «hora», no los dos'),
    (d.dia not between inicio and fin, format('se juega el %s, fuera de la temporada (%s a %s)', d.dia, inicio, fin)),
    (m ->> 'estado' not in ('programado', 'en_juego', 'terminado', 'aplazado', 'suspendido', 'cancelado'),
      format('el estado «%s» no existe', m ->> 'estado')),
    (m ->> 'resultado' !~ '^\[\d{1,2}, \d{1,2}\]$', '«resultado» tiene que ser como [2, 1]'),
    (m ->> 'penaltis' !~ '^\[\d{1,2}, \d{1,2}\]$', '«penaltis» tiene que ser como [4, 3]'),
    (m ->> 'penaltis' is not null and m ->> 'resultado' is null, 'tiene «penaltis» pero no «resultado»'),
    (m ->> 'estado' = 'terminado' and m ->> 'resultado' is null, 'está terminado y no tiene «resultado»'),
    (m ->> 'prorroga' not in ('true', 'false'), '«prorroga» tiene que ser true o false'),
    (m ->> 'ida_vuelta' not in ('ida', 'vuelta'), '«ida_vuelta» tiene que ser ida o vuelta'),
    (m ->> 'ida_vuelta' is not null and m ->> 'cruce' is null, 'tiene «ida_vuelta» pero no «cruce»')
  ) e (falla, texto) where e.falla;

  -- 5. Eliminatorias
  return query
  select format('Partido %s: «%s» no sirve; tiene que ser ganador: o perdedor: y un cruce anterior', m ->> 'id', o.v)
  from jsonb_array_elements(p -> 'partidos') m, lateral (values (m ->> 'local_de'), (m ->> 'visitante_de')) o (v)
  where o.v is not null and (
    o.v !~ '^(ganador|perdedor):.+$'
    or split_part(o.v, ':', 2) = m ->> 'cruce'
    or not exists (select 1 from jsonb_array_elements(p -> 'partidos') z where z ->> 'cruce' = regexp_replace(o.v, '^[a-z]+:', ''))
  );

  return query
  select format('Cruce %s: tiene que ser un solo partido, o uno de ida y otro de vuelta', m ->> 'cruce')
  from jsonb_array_elements(p -> 'partidos') m
  where m ->> 'cruce' is not null
  group by m ->> 'cruce'
  having not (
    (count(*) = 1 and count(m ->> 'ida_vuelta') = 0)
    or (count(*) = 2 and count(distinct m ->> 'ida_vuelta') = 2)
  );

  return query
  select format('Cruce %s: en la vuelta tienen que jugar los mismos equipos, cambiados de campo', i ->> 'cruce')
  from jsonb_array_elements(p -> 'partidos') i
  join jsonb_array_elements(p -> 'partidos') v on v ->> 'cruce' = i ->> 'cruce' and v ->> 'ida_vuelta' = 'vuelta'
  where i ->> 'ida_vuelta' = 'ida' and (
    coalesce(i ->> 'local', i ->> 'local_de') is distinct from coalesce(v ->> 'visitante', v ->> 'visitante_de')
    or coalesce(i ->> 'visitante', i ->> 'visitante_de') is distinct from coalesce(v ->> 'local', v ->> 'local_de')
  );
end;
$$;

-- Guarda una temporada completa. O entra todo o no entra nada.
-- Con p_probar hace lo mismo y lo deshace: sirve para ver qué pasaría.
create or replace function public.import_season(p jsonb, p_probar boolean default false)
returns jsonb
language plpgsql
set search_path = ''
as $$
declare
  errores text[];
  v_source text := coalesce(p ->> 'fuente', 'manual');
  v_kind text := case p #>> '{competicion,tipo}' when 'selecciones' then 'national' else 'club' end;
  v_competition bigint;
  v_season bigint;
  v_season_source text;
  v_teams jsonb;      -- id del archivo -> id en la base
  v_new_teams jsonb;
  v_text text;
  v_new int;
  v_updated int;
  v_missing jsonb;
  v_replaced int;
  v_placed int;
  v_result jsonb;
begin
  select array_agg(e) into errores from public.import_season_errors(p) e;
  if errores is not null then
    raise exception using
      message = format('El archivo tiene %s. No se ha guardado nada.',
        case cardinality(errores) when 1 then '1 error' else cardinality(errores) || ' errores' end),
      detail = array_to_string(errores[1:30], E'\n');
  end if;

  -- Dos importaciones de la misma competición van una detrás de otra
  perform pg_advisory_xact_lock(hashtext('import:' || (p #>> '{competicion,id}')));

  begin
    insert into public.competitions as c (slug, name, country_code, team_kind, emblem_url)
    values (p #>> '{competicion,id}', p #>> '{competicion,nombre}', p #>> '{competicion,pais}', v_kind, p #>> '{competicion,escudo}')
    on conflict (slug) do update set
      name = excluded.name,
      team_kind = excluded.team_kind,
      country_code = coalesce(excluded.country_code, c.country_code),
      emblem_url = coalesce(excluded.emblem_url, c.emblem_url)
    returning id into v_competition;

    select source into v_season_source from public.seasons
    where competition_id = v_competition and label = p #>> '{temporada,nombre}';
    if v_season_source <> v_source then
      raise exception using
        message = format('Esta temporada ya se importó desde «%s» y el archivo viene de «%s». No se ha guardado nada.', v_season_source, v_source),
        detail = 'Mezclar las dos fuentes duplicaría los partidos.';
    end if;

    insert into public.seasons (competition_id, label, start_date, end_date, source, source_code, synced_at)
    values (v_competition, p #>> '{temporada,nombre}', (p #>> '{temporada,inicio}')::date, (p #>> '{temporada,fin}')::date,
      v_source, p #>> '{temporada,codigo_fuente}', now())
    on conflict (competition_id, label) do update set
      start_date = excluded.start_date, end_date = excluded.end_date,
      source_code = excluded.source_code, synced_at = excluded.synced_at
    returning id into v_season;

    -- Fases. Se apartan las posiciones antiguas para poder reordenarlas.
    update public.stages set position = -position where season_id = v_season;
    insert into public.stages (season_id, key, name, kind, position)
    select v_season, e ->> 'id', e ->> 'nombre',
      case e ->> 'tipo' when 'liga' then 'league' when 'grupos' then 'groups' else 'knockout' end, n
    from jsonb_array_elements(p -> 'fases') with ordinality f (e, n)
    on conflict (season_id, key) do update set
      name = excluded.name, kind = excluded.kind, position = excluded.position;

    -- Equipos. Se reconocen por el número de la fuente y, si no, por su id.
    select string_agg(format('%s (%s)', e ->> 'nombre', e ->> 'id'), ', ') into v_text
    from jsonb_array_elements(p -> 'equipos') e
    join public.teams t on t.slug = e ->> 'id'
    where e ->> 'id_fuente' is not null
      and exists (select 1 from public.team_aliases a where a.source = v_source and a.team_id = t.id and a.external_id <> e ->> 'id_fuente')
      and not exists (select 1 from public.team_aliases a where a.source = v_source and a.external_id = e ->> 'id_fuente');
    if v_text is not null then
      raise exception using
        message = 'Hay equipos distintos con el mismo id. No se ha guardado nada.', detail = v_text;
    end if;

    with nuevos as (
      insert into public.teams (slug, name, short_name, kind, country_code, crest_url)
      select e ->> 'id', e ->> 'nombre', coalesce(e ->> 'nombre_corto', e ->> 'nombre'), v_kind, e ->> 'pais',
        coalesce(e ->> 'escudo', case v_kind when 'national' then public.flag_url(e ->> 'pais') end)
      from jsonb_array_elements(p -> 'equipos') e
      where not exists (select 1 from public.team_aliases a where a.source = v_source and a.external_id = e ->> 'id_fuente')
      on conflict (slug) do nothing
      returning name
    )
    select coalesce(jsonb_agg(name order by name), '[]') into v_new_teams from nuevos;

    insert into public.team_aliases (source, external_id, team_id)
    select v_source, e ->> 'id_fuente', t.id
    from jsonb_array_elements(p -> 'equipos') e join public.teams t on t.slug = e ->> 'id'
    where e ->> 'id_fuente' is not null
    on conflict (source, external_id) do nothing;

    select jsonb_object_agg(e ->> 'id', coalesce(a.team_id, t.id)) into v_teams
    from jsonb_array_elements(p -> 'equipos') e
    left join public.team_aliases a on a.source = v_source and a.external_id = e ->> 'id_fuente'
    left join public.teams t on t.slug = e ->> 'id';

    -- De los equipos que ya estaban solo se rellena lo que falte. El escudo escrito a mano sí manda.
    update public.teams t set
      country_code = coalesce(t.country_code, e ->> 'pais'),
      crest_url = case when v_source = 'manual' then coalesce(e ->> 'escudo', t.crest_url, case v_kind when 'national' then public.flag_url(e ->> 'pais') end)
        else coalesce(t.crest_url, e ->> 'escudo') end
    from jsonb_array_elements(p -> 'equipos') e
    where t.id = (v_teams ->> (e ->> 'id'))::bigint
      and (t.country_code is null or t.crest_url is null or (v_source = 'manual' and e ->> 'escudo' <> t.crest_url));

    -- Huecos que ya no vienen: su sitio lo ocupa el partido real
    delete from public.watched_matches w using public.matches t
    where w.match_id = t.id and t.season_id = v_season and t.external_id like 'hueco-%'
      and not exists (select 1 from jsonb_array_elements(p -> 'partidos') m where m ->> 'id' = t.external_id);
    delete from public.matches t
    where t.season_id = v_season and t.external_id like 'hueco-%'
      and not exists (select 1 from jsonb_array_elements(p -> 'partidos') m where m ->> 'id' = t.external_id);
    get diagnostics v_replaced = row_count;

    -- Partidos. Se calcula cómo tiene que quedar cada uno y solo se escribe lo que cambia.
    with archivo as (
      select
        m ->> 'id' external_id, g.id stage_id, (m ->> 'jornada')::smallint matchday, m ->> 'grupo' group_name,
        (v_teams ->> (m ->> 'local'))::bigint home_team_id, (v_teams ->> (m ->> 'visitante'))::bigint away_team_id,
        m ->> 'local_texto' home_label, m ->> 'visitante_texto' away_label,
        m ->> 'cruce' tie_key, (case m ->> 'ida_vuelta' when 'ida' then 1 when 'vuelta' then 2 end)::smallint leg,
        regexp_replace(regexp_replace(m ->> 'local_de', '^ganador:', 'winner:'), '^perdedor:', 'loser:') home_from,
        regexp_replace(regexp_replace(m ->> 'visitante_de', '^ganador:', 'winner:'), '^perdedor:', 'loser:') away_from,
        (m ->> 'fecha')::date match_date,
        coalesce((m ->> 'comienzo')::timestamptz,
          ((m ->> 'fecha') || ' ' || (m ->> 'hora'))::timestamp at time zone 'Europe/Madrid') kickoff_at,
        case coalesce(m ->> 'estado', 'programado')
          when 'programado' then 'scheduled' when 'en_juego' then 'live' when 'terminado' then 'finished'
          when 'aplazado' then 'postponed' when 'suspendido' then 'suspended' when 'cancelado' then 'cancelled' end status,
        (m #>> '{resultado,0}')::smallint home_score, (m #>> '{resultado,1}')::smallint away_score,
        (m #>> '{penaltis,0}')::smallint home_penalties, (m #>> '{penaltis,1}')::smallint away_penalties,
        coalesce((m ->> 'prorroga')::boolean, false) extra_time,
        m ->> 'estadio' venue, m ->> 'ciudad' city
      from jsonb_array_elements(p -> 'partidos') m
      join public.stages g on g.season_id = v_season and g.key = m ->> 'fase'
    ),
    final as (
      select a.external_id, a.stage_id, a.matchday, a.group_name,
        -- los que salen de otro cruce los pone resolve_bracket, aquí se dejan como están
        case when a.home_from is not null then t.home_team_id else a.home_team_id end home_team_id,
        case when a.away_from is not null then t.away_team_id else a.away_team_id end away_team_id,
        a.home_label, a.away_label, a.tie_key, a.leg, a.home_from, a.away_from,
        coalesce((a.kickoff_at at time zone 'Europe/Madrid')::date, a.match_date) match_date, a.kickoff_at,
        a.status, a.home_score, a.away_score, a.home_penalties, a.away_penalties, a.extra_time,
        coalesce(a.venue, t.venue) venue, coalesce(a.city, t.city) city, t.id
      from archivo a left join public.matches t on t.season_id = v_season and t.external_id = a.external_id
    ),
    cambiados as (
      update public.matches t set (stage_id, matchday, group_name, home_team_id, away_team_id, home_label, away_label,
          tie_key, leg, home_from, away_from, match_date, kickoff_at, status, home_score, away_score,
          home_penalties, away_penalties, extra_time, venue, city)
        = (f.stage_id, f.matchday, f.group_name, f.home_team_id, f.away_team_id, f.home_label, f.away_label,
          f.tie_key, f.leg, f.home_from, f.away_from, f.match_date, f.kickoff_at, f.status, f.home_score, f.away_score,
          f.home_penalties, f.away_penalties, f.extra_time, f.venue, f.city)
      from final f
      where t.id = f.id and
        (t.stage_id, t.matchday, t.group_name, t.home_team_id, t.away_team_id, t.home_label, t.away_label,
          t.tie_key, t.leg, t.home_from, t.away_from, t.match_date, t.kickoff_at, t.status, t.home_score, t.away_score,
          t.home_penalties, t.away_penalties, t.extra_time, t.venue, t.city)
        is distinct from
        (f.stage_id, f.matchday, f.group_name, f.home_team_id, f.away_team_id, f.home_label, f.away_label,
          f.tie_key, f.leg, f.home_from, f.away_from, f.match_date, f.kickoff_at, f.status, f.home_score, f.away_score,
          f.home_penalties, f.away_penalties, f.extra_time, f.venue, f.city)
      returning 1
    ),
    nuevos as (
      insert into public.matches (season_id, external_id, stage_id, matchday, group_name, home_team_id, away_team_id,
        home_label, away_label, tie_key, leg, home_from, away_from, match_date, kickoff_at, status, home_score, away_score,
        home_penalties, away_penalties, extra_time, venue, city)
      select v_season, external_id, stage_id, matchday, group_name, home_team_id, away_team_id,
        home_label, away_label, tie_key, leg, home_from, away_from, match_date, kickoff_at, status, home_score, away_score,
        home_penalties, away_penalties, extra_time, venue, city
      from final where id is null
      returning 1
    )
    select (select count(*) from nuevos), (select count(*) from cambiados) into v_new, v_updated;

    v_placed := public.resolve_bracket(v_season);

    -- Los que ya no vienen en el archivo no se borran: se avisa
    select coalesce(jsonb_agg(t.external_id order by t.id), '[]') into v_missing
    from public.matches t
    where t.season_id = v_season
      and not exists (select 1 from jsonb_array_elements(p -> 'partidos') m where m ->> 'id' = t.external_id);

    -- Fases que ya no se usan: fuera si están vacías, y al final si aún tienen partidos
    delete from public.stages g where g.season_id = v_season and g.position < 0
      and not exists (select 1 from public.matches t where t.stage_id = g.id);
    update public.stages g set position = jsonb_array_length(p -> 'fases') + r.n
    from (select id, row_number() over (order by position desc) n from public.stages where season_id = v_season and position < 0) r
    where g.id = r.id;

    v_result := jsonb_build_object(
      'competicion', p #>> '{competicion,nombre}',
      'temporada', p #>> '{temporada,nombre}',
      'nuevos', v_new,
      'actualizados', v_updated,
      'sin_cambios', jsonb_array_length(p -> 'partidos') - v_new - v_updated,
      'huecos_quitados', v_replaced,
      'cruces_rellenados', v_placed,
      'equipos_nuevos', v_new_teams,
      'no_estan_en_el_archivo', v_missing
    );

    if p_probar then
      raise exception using errcode = 'PRUEB', message = 'prueba'; -- deshace todo lo del bloque
    end if;
  exception when sqlstate 'PRUEB' then
    null;
  end;

  return v_result;
end;
$$;

revoke all on function public.resolve_bracket(bigint), public.flag_url(text) from public, anon, authenticated;
grant execute on function public.resolve_bracket(bigint), public.flag_url(text) to service_role;
