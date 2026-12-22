-- Protecciones para el cambio de temporada.
-- Es la misma función import_season, con dos comprobaciones añadidas.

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

    -- Un archivo copiado del año anterior sin cambiar el nombre machacaría los partidos ya vistos
    select format('La temporada «%s» ya existe y empieza el %s, pero el archivo dice el %s. No se ha guardado nada.',
      label, start_date, p #>> '{temporada,inicio}') into v_text
    from public.seasons
    where competition_id = v_competition and label = p #>> '{temporada,nombre}'
      and abs(start_date - (p #>> '{temporada,inicio}')::date) > 90;
    if v_text is not null then
      raise exception using message = v_text, detail = 'Si es una temporada nueva, cambia «temporada.nombre».';
    end if;

    -- Y con el nombre escrito de otra forma, se duplicaría entera
    select format('Las fechas de «%s» se pisan con las de «%s» (%s a %s). No se ha guardado nada.',
      p #>> '{temporada,nombre}', label, start_date, end_date) into v_text
    from public.seasons
    where competition_id = v_competition and label <> p #>> '{temporada,nombre}'
      and start_date <= (p #>> '{temporada,fin}')::date and end_date >= (p #>> '{temporada,inicio}')::date
    limit 1;
    if v_text is not null then
      raise exception using message = v_text, detail = 'Si es la misma temporada, usa el mismo nombre. Si no, revisa «inicio» y «fin».';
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
      insert into public.teams (slug, name, short_name, kind, country_code, crest_url, colors)
      select e ->> 'id', e ->> 'nombre', coalesce(e ->> 'nombre_corto', e ->> 'nombre'), v_kind, e ->> 'pais',
        coalesce(e ->> 'escudo', case v_kind when 'national' then public.flag_url(e ->> 'pais') end),
        (select nullif(array_agg(lower(x)), '{}') from jsonb_array_elements_text(case jsonb_typeof(e -> 'colores') when 'array' then e -> 'colores' end) x)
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

    -- De los equipos que ya estaban solo se rellena lo que falte. El escudo y los colores escritos a mano sí mandan.
    update public.teams t set
      country_code = coalesce(t.country_code, e ->> 'pais'),
      crest_url = case when v_source = 'manual' then coalesce(e ->> 'escudo', t.crest_url, case v_kind when 'national' then public.flag_url(e ->> 'pais') end)
        else coalesce(t.crest_url, e ->> 'escudo') end,
      colors = case when v_source = 'manual' then coalesce(c.colors, t.colors) else coalesce(t.colors, c.colors) end
    from jsonb_array_elements(p -> 'equipos') e, lateral (select nullif(array_agg(lower(x)), '{}') colors from jsonb_array_elements_text(case jsonb_typeof(e -> 'colores') when 'array' then e -> 'colores' end) x) c
    where t.id = (v_teams ->> (e ->> 'id'))::bigint
      and (t.country_code is null or t.crest_url is null or t.colors is null
        or (v_source = 'manual' and c.colors <> t.colors) or (v_source = 'manual' and e ->> 'escudo' <> t.crest_url));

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
