-- Partidos. Los equipos y la fecha pueden no conocerse todavía.
create table public.matches (
  id bigint generated always as identity primary key,
  season_id bigint not null references public.seasons (id) on delete cascade,
  stage_id bigint not null,
  external_id text not null, -- identifica el partido dentro de su temporada al volver a importar
  matchday smallint check (matchday > 0),
  group_name text,

  home_team_id bigint references public.teams (id),
  away_team_id bigint references public.teams (id),
  home_label text, -- texto mientras no hay equipo: «Ganador semifinal 1»
  away_label text,

  -- Eliminatorias: cruce al que pertenece y cruce del que sale cada equipo
  tie_key text,
  leg smallint check (leg in (1, 2)),
  home_from text check (home_from ~ '^(winner|loser):.+$'),
  away_from text check (away_from ~ '^(winner|loser):.+$'),

  match_date date,         -- día en España; puede saberse antes que la hora
  kickoff_at timestamptz,  -- momento exacto del inicio

  status text not null default 'scheduled'
    check (status in ('scheduled', 'live', 'finished', 'postponed', 'suspended', 'cancelled')),
  home_score smallint check (home_score >= 0),
  away_score smallint check (away_score >= 0),
  home_penalties smallint check (home_penalties >= 0),
  away_penalties smallint check (away_penalties >= 0),

  venue text,
  city text,
  updated_at timestamptz not null default now(),

  foreign key (stage_id, season_id) references public.stages (id, season_id) on delete cascade,
  unique (season_id, external_id),
  constraint matches_equipos_distintos check (home_team_id <> away_team_id),
  constraint matches_terminado_con_resultado
    check (status <> 'finished' or (home_score is not null and away_score is not null)),
  constraint matches_penaltis_completos
    check ((home_penalties is null) = (away_penalties is null))
);

create index matches_season_idx on public.matches (season_id, matchday, kickoff_at);
create index matches_stage_idx on public.matches (stage_id);
create index matches_home_idx on public.matches (home_team_id, season_id);
create index matches_away_idx on public.matches (away_team_id, season_id);
create index matches_kickoff_idx on public.matches (kickoff_at);

-- Mantiene al día updated_at y el día del partido
create function public.matches_before_write()
returns trigger
language plpgsql
set search_path = ''
as $$
begin
  if new.kickoff_at is not null then
    new.match_date := (new.kickoff_at at time zone 'Europe/Madrid')::date;
  end if;
  new.updated_at := now();
  return new;
end;
$$;

create trigger matches_before_write
before insert or update on public.matches
for each row execute function public.matches_before_write();
