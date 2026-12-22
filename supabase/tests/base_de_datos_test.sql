-- Pruebas de la base de datos. Todo se deshace al terminar.
begin;
create extension if not exists pgtap with schema extensions;
select plan(45);

insert into public.import_log (competition, ok, error) values ('t-liga', false, 'prueba');

-- Datos de prueba ------------------------------------------------------------
insert into auth.users (id, email) values
  ('00000000-0000-0000-0000-0000000000a1', 'ana@prueba.test'),
  ('00000000-0000-0000-0000-0000000000b1', 'beto@prueba.test'),
  ('00000000-0000-0000-0000-0000000000c1', 'jefa@prueba.test'),
  ('00000000-0000-0000-0000-0000000000d1', 'ana@otra.test'),
  ('00000000-0000-0000-0000-0000000000e1', 'ñ@prueba.test');
update public.profiles set role = 1 where username = 'jefa';

insert into public.competitions (slug, name) values ('t-liga', 'Liga'), ('t-copa', 'Copa'), ('t-otra', 'Otra');
insert into public.seasons (competition_id, label, start_date, end_date)
select c.id, v.label, current_date + v.ini, current_date + v.fin
from (values
  ('t-liga', 'pasada', -500, -200), ('t-liga', 'actual', -100, 150), ('t-liga', 'proxima', 200, 500),
  ('t-copa', 'actual', -60, 60), ('t-otra', 'vieja', -400, -30)
) v (slug, label, ini, fin) join public.competitions c using (slug);
insert into public.stages (season_id, key, name, kind, position)
select s.id, 'liga', 'Liga', 'league', 1 from public.seasons s join public.competitions c on c.id = s.competition_id where c.slug like 't-%';
insert into public.teams (slug, name, short_name) values ('t-uno', 'Uno', 'Uno'), ('t-dos', 'Dos', 'Dos'), ('t-tres', 'Tres', 'Tres');

create function pg_temp.temporada(p_slug text, p_label text) returns bigint language sql as
$$ select s.id from public.seasons s join public.competitions c on c.id = s.competition_id where c.slug = p_slug and s.label = p_label $$;
create function pg_temp.fase(p_season bigint) returns bigint language sql as $$ select id from public.stages where season_id = p_season $$;
create function pg_temp.equipo(p_slug text) returns bigint language sql as $$ select id from public.teams where slug = p_slug $$;

insert into public.matches (season_id, stage_id, external_id, home_team_id, away_team_id, kickoff_at, status)
select t.s, pg_temp.fase(t.s), v.ext, pg_temp.equipo(v.h), pg_temp.equipo(v.a), v.k, v.st
from (values
  ('t-liga', 'actual', '1', 't-uno', 't-dos', now() - interval '2 days', 'scheduled'),
  ('t-liga', 'actual', '2', 't-dos', 't-tres', now() + interval '3 days', 'scheduled'),
  ('t-liga', 'actual', '3', 't-tres', 't-uno', now() + interval '5 days', 'scheduled'),
  ('t-liga', 'actual', '4', 't-uno', 't-tres', now() + interval '1 day', 'cancelled'),
  ('t-liga', 'pasada', '1', 't-uno', 't-dos', now() - interval '300 days', 'scheduled'),
  ('t-copa', 'actual', '1', 't-uno', 't-dos', now() + interval '9 days', 'scheduled')
) v (slug, label, ext, h, a, k, st), lateral (select pg_temp.temporada(v.slug, v.label) s) t;
create function pg_temp.partido(p_slug text, p_label text, p_ext text) returns bigint language sql as
$$ select id from public.matches where season_id = pg_temp.temporada(p_slug, p_label) and external_id = p_ext $$;

-- Cambia de usuario (null = sin sesión)
create function pg_temp.entrar(p_user text) returns void language plpgsql as $$
begin
  perform set_config('role', 'postgres', true);
  perform set_config('request.jwt.claims', case when p_user is null then '{"role":"anon"}'
    else json_build_object('role', 'authenticated', 'sub', '00000000-0000-0000-0000-0000000000' || p_user)::text end, true);
  perform set_config('role', case when p_user is null then 'anon' else 'authenticated' end, true);
end $$;
grant execute on all functions in schema pg_temp to anon, authenticated;

