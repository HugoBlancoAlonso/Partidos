-- Lo que necesita la pantalla de inicio, ya contado.

-- La temporada que toca ver: la última que ha empezado o, si no hay, la más próxima.
create view public.current_seasons
with (security_invoker = true)
as
select distinct on (competition_id)
  id, competition_id, label, start_date, end_date,
  end_date < (now() at time zone 'Europe/Madrid')::date as finished
from public.seasons
order by
  competition_id,
  (start_date <= (now() at time zone 'Europe/Madrid')::date) desc,
  abs(start_date - (now() at time zone 'Europe/Madrid')::date);

grant select on public.current_seasons to anon, authenticated, service_role;

-- Una fila por cada cosa que sigue el usuario y temporada actual.
-- Los partidos cancelados no cuentan.
create function public.my_progress()
returns table (
  follow_id bigint,
  competition_id bigint,
  competition_name text,
  emblem_url text,
  team_id bigint,
  team_name text,
  crest_url text,
  season_id bigint,
  season_label text,
  finished boolean,
  total bigint,
  watched bigint,
  next_kickoff_at timestamptz
)
language sql
stable
set search_path = ''
as $$
  select
    f.id, c.id, c.name, c.emblem_url, t.id, t.name, t.crest_url,
    s.id, s.label, s.finished,
    count(m.id), count(w.match_id),
    min(m.kickoff_at) filter (where m.kickoff_at > now() and m.status = 'scheduled')
  from public.follows f
  left join public.teams t on t.id = f.team_id
  join public.current_seasons s on f.competition_id is null or s.competition_id = f.competition_id
  join public.competitions c on c.id = s.competition_id
  left join public.matches m
    on m.season_id = s.id
    and m.status <> 'cancelled'
    and (f.team_id is null or f.team_id in (m.home_team_id, m.away_team_id))
  left join public.watched_matches w
    on w.match_id = m.id and w.user_id = (select auth.uid())
  where f.user_id = (select auth.uid())
  group by f.id, f.competition_id, c.id, t.id, s.id, s.label, s.finished
  -- quien sigue a un equipo en todo solo ve las competiciones que juega
  having f.competition_id is not null or count(m.id) > 0;
$$;

revoke all on function public.my_progress() from public, anon;
grant execute on function public.my_progress() to authenticated;
