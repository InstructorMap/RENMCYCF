alter table public.rn_navigation_events add column project_key text not null default 'renmcycf' check(project_key in ('renmcycf','relam'));
alter table public.rn_navigation_events drop constraint rn_navigation_events_campaign_check,drop constraint rn_navigation_events_section_check,drop constraint rn_navigation_events_target_check;
alter table public.rn_navigation_events add constraint rn_navigation_events_campaign_check check(((project_key='renmcycf' and campaign in ('none','other','renmcycf-a1','renmcycf-a2','renmcycf-a3','renmcycf-a4','renmcycf-institutos','renmcycf-judicial')) or (project_key='relam' and campaign in ('none','other','relam-profesionales','relam-tecnicos','relam-estudiantes','relam-instituciones','relam-seguridad')))), add constraint rn_navigation_events_section_check check(((project_key='renmcycf' and section in ('inicio','perfiles','auditoria','categorias','aranceles','convenios-b2b','institucional','biblioteca','portal-divulgacion','red-empresas')) or (project_key='relam' and section in ('inicio','relam-promo','relam-perfiles','relam-profesionales','relam-instituciones','relam-directorio','relam-legal')))), add constraint rn_navigation_events_target_check check(target is null or ((project_key='renmcycf' and target in ('perfil-profesional','perfil-institucion','perfil-estudiante','perfil-instructor','perfil-entidad-juridica','iniciar-matriculacion','verificar-matricula','empezar-tramite-beneficios','empezar-tramite-proceso','cta-final-matricularme','matricularme','convenios','red-judicial','verificar','other')) or (project_key='relam' and target in ('relam-acreditar','relam-convenio','relam-terminos','relam-promo','relam-directorio','other'))));
create index rn_navigation_events_project_time_idx on public.rn_navigation_events(project_key,occurred_at);
CREATE OR REPLACE FUNCTION public.rn_navigation_ingest_scoped(p_project text, p_event uuid, p_session uuid, p_device text, p_source text, p_campaign text, p_section text, p_kind text, p_target text, p_x smallint, p_y smallint, p_depth smallint)
 RETURNS boolean
 LANGUAGE plpgsql
 SET search_path TO ''
AS $function$
begin
if current_user <> 'service_role' then raise exception 'Server only' using errcode='42501'; end if;
if p_project is null or p_project not in ('renmcycf','relam') then raise exception 'Invalid project' using errcode='22023';end if;
perform pg_catalog.pg_advisory_xact_lock(pg_catalog.hashtextextended(p_project||':'||p_session::text,0));
if (select count(*) from public.rn_navigation_events where project_key=p_project and session_id=p_session and occurred_at>=now()-interval '1 day')>=80 then return false; end if;
insert into public.rn_navigation_events(project_key,event_id,session_id,device,source,campaign,section,kind,target,cell_x,cell_y,depth)
values(p_project,p_event,p_session,p_device,p_source,p_campaign,p_section,p_kind,p_target,p_x,p_y,p_depth) on conflict(event_id) do nothing;
return true;
end $function$;
CREATE OR REPLACE FUNCTION public.rn_navigation_summary_scoped(p_project text,p_days integer, p_device text)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE
 SET search_path TO ''