-- Estructura -----------------------------------------------------------------
select is((select count(*)::int from pg_class c where c.relnamespace = 'public'::regnamespace and c.relkind = 'r' and not c.relrowsecurity), 0,
  'todas las tablas tienen RLS activo');
select results_eq($$ select username from public.profiles where id::text like '%a1' or id::text like '%d1' or id::text like '%e1' order by id $$,
  $$ values ('ana'), ('ana1'), ('usuario') $$, 'el perfil se crea solo, con nombre valido y sin repetir');

-- Partidos --------------------------------------------------------------------
select lives_ok($$ insert into public.matches (season_id, stage_id, external_id) values (pg_temp.temporada('t-copa','actual'), pg_temp.fase(pg_temp.temporada('t-copa','actual')), 'final') $$,
  'se admite un partido sin equipos ni fecha');
select throws_ok($$ insert into public.matches (season_id, stage_id, external_id) values (pg_temp.temporada('t-copa','actual'), pg_temp.fase(pg_temp.temporada('t-copa','actual')), 'final') $$,
  '23505', null, 'no se puede repetir un partido en su temporada');
select throws_ok($$ insert into public.matches (season_id, stage_id, external_id) values (pg_temp.temporada('t-copa','actual'), pg_temp.fase(pg_temp.temporada('t-liga','actual')), 'x') $$,
  '23503', null, 'la fase tiene que ser de la misma temporada');
select throws_ok($$ insert into public.matches (season_id, stage_id, external_id, home_team_id, away_team_id) values (pg_temp.temporada('t-copa','actual'), pg_temp.fase(pg_temp.temporada('t-copa','actual')), 'x', pg_temp.equipo('t-uno'), pg_temp.equipo('t-uno')) $$,
  '23514', null, 'un equipo no juega contra si mismo');
select throws_ok($$ update public.matches set status = 'finished' where external_id = 'final' $$, '23514', null, 'un partido terminado necesita resultado');
update public.matches set kickoff_at = '2026-12-31 23:30:00+00' where external_id = 'final';
select is((select match_date from public.matches where external_id = 'final'), date '2027-01-01', 'el dia del partido es el de España');
select is((select to_char(kickoff_at at time zone 'Europe/Madrid', 'HH24:MI') from public.matches where external_id = 'final'), '00:30', 'la hora de invierno es correcta');

-- Temporadas -----------------------------------------------------------------
select is((select label from public.current_seasons where competition_id = (select id from public.competitions where slug = 't-liga')), 'actual',
  'se muestra la temporada en juego, no la pasada ni la proxima');
select is((select finished from public.current_seasons where competition_id = (select id from public.competitions where slug = 't-copa')), false,
  'una competicion no termina antes de su fecha de fin');
select is((select finished from public.current_seasons where competition_id = (select id from public.competitions where slug = 't-otra')), true,
  'una competicion termina al pasar su fecha de fin');

-- Sin sesión -----------------------------------------------------------------
select pg_temp.entrar(null);
select isnt_empty($$ select id from public.matches $$, 'sin sesion se ven los partidos');
select lives_ok($$ select id, username from public.profiles $$, 'sin sesion se ven los nombres');
select throws_ok($$ select role from public.profiles $$, '42501', null, 'sin sesion no se ve el rol');
select throws_ok($$ select * from public.watched_matches $$, '42501', null, 'sin sesion no se ven partidos vistos');
select throws_ok($$ select * from public.follows $$, '42501', null, 'sin sesion no se ve que sigue cada uno');
select throws_ok($$ select * from public.my_progress() $$, '42501', null, 'sin sesion no hay progreso');
select throws_ok($$ insert into public.teams (slug, name, short_name) values ('x', 'x', 'x') $$, '42501', null, 'sin sesion no se crea nada');

select throws_ok($$ select * from public.import_log $$, '42501', null, 'sin sesion no se ve el registro');

-- Beto -------------------------------------------------------------------------
select pg_temp.entrar('b1');
select lives_ok($$ insert into public.watched_matches (match_id) values (pg_temp.partido('t-liga','actual','1')) $$, 'un usuario marca un partido');

