const origins=new Set(["https://renmcycf.com.ar","https://www.renmcycf.com.ar"]);
Deno.serve(async req=>{
const origin=req.headers.get("origin")||"";if(!origins.has(origin))return new Response(null,{status:403});
const headers={"Access-Control-Allow-Origin":origin,"Access-Control-Allow-Methods":"POST, OPTIONS","Access-Control-Allow-Headers":"authorization,content-type,apikey","Vary":"Origin","Cache-Control":"no-store","Content-Type":"application/json"};
const reply=(status:number,data:unknown)=>new Response(JSON.stringify(data),{status,headers});
if(req.method==="OPTIONS")return new Response(null,{status:204,headers});
if(req.method!=="POST")return reply(405,{state:"method_not_allowed"});
try{
const token=req.headers.get("authorization")||"";if(!/^Bearer [A-Za-z0-9._-]{20,12000}$/.test(token))return reply(401,{state:"unauthorized"});
const url=Deno.env.get("SUPABASE_URL"),key=Deno.env.get("SUPABASE_SERVICE_ROLE_KEY");if(!url||!key)return reply(503,{state:"unavailable"});
const userRes=await fetch(url+"/auth/v1/user",{headers:{apikey:key,Authorization:token},signal:AbortSignal.timeout(5000),redirect:"error"});
if(!userRes.ok)return reply(401,{state:"unauthorized"});
const user=await userRes.json();
if(user.app_metadata?.rn_analytics_access!==true)return reply(403,{state:"access_pending"});
// Independent, server-managed grant above is required; legacy roles are not trusted as sole authorization.
const rr=await fetch(url+"/rest/v1/renmcycf_roles?select=rol,activo&user_id=eq."+encodeURIComponent(user.id),{headers:{apikey:key,Authorization:"Bearer "+key},signal:AbortSignal.timeout(5000),redirect:"error"});
if(!rr.ok)return reply(503,{state:"unavailable"});const roles=await rr.json();if(!Array.isArray(roles)||!roles.some(x=>x.activo===true&&["superadmin","director"].includes(x.rol)))return reply(403,{state:"access_pending"});
const reader=req.body?.getReader();if(!reader)return reply(400,{state:"invalid_filter"});let size=0;const chunks:Uint8Array[]=[];while(true){const {done,value}=await reader.read();if(done)break;size+=value.length;if(size>512){await reader.cancel();return reply(413,{state:"invalid_filter"});}chunks.push(value);}const bytes=new Uint8Array(size);let pos=0;for(const c of chunks){bytes.set(c,pos);pos+=c.length;}
const b=JSON.parse(new TextDecoder().decode(bytes));const project=b.project??'renmcycf';if(!['renmcycf','relam'].includes(project)||![7,30,90].includes(b.days)||!["all","mobile","desktop","tablet"].includes(b.device))return reply(400,{state:"invalid_filter"});
const result=await fetch(url+"/rest/v1/rpc/rn_navigation_summary_scoped",{method:"POST",headers:{apikey:key,Authorization:"Bearer "+key,"Content-Type":"application/json"},body:JSON.stringify({p_project:project,p_days:b.days,p_device:b.device}),signal:AbortSignal.timeout(8000),redirect:"error"});
if(!result.ok)return reply(503,{state:"unavailable"});return reply(200,{state:"ready",data:await result.json()});
}catch{return reply(503,{state:"unavailable"});}
});