AS $function$
declare result jsonb;
begin
if current_user <> 'service_role' then raise exception 'Server only' using errcode='42501'; end if;
if p_project is null or p_project not in ('renmcycf','relam') then raise exception 'Invalid project' using errcode='22023';end if;
if p_days is null or p_days not in (7,30,90) or p_device is null or p_device not in ('all','mobile','desktop','tablet') then raise exception 'Invalid filter' using errcode='22023';end if;
with events as materialized (select * from public.rn_navigation_events where project_key=p_project and occurred_at >= now()-make_interval(days=>p_days) and (p_device='all' or device=p_device))
select jsonb_build_object('project',p_project,'days',p_days,'device',p_device,'sessions',(select count(distinct session_id) from events),'events',(select count(*) from events),'clicks',(select count(*) from events where kind='click'),'cells',coalesce((select jsonb_agg(to_jsonb(c)) from (select section,cell_x as x,cell_y as y,count(*) as clicks from events where kind='click' and cell_x is not null group by 1,2,3)c),'[]'::jsonb),'sections',coalesce((select jsonb_agg(to_jsonb(s)) from (select section,count(distinct session_id) filter(where kind='view') as viewed_sessions,count(*) filter(where kind='click') as clicks,count(distinct session_id) filter(where kind='depth' and depth=75) as depth75_sessions from events group by 1 order by 2 desc)s),'[]'::jsonb),'campaigns',coalesce((select jsonb_agg(to_jsonb(c)) from (select campaign,count(distinct session_id) as sessions,count(*) filter(where kind='click') as clicks from events group by 1 order by 2 desc)c),'[]'::jsonb),'sources',coalesce((select jsonb_agg(to_jsonb(s)) from (select source,count(distinct session_id) as sessions from events group by 1 order by 2 desc)s),'[]'::jsonb),'targets',coalesce((select jsonb_agg(to_jsonb(t)) from (select target,count(*) as clicks from events where kind='click' group by 1 order by 2 desc)t),'[]'::jsonb)) into result;
return result;
end $function$;
create or replace function public.rn_navigation_ingest(p_event uuid,p_session uuid,p_device text,p_source text,p_campaign text,p_section text,p_kind text,p_target text,p_x smallint,p_y smallint,p_depth smallint) returns boolean language sql security invoker set search_path='' as $$select public.rn_navigation_ingest_scoped('renmcycf',p_event,p_session,p_device,p_source,p_campaign,p_section,p_kind,p_target,p_x,p_y,p_depth)$$;
create or replace function public.rn_navigation_summary(p_days integer,p_device text) returns jsonb language sql stable security invoker set search_path='' as $$select public.rn_navigation_summary_scoped('renmcycf',p_days,p_device)$$;
CREATE OR REPLACE FUNCTION public.asari_arm_monthly_aggregate()
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE
 SET search_path TO ''
AS $function$
declare p timestamptz:=date_trunc('month',now() at time zone 'America/Argentina/Buenos_Aires') at time zone 'America/Argentina/Buenos_Aires';
begin
 if current_user<>'service_role' then raise exception 'Server only' using errcode='42501';end if;
 return jsonb_build_object('period_start',p,'renmcycf',(select count(*) from public.renmcycf_solicitudes where deleted_at is null and created_at>=p),'relam',(select count(*) from public.renmcycf_acreditaciones_relam where deleted_at is null and created_at>=p),'renmcycf_navigation',jsonb_build_object('sessions_month',(select count(distinct session_id) from public.rn_navigation_events where project_key='renmcycf' and occurred_at>=p),'events_month',(select count(*) from public.rn_navigation_events where project_key='renmcycf' and occurred_at>=p),'clicks_month',(select count(*) from public.rn_navigation_events where project_key='renmcycf' and occurred_at>=p and kind='click'),'heat_clicks_month',(select count(*) from public.rn_navigation_events where project_key='renmcycf' and occurred_at>=p and kind='click' and cell_x is not null),'registry_entries_month',(select count(*) from public.renmcycf_padron where deleted_at is null and relam_acreditacion_id is null and fecha_alta>=p)));
end $function$;
revoke all on function public.rn_navigation_ingest_scoped(text,uuid,uuid,text,text,text,text,text,text,smallint,smallint,smallint),public.rn_navigation_summary_scoped(text,integer,text) from public,anon,authenticated;
grant execute on function public.rn_navigation_ingest_scoped(text,uuid,uuid,text,text,text,text,text,text,smallint,smallint,smallint),public.rn_navigation_summary_scoped(text,integer,text) to service_role;