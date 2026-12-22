-- Pruebas del importador. Todo se deshace al terminar.
begin;
create extension if not exists pgtap with schema extensions;
select plan(55);

-- Copa con liga, semifinal a ida y vuelta y final
create function pg_temp.copa() returns jsonb language sql as $$ select '{
  "competicion": {"id": "t-copa", "nombre": "Copa", "tipo": "clubes"},
  "temporada": {"nombre": "2026/27", "inicio": "2026-08-01", "fin": "2027-05-30"},
  "fases": [{"id": "liga", "nombre": "Liga", "tipo": "liga"}, {"id": "sf", "nombre": "Semifinal", "tipo": "eliminatoria"}, {"id": "final", "nombre": "Final", "tipo": "eliminatoria"}],
  "equipos": [{"id": "t-alfa", "nombre": "Alfa"}, {"id": "t-beta", "nombre": "Beta", "nombre_corto": "Bet"}],
  "partidos": [
    {"id": "1", "fase": "liga", "jornada": 1, "local": "t-alfa", "visitante": "t-beta", "fecha": "2026-08-15", "hora": "21:00", "ciudad": "León"},
    {"id": "2", "fase": "liga", "jornada": 2, "local": "t-beta", "visitante": "t-alfa", "fecha": "2027-01-10"},
    {"id": "3", "fase": "sf", "cruce": "SF1", "ida_vuelta": "ida", "local": "t-alfa", "visitante": "t-beta"},
    {"id": "4", "fase": "sf", "cruce": "SF1", "ida_vuelta": "vuelta", "local": "t-beta", "visitante": "t-alfa"},
    {"id": "5", "fase": "final", "cruce": "F", "local_de": "ganador:SF1", "local_texto": "Ganador semifinal 1"}
  ]}'::jsonb $$;
create function pg_temp.api(p_id text, p_nombre text, p_slug text) returns jsonb language sql as $$ select jsonb_build_object(
  'fuente', 'football-data', 'competicion', '{"id": "t-liga", "nombre": "Liga", "tipo": "clubes"}'::jsonb,
  'temporada', '{"nombre": "2026/27", "inicio": "2026-08-01", "fin": "2027-05-30"}'::jsonb, 'fases', '[{"id": "liga", "nombre": "Liga", "tipo": "liga"}]'::jsonb,
  'equipos', jsonb_build_array(jsonb_build_object('id', p_slug, 'id_fuente', p_id, 'nombre', p_nombre), '{"id": "t-gama", "id_fuente": "902", "nombre": "Gama"}'::jsonb),
  'partidos', jsonb_build_array(jsonb_build_object('id', '1', 'fase', 'liga', 'local', p_slug, 'visitante', 't-gama', 'comienzo', '2026-08-15T19:00:00Z'))) $$;
