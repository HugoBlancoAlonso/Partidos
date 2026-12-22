-- Cambio de temporada: la nueva convive con la anterior y no se pierde nada. Todo se deshace al terminar.
begin;
create extension if not exists pgtap with schema extensions;
select plan(18);

-- Una liga de tres equipos. p_inicio son los días que faltan para que empiece.
create function pg_temp.liga(p_nombre text, p_inicio int, p_tercero text) returns jsonb language sql as $$ select jsonb_build_object(
  'competicion', '{"id": "t-liga", "nombre": "Liga", "tipo": "clubes"}'::jsonb,
  'temporada', jsonb_build_object('nombre', p_nombre, 'inicio', current_date + p_inicio, 'fin', current_date + p_inicio + 280),
  'fases', '[{"id": "liga", "nombre": "Liga", "tipo": "liga"}]'::jsonb,
  'equipos', jsonb_build_array('{"id": "t-uno", "nombre": "Uno"}'::jsonb, '{"id": "t-dos", "nombre": "Dos"}'::jsonb, jsonb_build_object('id', p_tercero, 'nombre', p_tercero)),
  'partidos', jsonb_build_array(
    jsonb_build_object('id', '1', 'fase', 'liga', 'local', 't-uno', 'visitante', 't-dos', 'fecha', current_date + p_inicio),
    jsonb_build_object('id', '2', 'fase', 'liga', 'local', 't-dos', 'visitante', p_tercero, 'fecha', current_date + p_inicio + 280))) $$;
create function pg_temp.pasan(p_dias int) returns void language sql as $$
  update public.seasons set start_date = start_date - p_dias, end_date = end_date - p_dias;
  update public.matches set match_date = match_date - p_dias; $$;
create function pg_temp.actual() returns text language sql as $$ select c.label || case when c.finished then ' terminada' else '' end from public.current_seasons c join public.competitions k on k.id = c.competition_id where k.slug = 't-liga' $$;
create function pg_temp.entrar(p_rol text) returns void language plpgsql as $$ begin
  perform set_config('request.jwt.claims', '{"role": "authenticated", "sub": "00000000-0000-0000-0000-0000000000a1"}', true);
  perform set_config('role', p_rol, true); end $$;
grant execute on all functions in schema pg_temp to authenticated;
insert into auth.users (id, email) values ('00000000-0000-0000-0000-0000000000a1', 'ana@prueba.test');

-- Quedan 20 días de temporada y Ana ha visto un partido
select lives_ok($$ select public.import_season(pg_temp.liga('2026/27', -260, 't-tres')) $$, 'la temporada en juego');
select pg_temp.entrar('authenticated');
insert into public.follows (competition_id) select id from public.competitions where slug = 't-liga';
insert into public.follows (team_id) select id from public.teams where slug = 't-uno';
insert into public.watched_matches (match_id) select m.id from public.matches m where m.external_id = '1';
select pg_temp.entrar('postgres');

-- Se publica la siguiente, con un equipo ascendido
select is(public.import_season(pg_temp.liga('2027/28', 90, 't-cuatro')) - '{temporada,competicion}'::text[] @> '{"nuevos": 2, "equipos_nuevos": ["t-cuatro"]}', true, 'la nueva son otros partidos, y solo es nuevo el ascendido');
select is((select count(*)::int from public.competitions where slug = 't-liga'), 1, 'la competicion es la misma');
select is(pg_temp.actual(), '2026/27', 'mientras se juega la antigua, sigue siendo la actual');
select pg_temp.pasan(50);
select is(pg_temp.actual(), '2026/27 terminada', 'en verano se ve la antigua, terminada');
select pg_temp.entrar('authenticated');
select results_eq($$ select season_label, watched::int, total::int from public.my_progress() where team_id is null $$, $$ values ('2026/27', 1, 2) $$, 'con lo que vio');
select pg_temp.entrar('postgres');

-- Empieza la nueva
select pg_temp.pasan(39);
select is(pg_temp.actual(), '2026/27 terminada', 'el dia antes todavia no cambia');
select pg_temp.pasan(1);
select is(pg_temp.actual(), '2027/28', 'el dia que empieza pasa a ser la actual');
select pg_temp.entrar('authenticated');
select results_eq($$ select season_label, team_name, watched::int, total::int from public.my_progress() order by 2 nulls first $$,
  $$ values ('2027/28', null, 0, 2), ('2027/28', 'Uno', 0, 1) $$, 'sigue lo mismo sin volver a seguirlo, y empieza de cero');
select results_eq($$ select s.label, m.external_id from public.watched_matches w join public.matches m on m.id = w.match_id join public.seasons s on s.id = m.season_id $$,
  $$ values ('2026/27', '1') $$, 'y lo que vio sigue en la temporada anterior');
select pg_temp.entrar('postgres');

-- Despistes al preparar el archivo nuevo
create temp table antes as select * from public.matches;
select throws_like($$ select public.import_season(pg_temp.liga('2026/27', 0, 't-cuatro')) $$, 'La temporada «2026/27» ya existe y empieza el%', 'no se puede olvidar cambiar el nombre');
select throws_like($$ select public.import_season(pg_temp.liga('27-28', 0, 't-cuatro')) $$, 'Las fechas de «27-28» se pisan con las de «2027/28»%', 'ni escribirlo de otra forma');
select set_eq('select * from public.matches', 'select * from antes', 'y no se toca ningun partido');
select is((select count(*)::int from public.seasons s join public.competitions c on c.id = s.competition_id where c.slug = 't-liga'), 2, 'ni se crean temporadas de mas');
select lives_ok($$ select public.import_season(pg_temp.liga('2027/28', 5, 't-cuatro')) $$, 'mover unos dias el inicio si se puede');
select lives_ok($$ select public.import_season(pg_temp.liga('2028/29', 366, 't-cuatro')) $$, 'y preparar la siguiente');
select is(pg_temp.actual(), '2026/27 terminada', 'si se retrasa el inicio, vuelve a esperar');
select throws_ok($$ delete from public.competitions where slug = 't-liga' $$, '23503', null, 'no se puede borrar la competicion con partidos vistos');

select * from finish();
rollback;
