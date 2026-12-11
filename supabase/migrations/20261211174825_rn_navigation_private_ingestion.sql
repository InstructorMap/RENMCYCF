create table if not exists public.rn_navigation_events (
event_id uuid primary key, session_id uuid not null, occurred_at timestamptz not null default now(),
device text not null check(device in ('mobile','desktop','tablet')),
source text not null check(source in ('direct','search','social','referral','campaign')),
campaign text not null check(campaign in ('none','other','renmcycf-a1','renmcycf-a2','renmcycf-a3','renmcycf-a4','renmcycf-institutos','renmcycf-judicial')),
section text not null check(section in ('inicio','perfiles','auditoria','categorias','aranceles','convenios-b2b','institucional','biblioteca','portal-divulgacion','red-empresas')),
kind text not null check(kind in ('view','click','depth')),
target text check(target in ('perfil-profesional','perfil-institucion','perfil-estudiante','perfil-instructor','perfil-entidad-juridica','iniciar-matriculacion','verificar-matricula','empezar-tramite-beneficios','empezar-tramite-proceso','cta-final-matricularme','matricularme','convenios','red-judicial','verificar','other')),
cell_x smallint check(cell_x between 0 and 7),cell_y smallint check(cell_y between 0 and 7),
depth smallint check(depth in (25,50,75,100)),
check((kind='click' and target is not null and depth is null and ((cell_x is null and cell_y is null) or (cell_x is not null and cell_y is not null))) or (kind='view' and target is null and cell_x is null and cell_y is null and depth is null) or (kind='depth' and target is null and cell_x is null and cell_y is null and depth is not null))
);
alter table public.rn_navigation_events enable row level security;
revoke all on public.rn_navigation_events from public,anon,authenticated;
grant select,insert on public.rn_navigation_events to service_role;
create index if not exists rn_nav_session_idx on public.rn_navigation_events(session_id,occurred_at);
create index if not exists rn_nav_time_idx on public.rn_navigation_events(occurred_at);
create or replace function public.rn_navigation_ingest(p_event uuid,p_session uuid,p_device text,p_source text,p_campaign text,p_section text,p_kind text,p_target text,p_x smallint,p_y smallint,p_depth smallint) returns boolean language plpgsql security invoker set search_path='' as $$
begin
if current_user <> 'service_role' then raise exception 'Server only' using errcode='42501'; end if;
perform pg_catalog.pg_advisory_xact_lock(pg_catalog.hashtextextended(p_session::text,0));
if (select count(*) from public.rn_navigation_events where session_id=p_session and occurred_at>=now()-interval '1 day')>=80 then return false; end if;
insert into public.rn_navigation_events(event_id,session_id,device,source,campaign,section,kind,target,cell_x,cell_y,depth)
values(p_event,p_session,p_device,p_source,p_campaign,p_section,p_kind,p_target,p_x,p_y,p_depth) on conflict(event_id) do nothing;
return true;
end $$;
revoke all on function public.rn_navigation_ingest(uuid,uuid,text,text,text,text,text,text,smallint,smallint,smallint) from public,anon,authenticated;
grant execute on function public.rn_navigation_ingest(uuid,uuid,text,text,text,text,text,text,smallint,smallint,smallint) to service_role;