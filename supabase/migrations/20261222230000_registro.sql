-- Registro de importaciones: qué se actualizó, cuándo y si falló.
create table public.import_log (
  id bigint generated always as identity primary key,
  created_at timestamptz not null default now(),
  competition text not null, -- su slug, sin clave foránea: también se apuntan las que no llegan a guardarse
  ok boolean not null,
  summary jsonb, -- lo que devuelve import_season
  error text,
  check (ok = (error is null))
);

create index import_log_fecha_idx on public.import_log (created_at desc);

alter table public.import_log enable row level security;

-- Lo ve el admin y lo escribe el importador
revoke all on public.import_log from anon, authenticated;
grant select on public.import_log to authenticated;
grant select, insert, delete on public.import_log to service_role;
create policy admin_lee on public.import_log for select to authenticated using ((select public.is_admin()));