-- Ana --------------------------------------------------------------------------
select pg_temp.entrar('a1');
select lives_ok($$ insert into public.watched_matches (match_id, mode) values (pg_temp.partido('t-liga','actual','1'), 'tv'), (pg_temp.partido('t-liga','pasada','1'), null) $$, 'otro usuario marca el mismo partido');
select is((select count(*)::int from public.watched_matches), 2, 'solo ve los suyos');
select throws_ok($$ insert into public.watched_matches (user_id, match_id) values ('00000000-0000-0000-0000-0000000000b1', pg_temp.partido('t-liga','actual','2')) $$, '42501', null, 'no puede marcar por otro');
select throws_ok($$ select role from public.profiles $$, '42501', null, 'con sesion tampoco se ve el rol');
select throws_ok($$ update public.profiles set role = 1 $$, '42501', null, 'no puede hacerse admin');
select throws_ok($$ insert into public.profiles (id, username, role) values (gen_random_uuid(), 'falso', 1) $$, '42501', null, 'no puede crear perfiles');
select throws_ok($$ select * from public.team_aliases $$, '42501', null, 'no ve la tabla interna de equipos');
select throws_ok($$ insert into public.competitions (slug, name) values ('x', 'x') $$, '42501', null, 'no puede crear competiciones');
select is_empty($$ update public.matches set city = 'x' returning id $$, 'no puede editar partidos');
select is_empty($$ delete from public.teams returning id $$, 'no puede borrar equipos');
select is_empty($$ update public.profiles set username = 'robado' where username = 'beto' returning id $$, 'no puede cambiar el nombre de otro');

-- Seguir y progreso
select lives_ok($$ insert into public.follows (competition_id, team_id) values
  ((select id from public.competitions where slug = 't-liga'), null),
  ((select id from public.competitions where slug = 't-liga'), pg_temp.equipo('t-uno')),
  (null, pg_temp.equipo('t-dos')) $$, 'sigue una competicion, un equipo en ella y un equipo en todo');
select throws_ok($$ insert into public.follows (competition_id) select id from public.competitions where slug = 't-liga' $$, '23505', null, 'no puede seguir dos veces lo mismo');
select throws_ok($$ insert into public.follows (competition_id) values (null) $$, '23514', null, 'tiene que seguir algo');
select results_eq(
  $$ select competition_name, team_name, season_label, total::int, watched::int from public.my_progress() order by 1 desc, 2 nulls first $$,
  $$ values ('Liga', null, 'actual', 3, 1), ('Liga', 'Dos', 'actual', 2, 1), ('Liga', 'Uno', 'actual', 2, 1), ('Copa', 'Dos', 'actual', 1, 0) $$,
  'cuenta bien, sin cancelados ni otras temporadas');
select is((select next_kickoff_at from public.my_progress() where team_name = 'Uno'), now() + interval '5 days', 'el proximo partido salta los cancelados');

select is_empty($$ select * from public.import_log $$, 'un usuario normal no ve el registro');
select throws_ok($$ insert into public.import_log (competition, ok) values ('x', true) $$, '42501', null, 'ni escribe en el');

-- Admin ------------------------------------------------------------------------
select pg_temp.entrar('c1');
select isnt_empty($$ update public.matches set home_score = 2, away_score = 1, status = 'finished' where id = pg_temp.partido('t-liga','actual','1') returning id $$, 'el admin apunta un resultado');
select is_empty($$ select 1 from public.watched_matches $$, 'el admin tampoco ve lo que han visto otros');

select isnt_empty($$ select * from public.import_log where error = 'prueba' $$, 'el admin ve el registro');

-- Borrados ---------------------------------------------------------------------
select set_config('role', 'postgres', true);
select throws_ok($$ delete from public.competitions where slug = 't-liga' $$, '23503', null, 'no se borra una competicion con partidos vistos');
delete from auth.users where id = '00000000-0000-0000-0000-0000000000a1';
select is((select count(*)::int from public.watched_matches where user_id::text like '%a1') + (select count(*)::int from public.follows where user_id::text like '%a1') + (select count(*)::int from public.profiles where id::text like '%a1'), 0,
  'al borrar un usuario se borran todos sus datos');
select is((select count(*)::int from public.watched_matches where user_id::text like '%b1'), 1, 'y se conservan los de los demas');

select * from finish();
rollback;
