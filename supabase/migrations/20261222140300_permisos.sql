-- Permisos. RLS activo en todo; lo que no se permite aquí está prohibido.

alter table public.competitions enable row level security;
alter table public.seasons enable row level security;
alter table public.stages enable row level security;
alter table public.teams enable row level security;
alter table public.team_aliases enable row level security;
alter table public.matches enable row level security;
alter table public.profiles enable row level security;
alter table public.follows enable row level security;
alter table public.watched_matches enable row level security;

-- Se parte de cero, sin depender de los permisos automáticos del proyecto
revoke all on all tables in schema public from anon, authenticated;
revoke all on all functions in schema public from public, anon, authenticated;

-- Catálogo y partidos: los lee cualquiera, los cambia el admin
do $$
declare
  t text;
begin
  foreach t in array array['competitions', 'seasons', 'stages', 'teams', 'matches'] loop
    execute format('grant select on public.%I to anon, authenticated', t);
    execute format('grant insert, update, delete on public.%I to authenticated', t);
    execute format('create policy lectura on public.%I for select to anon, authenticated using (true)', t);
    execute format('create policy admin_crea on public.%I for insert to authenticated with check ((select public.is_admin()))', t);
    execute format('create policy admin_edita on public.%I for update to authenticated using ((select public.is_admin())) with check ((select public.is_admin()))', t);
    execute format('create policy admin_borra on public.%I for delete to authenticated using ((select public.is_admin()))', t);
  end loop;
end;
$$;

-- team_aliases es interna: solo la usa el importador (service_role)

-- Perfiles: se ven id y nombre, y cada uno cambia solo su nombre. El rol no se lee ni se edita.
grant select (id, username) on public.profiles to anon, authenticated;
grant update (username) on public.profiles to authenticated;
create policy lectura on public.profiles for select to anon, authenticated using (true);
create policy edita_el_suyo on public.profiles for update to authenticated
  using (id = (select auth.uid())) with check (id = (select auth.uid()));

-- Seguimientos y partidos vistos: cada uno, solo los suyos
grant select, insert, delete on public.follows to authenticated;
create policy lee_los_suyos on public.follows for select to authenticated using (user_id = (select auth.uid()));
create policy crea_los_suyos on public.follows for insert to authenticated with check (user_id = (select auth.uid()));
create policy borra_los_suyos on public.follows for delete to authenticated using (user_id = (select auth.uid()));

grant select, insert, delete on public.watched_matches to authenticated;
grant update (watched_at, mode) on public.watched_matches to authenticated;
create policy lee_los_suyos on public.watched_matches for select to authenticated using (user_id = (select auth.uid()));
create policy crea_los_suyos on public.watched_matches for insert to authenticated with check (user_id = (select auth.uid()));
create policy edita_los_suyos on public.watched_matches for update to authenticated
  using (user_id = (select auth.uid())) with check (user_id = (select auth.uid()));
create policy borra_los_suyos on public.watched_matches for delete to authenticated using (user_id = (select auth.uid()));

grant execute on function public.is_admin() to anon, authenticated;

-- El importador trabaja con service_role
grant usage on schema public to anon, authenticated, service_role;
grant select, insert, update, delete on all tables in schema public to service_role;
grant execute on function public.is_admin() to service_role;