create function pg_temp.errores(p jsonb) returns text language sql as $$ select string_agg(e, ' / ') from public.import_season_errors(p) e $$;
create function pg_temp.con(p_partido int, p_cambio jsonb) returns jsonb language sql as $$
  select jsonb_set(pg_temp.copa(), array['partidos', p_partido::text], pg_temp.copa() #> array['partidos', p_partido::text] || p_cambio) $$;
create view pg_temp.copa_partidos as select m.* from public.matches m join public.seasons s on s.id = m.season_id join public.competitions c on c.id = s.competition_id where c.slug = 't-copa';

-- Importar -------------------------------------------------------------------
select is(public.import_season(pg_temp.copa(), true) - 'equipos_nuevos', '{"competicion": "Copa", "temporada": "2026/27", "nuevos": 5, "actualizados": 0, "sin_cambios": 0, "huecos_quitados": 0, "cruces_rellenados": 0, "no_estan_en_el_archivo": []}', 'la prueba dice lo que pasaria');
select is((select count(*)::int from public.competitions where slug = 't-copa') + (select count(*)::int from public.teams where slug like 't-%'), 0, 'y no guarda nada');
select is(public.import_season(pg_temp.copa()) -> 'equipos_nuevos', '["Alfa", "Beta"]', 'dice que equipos son nuevos');
select is((select count(*)::int from pg_temp.copa_partidos), 5, 'guarda todos los partidos');
select is((select to_char(kickoff_at at time zone 'UTC', 'YYYY-MM-DD HH24:MI') from pg_temp.copa_partidos where external_id = '1'), '2026-08-15 19:00', 'la hora es la de España');
select ok((select kickoff_at is null and match_date = '2027-01-10' from pg_temp.copa_partidos where external_id = '2'), 'admite fecha sin hora');
select ok((select home_from = 'winner:SF1' and home_team_id is null and home_label = 'Ganador semifinal 1' from pg_temp.copa_partidos where external_id = '5'), 'guarda de donde sale cada finalista');
select results_eq($$ select g.key, g.position::int from public.stages g join public.seasons s on s.id = g.season_id join public.competitions c on c.id = s.competition_id where c.slug = 't-copa' order by 2 $$,
  $$ values ('liga', 1), ('sf', 2), ('final', 3) $$, 'las fases van en orden');

-- Repetir --------------------------------------------------------------------
create temp table antes as select * from pg_temp.copa_partidos;
select is(public.import_season(pg_temp.copa()) - '{competicion,temporada}'::text[], '{"nuevos": 0, "actualizados": 0, "sin_cambios": 5, "huecos_quitados": 0, "cruces_rellenados": 0, "equipos_nuevos": [], "no_estan_en_el_archivo": []}', 'repetir no cambia nada');
select set_eq('select * from pg_temp.copa_partidos', 'select * from antes', 'los partidos quedan identicos');
select is(public.import_season(pg_temp.con(0, '{"estado": "terminado", "resultado": [2, 1]}')) ->> 'actualizados', '1', 'un resultado nuevo cambia solo ese partido');
select ok((select status = 'finished' and home_score = 2 and away_score = 1 and city = 'León' from pg_temp.copa_partidos where external_id = '1'), 'y lo guarda bien');
select is(public.import_season(pg_temp.con(3, '{"estado": "terminado", "resultado": [1, 1], "prorroga": true, "penaltis": [4, 3]}')) ->> 'actualizados', '2', 'corregir un resultado tambien lo quita si ya no esta');
select ok((select extra_time and home_penalties = 4 from pg_temp.copa_partidos where external_id = '4'), 'guarda prorroga y penaltis');

-- Eliminatorias: el clasificado se coloca solo
create function pg_temp.finalista() returns text language sql as $$ select t.name from pg_temp.copa_partidos m left join public.teams t on t.id = m.home_team_id where m.external_id = '5' $$;
create function pg_temp.sf(p_ida jsonb, p_vuelta jsonb) returns jsonb language sql as $$
  select public.import_season(jsonb_set(jsonb_set(pg_temp.copa(), '{partidos,2}', pg_temp.copa() #> '{partidos,2}' || p_ida), '{partidos,3}', pg_temp.copa() #> '{partidos,3}' || p_vuelta)) $$;
select is(pg_temp.sf('{"estado": "terminado", "resultado": [2, 0]}', '{}') ->> 'cruces_rellenados', '0', 'con solo la ida jugada no pasa nadie');
select is(pg_temp.sf('{"estado": "terminado", "resultado": [2, 0]}', '{"estado": "terminado", "resultado": [3, 0]}') ->> 'cruces_rellenados', '1', 'al jugarse la vuelta se coloca al ganador');
select is(pg_temp.finalista(), 'Beta', 'cuenta el global de los dos partidos');
select is(pg_temp.sf('{"estado": "terminado", "resultado": [2, 0]}', '{"estado": "terminado", "resultado": [3, 0]}') - '{competicion,temporada}'::text[], '{"nuevos": 0, "actualizados": 0, "sin_cambios": 5, "huecos_quitados": 0, "cruces_rellenados": 0, "equipos_nuevos": [], "no_estan_en_el_archivo": []}', 'repetir no cambia nada');
select pg_temp.sf('{"estado": "terminado", "resultado": [2, 0]}', '{"estado": "terminado", "resultado": [2, 0]}');
select is(pg_temp.finalista(), null, 'si el global esta empatado y no hay penaltis, se queda sin decidir');
select pg_temp.sf('{"estado": "terminado", "resultado": [2, 0]}', '{"estado": "terminado", "resultado": [2, 0], "prorroga": true, "penaltis": [3, 4]}');
select is(pg_temp.finalista(), 'Alfa', 'los penaltis deciden, tambien si gana el visitante');
select pg_temp.sf('{}', '{}');
select is(pg_temp.finalista(), null, 'al borrar los resultados se vacia');

-- Cadena de rondas en una sola importacion: semifinales, final y tercer puesto
select public.import_season('{"competicion": {"id": "t-cadena", "nombre": "Cadena", "tipo": "clubes"}, "temporada": {"nombre": "2027", "inicio": "2027-01-01", "fin": "2027-02-01"},
  "fases": [{"id": "f", "nombre": "F", "tipo": "eliminatoria"}], "equipos": [{"id": "t-w", "nombre": "W"}, {"id": "t-x", "nombre": "X"}, {"id": "t-y", "nombre": "Y"}, {"id": "t-z", "nombre": "Z"}],
  "partidos": [{"id": "c", "fase": "f", "cruce": "S", "local_de": "ganador:F", "visitante": "t-w"}, {"id": "f", "fase": "f", "cruce": "F", "local_de": "ganador:A", "visitante_de": "ganador:B", "estado": "terminado", "resultado": [0, 1]}, {"id": "3", "fase": "f", "cruce": "T", "local_de": "perdedor:A", "visitante_de": "perdedor:B"},
  {"id": "a", "fase": "f", "cruce": "A", "local": "t-w", "visitante": "t-x", "estado": "terminado", "resultado": [1, 2]}, {"id": "b", "fase": "f", "cruce": "B", "local": "t-y", "visitante": "t-z", "estado": "terminado", "resultado": [1, 1], "penaltis": [5, 4]}]}');
select results_eq($$ select m.external_id, h.name, a.name from public.matches m join public.seasons s on s.id = m.season_id join public.competitions c on c.id = s.competition_id left join public.teams h on h.id = m.home_team_id left join public.teams a on a.id = m.away_team_id where c.slug = 't-cadena' and m.external_id in ('c', 'f', '3') order by 1 $$,
  $$ values ('3', 'W', 'Z'), ('c', 'Y', 'W'), ('f', 'X', 'Y') $$, 'rellena varias rondas a la vez y el tercer puesto');
select is(pg_temp.errores(pg_temp.con(4, '{"local": "t-alfa"}')), 'Partido 5: usa «local» o «local_de», no los dos', 'un equipo o su origen, no los dos');
select is(pg_temp.errores(pg_temp.con(3, '{"local": "t-alfa", "visitante": "t-beta"}')), 'Cruce SF1: en la vuelta tienen que jugar los mismos equipos, cambiados de campo', 'la vuelta es en el otro campo');

-- Escudos y banderas
select public.import_season('{"competicion": {"id": "t-paises", "nombre": "P", "tipo": "selecciones"}, "temporada": {"nombre": "2027", "inicio": "2027-01-01", "fin": "2027-02-01"}, "fases": [{"id": "f", "nombre": "F", "tipo": "liga"}],
  "equipos": [{"id": "t-ingles", "nombre": "I", "pais": "GB-ENG"}, {"id": "t-raro", "nombre": "R"}], "partidos": [{"id": "1", "fase": "f"}]}');
select results_eq($$ select crest_url from public.teams where slug in ('t-ingles', 't-raro') order by slug $$, $$ values ('https://flagcdn.com/w80/gb-eng.png'), (null) $$, 'las selecciones llevan su bandera');
select public.import_season(jsonb_set(pg_temp.copa(), '{equipos,0,escudo}', '"/escudos/alfa.png"'));
select public.import_season(jsonb_set(pg_temp.copa(), '{equipos,0,escudo}', '"/escudos/alfa-nuevo.png"'));
select public.import_season(pg_temp.copa());
select is((select crest_url from public.teams where slug = 't-alfa'), '/escudos/alfa-nuevo.png', 'el escudo escrito a mano se puede cambiar y no se pierde');

-- Colores
select public.import_season(jsonb_set(pg_temp.copa(), '{equipos,0,colores}', '["#FFFFFF", "#c8102e"]'));
select public.import_season(pg_temp.copa());
select is((select colors from public.teams where slug = 't-alfa'), array['#ffffff', '#c8102e'], 'guarda los colores y no los pierde');
select public.import_season(jsonb_set(pg_temp.copa(), '{equipos,0,colores}', '["#000000"]'));
select is((select colors from public.teams where slug = 't-alfa'), array['#000000'], 'los escritos a mano se pueden cambiar');
select is((select colors from public.teams where slug = 't-beta'), null, 'pueden no saberse');
select is(pg_temp.errores(jsonb_set(pg_temp.copa(), '{equipos,0,colores}', '["rojo"]')), 'Equipo t-alfa: «colores» tiene que ser como ["#c8102e", "#ffffff"], uno o dos', 'revisa como se escriben');

-- Huecos: se quitan al llegar el partido real, aunque alguien los haya marcado
insert into auth.users (id, email) values ('00000000-0000-0000-0000-0000000000a1', 'ana@prueba.test');
select is(public.import_season(jsonb_insert(pg_temp.copa(), '{partidos,-1}', '{"id": "hueco-final-1", "fase": "final", "fecha": "2027-05-30"}', true)) ->> 'nuevos', '1', 'crea un hueco');
insert into public.watched_matches (user_id, match_id) select '00000000-0000-0000-0000-0000000000a1', id from pg_temp.copa_partidos where external_id in ('hueco-final-1', '1');
select ok(public.import_season(pg_temp.copa()) @> '{"huecos_quitados": 1, "no_estan_en_el_archivo": []}', 'lo quita cuando ya no viene');
select is((select count(*)::int from pg_temp.copa_partidos), 5, 'y el total queda bien');
select is((select count(*)::int from public.watched_matches), 1, 'sin tocar los partidos vistos de verdad');

-- Quitar partidos y cambiar fases
select is(public.import_season(pg_temp.copa() #- '{partidos,1}') -> 'no_estan_en_el_archivo', '["2"]', 'avisa de los que faltan en el archivo');
select is((select count(*)::int from pg_temp.copa_partidos), 5, 'pero no los borra');
select lives_ok($$ select public.import_season(jsonb_set(jsonb_set(pg_temp.copa(), '{fases}', '[{"id": "final", "nombre": "La final", "tipo": "eliminatoria"}, {"id": "liga", "nombre": "Liga", "tipo": "liga"}]'),
  '{partidos}', (select jsonb_agg(case when m ->> 'fase' = 'sf' then m || '{"fase": "liga"}' else m end) from jsonb_array_elements(pg_temp.copa() -> 'partidos') m))) $$, 'se pueden reordenar y quitar fases');
select results_eq($$ select g.name, g.position::int from public.stages g join public.seasons s on s.id = g.season_id join public.competitions c on c.id = s.competition_id where c.slug = 't-copa' order by 2 $$,
  $$ values ('La final', 1), ('Liga', 2) $$, 'y quedan bien');

-- Temporada siguiente: misma competicion
select is(public.import_season(pg_temp.copa() || '{"temporada": {"nombre": "2027/28", "inicio": "2026-08-01", "fin": "2028-05-30"}}') ->> 'nuevos', '5', 'otra temporada son otros partidos');
select is((select count(*)::int from public.competitions where slug = 't-copa'), 1, 'de la misma competicion');

-- API: el equipo se reconoce por su numero aunque cambie de nombre
select is(public.import_season(pg_temp.api('901', 'Alfa CF', 't-alfa')) -> 'equipos_nuevos', '["Gama"]', 'un equipo ya creado a mano se reutiliza');
select is(public.import_season(pg_temp.api('901', 'Alfa Renombrado', 't-alfa-renombrado')) - '{competicion,temporada}'::text[], '{"nuevos": 0, "actualizados": 0, "sin_cambios": 1, "huecos_quitados": 0, "cruces_rellenados": 0, "equipos_nuevos": [], "no_estan_en_el_archivo": []}', 'y si la API le cambia el nombre no se duplica');
select throws_like($$ select public.import_season(pg_temp.api('999', 'Otro Alfa', 't-alfa')) $$, 'Hay equipos distintos con el mismo id%', 'dos equipos de la API no se confunden');
select throws_like($$ select public.import_season(pg_temp.api('901', 'Alfa', 't-alfa') - 'fuente') $$, 'Esta temporada ya se importó desde%', 'no se mezclan fuentes en una temporada');

-- Errores: todos a la vez y sin guardar nada -----------------------------------
select is(pg_temp.errores(pg_temp.copa()), null, 'un archivo correcto no tiene errores');
select is(pg_temp.errores('{}'), 'Falta «competicion» o no es un objeto { } / Falta «temporada» o no es un objeto { } / Falta «fases» o no es una lista [ ] / Falta «equipos» o no es una lista [ ] / Falta «partidos» o no es una lista [ ]', 'un archivo vacio dice lo que falta');
select throws_ok($$ select public.import_season(pg_temp.con(0, '{"local": "t-alfaa", "ciudad": "X"}')) $$, 'P0001', 'El archivo tiene 1 error. No se ha guardado nada.', 'un equipo mal escrito para la importacion');
select is((select city from pg_temp.copa_partidos where external_id = '1' limit 1), 'León', 'y no se guarda nada');
select is(pg_temp.errores(pg_temp.con(0, '{"local": "t-alfaa", "fase": "ligaa", "hora": "25:00", "visitnte": "x"}')),
  'Partido 1: el campo «visitnte» no existe / Partido 1: la fase «ligaa» no está en la lista de fases / Partido 1: el equipo «t-alfaa» no está en la lista de equipos / Partido 1: «hora» tiene que ser como 21:00 (si no se sabe, quita el campo)', 'dice todo lo que esta mal');
select is(pg_temp.errores(pg_temp.con(0, '{"fecha": "Por definir"}')), 'Partido 1: «fecha» tiene que ser como 2026-08-15 (si no se sabe, quita el campo)', 'no admite «Por definir»');
select is(pg_temp.errores(pg_temp.con(0, '{"fecha": "2027-06-15"}')), 'Partido 1: se juega el 2027-06-15, fuera de la temporada (2026-08-01 a 2027-05-30)', 'ningun partido fuera de la temporada');
select is(pg_temp.errores(pg_temp.con(0, '{"estado": "terminado", "resultado": "2-1"}')) || pg_temp.errores(pg_temp.con(0, '{"estado": "terminado"}')), 'Partido 1: «resultado» tiene que ser como [2, 1]Partido 1: está terminado y no tiene «resultado»', 'revisa los resultados');
select is(pg_temp.errores(pg_temp.con(1, '{"id": "1"}')) || pg_temp.errores(pg_temp.con(4, '{"local_de": "ganador:SF9"}')) || pg_temp.errores(pg_temp.con(3, '{"ida_vuelta": "ida"}')),
  'En «partidos» hay más de uno con el id «1»Partido 5: «ganador:SF9» no sirve; tiene que ser ganador: o perdedor: y un cruce anteriorCruce SF1: tiene que ser un solo partido, o uno de ida y otro de vuelta', 'revisa repetidos y cruces');

-- Permisos ---------------------------------------------------------------------
select ok(not has_function_privilege('anon', 'public.import_season(jsonb, boolean)', 'execute') and not has_function_privilege('authenticated', 'public.import_season(jsonb, boolean)', 'execute'), 'los usuarios no pueden importar');
set local role service_role;
select lives_ok($$ select public.import_season('{"competicion": {"id": "t-otra", "nombre": "Otra", "tipo": "clubes"}, "temporada": {"nombre": "2027", "inicio": "2027-01-01", "fin": "2027-02-01"}, "fases": [{"id": "f", "nombre": "F", "tipo": "liga"}], "equipos": [{"id": "t-z", "nombre": "Z"}], "partidos": [{"id": "1", "fase": "f", "local": "t-z"}]}') $$, 'el importador si puede, con su clave');
reset role;

select * from finish();
rollback;
