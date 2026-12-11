const origins=new Set(["https://renmcycf.com.ar","https://www.renmcycf.com.ar"]);
const uuid=/^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$/i;
const sets={device:["mobile","desktop","tablet"],source:["direct","search","social","referral","campaign"],campaign:["none","other","renmcycf-a1","renmcycf-a2","renmcycf-a3","renmcycf-a4","renmcycf-institutos","renmcycf-judicial"],section:["inicio","perfiles","auditoria","categorias","aranceles","convenios-b2b","institucional","biblioteca","portal-divulgacion","red-empresas"],kind:["view","click","depth"],target:["perfil-profesional","perfil-institucion","perfil-estudiante","perfil-instructor","perfil-entidad-juridica","iniciar-matriculacion","verificar-matricula","empezar-tramite-beneficios","empezar-tramite-proceso","cta-final-matricularme","matricularme","convenios","red-judicial","verificar","other"]};
const relam={campaign:["none","other","relam-profesionales","relam-tecnicos","relam-estudiantes","relam-instituciones","relam-seguridad"],section:["inicio","relam-promo","relam-perfiles","relam-profesionales","relam-instituciones","relam-directorio","relam-legal"],target:["relam-acreditar","relam-convenio","relam-terminos","relam-promo","relam-directorio","other"]};
Deno.serve(async req=>{
const origin=req.headers.get("origin")||"";if(!origins.has(origin))return new Response(null,{status:403});
const headers={"Access-Control-Allow-Origin":origin,"Access-Control-Allow-Methods":"POST, OPTIONS","Access-Control-Allow-Headers":"content-type","Vary":"Origin","Cache-Control":"no-store"};
const reply=(status:number)=>new Response(null,{status,headers});
if(req.method==="OPTIONS")return reply(204);if(req.method!=="POST")return reply(405);
try{
const reader=req.body?.getReader();if(!reader)return reply(400);let size=0;const chunks:Uint8Array[]=[];while(true){const {done,value}=await reader.read();if(done)break;size+=value.length;if(size>1200){await reader.cancel();return reply(413);}chunks.push(value);}
const bytes=new Uint8Array(size);let pos=0;for(const c of chunks){bytes.set(c,pos);pos+=c.length;}
const b=JSON.parse(new TextDecoder().decode(bytes));if(!b||![b.event,b.session].every(x=>typeof x==="string"&&uuid.test(x)))return reply(400);
const project=b.project??"renmcycf";if(!["renmcycf","relam"].includes(project))return reply(400);
const allowed=project==="relam"?{...sets,...relam}:sets;
for(const k of ["device","source","campaign","section","kind"] as const)if(!allowed[k].includes(b[k]))return reply(400);
if(b.kind==="click"){if(!allowed.target.includes(b.target)||b.depth!=null||!((b.x==null&&b.y==null)||[b.x,b.y].every(x=>Number.isInteger(x)&&x>=0&&x<=7)))return reply(400);}
else if(b.target!=null||b.x!=null||b.y!=null||(b.kind==="depth"?![25,50,75,100].includes(b.depth):b.depth!=null))return reply(400);
const key=Deno.env.get("SUPABASE_SERVICE_ROLE_KEY"),url=Deno.env.get("SUPABASE_URL");if(!key||!url)return reply(503);
const res=await fetch(url+"/rest/v1/rpc/rn_navigation_ingest_scoped",{method:"POST",headers:{apikey:key,Authorization:"Bearer "+key,"Content-Type":"application/json"},body:JSON.stringify({p_project:project,p_event:b.event,p_session:b.session,p_device:b.device,p_source:b.source,p_campaign:b.campaign,p_section:b.section,p_kind:b.kind,p_target:b.target??null,p_x:b.x??null,p_y:b.y??null,p_depth:b.depth??null}),signal:AbortSignal.timeout(5000)});
if(!res.ok)return reply(503);return reply(await res.json()?204:429);
}catch{return reply(400);}
});