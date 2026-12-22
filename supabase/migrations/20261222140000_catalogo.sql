-- Catálogo: competiciones, temporadas, fases y equipos.

-- Una fila por competición, para siempre. Las ediciones van en seasons.
create table public.competitions (
  id bigint generated always as identity primary key,
  slug text not null unique check (slug ~ '^[a-z0-9]+(-[a-z0-9]+)*$'),
  name text not null,
  country_code text,
  team_kind text not null default 'club' check (team_kind in ('club', 'national')),
  emblem_url text,
  created_at timestamptz not null default now()
);

-- Una edición: 2026/27. Termina en end_date, aunque falten partidos por cargar.
create table public.seasons (
  id bigint generated always as identity primary key,
  competition_id bigint not null references public.competitions (id) on delete cascade,
  label text not null,
  start_date date not null,
  end_date date not null,
  source text not null default 'manual' check (source in ('manual', 'football-data')),
  source_code text,
  synced_at timestamptz,
  unique (competition_id, label),
  check (end_date >= start_date)
);

-- Fases de una temporada, con el orden en que se muestran.
create table public.stages (
  id bigint generated always as identity primary key,
  season_id bigint not null references public.seasons (id) on delete cascade,
  key text not null,
  name text not null,
  kind text not null check (kind in ('league', 'groups', 'knockout')),
  position smallint not null,
  unique (season_id, key),
  unique (season_id, position),
  unique (id, season_id) -- la usa matches para que fase y temporada cuadren
);

create table public.teams (
  id bigint generated always as identity primary key,
  slug text not null unique check (slug ~ '^[a-z0-9]+(-[a-z0-9]+)*$'),
  name text not null,
  short_name text not null,
  kind text not null default 'club' check (kind in ('club', 'national')),
  country_code text,
  crest_url text,
  created_at timestamptz not null default now()
);

-- Cómo llama cada fuente a un equipo, para reconocerlo siempre.
create table public.team_aliases (
  source text not null check (source in ('manual', 'football-data')),
  external_id text not null,
  team_id bigint not null references public.teams (id) on delete cascade,
  primary key (source, external_id)
);

create index team_aliases_team_idx on public.team_aliases (team_id);
