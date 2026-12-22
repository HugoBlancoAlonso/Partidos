-- Usuarios, qué siguen y qué partidos han visto.

create table public.profiles (
  id uuid primary key references auth.users (id) on delete cascade,
  username text not null check (username ~ '^[a-z0-9_]{3,20}$'),
  role smallint not null default 2 check (role in (1, 2)), -- 1 admin, 2 usuario
  created_at timestamptz not null default now()
);

create unique index profiles_username_unico on public.profiles (lower(username));

create function public.is_admin()
returns boolean
language sql
stable
security definer
set search_path = ''
as $$
  select exists (
    select 1 from public.profiles where id = (select auth.uid()) and role = 1
  );
$$;

-- Crea el perfil al registrarse. Si el nombre está cogido, añade un número.
create function public.handle_new_user()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
declare
  base text := left(regexp_replace(
    lower(coalesce(new.raw_user_meta_data ->> 'username', split_part(new.email, '@', 1), '')),
    '[^a-z0-9_]', '', 'g'), 20);
  candidate text;
  n int := 0;
begin
  if length(base) < 3 then
    base := 'usuario';
  end if;
  candidate := base;
  loop
    begin
      insert into public.profiles (id, username) values (new.id, candidate);
      return new;
    exception when unique_violation then
      n := n + 1;
      candidate := left(base, 20 - length(n::text)) || n::text;
    end;
  end loop;
end;
$$;

create trigger on_auth_user_created
after insert on auth.users
for each row execute function public.handle_new_user();

-- Seguir una competición, un equipo, o un equipo dentro de una competición.
create table public.follows (
  id bigint generated always as identity primary key,
  user_id uuid not null default auth.uid() references auth.users (id) on delete cascade,
  competition_id bigint references public.competitions (id) on delete cascade,
  team_id bigint references public.teams (id) on delete cascade,
  created_at timestamptz not null default now(),
  constraint follows_algo check (competition_id is not null or team_id is not null),
  constraint follows_sin_repetir unique nulls not distinct (user_id, competition_id, team_id)
);

create index follows_competition_idx on public.follows (competition_id);
create index follows_team_idx on public.follows (team_id);

-- restrict: no se puede borrar un partido que alguien ha visto.
create table public.watched_matches (
  user_id uuid not null default auth.uid() references auth.users (id) on delete cascade,
  match_id bigint not null references public.matches (id) on delete restrict,
  watched_at timestamptz not null default now(),
  mode text check (mode in ('stadium', 'tv', 'highlights')),
  primary key (user_id, match_id)
);

create index watched_matches_match_idx on public.watched_matches (match_id);
