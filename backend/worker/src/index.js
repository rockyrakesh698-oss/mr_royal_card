import { neon } from "@neondatabase/serverless";
const cors = env => ({
 "access-control-allow-origin": env.ALLOWED_ORIGIN || "https://rockyrakesh698-oss.github.io",
 "access-control-allow-methods": "GET,POST,OPTIONS",
 "access-control-allow-headers": "content-type,authorization",
 "vary": "Origin"
});
const reply = (env,data,status=200) => new Response(JSON.stringify(data),{
 status,headers:{...cors(env),"content-type":"application/json; charset=utf-8","cache-control":"no-store"}
});
const sqlFor = env => { if(!env.DATABASE_URL) throw new Error("DATABASE_URL secret is not configured"); return neon(env.DATABASE_URL); };
const readJson = async req => { try{return await req.json();}catch{return null;} };
const validPhone = value => typeof value==="string" && /^[6-9]\d{9}$/.test(value);
export default {
 async fetch(request,env) {
  if(request.method==="OPTIONS") return new Response(null,{status:204,headers:cors(env)});
  const url=new URL(request.url);
  try {
   if(url.pathname==="/health" && request.method==="GET") {
    const rows=await sqlFor(env)`select now() as database_time`;
    return reply(env,{ok:true,service:"royal-reward-card-api",database:"connected",time:rows[0].database_time});
   }
   if(url.pathname==="/api/public/shop" && request.method==="GET") {
    const token=url.searchParams.get("qr");
    if(!token) return reply(env,{error:"QR token required"},400);
    const sql=sqlFor(env);
    const rows=await sql`
     select s.id,s.name,s.slug,s.status,p.purchase_min_paise,p.stamps_required,p.reward_title,p.reward_description
     from shops s left join loyalty_programs p on p.shop_id=s.id
     where s.qr_token=${token}::uuid and s.status='active' and coalesce(p.active,false)=true limit 1
    `;
    if(!rows.length) return reply(env,{error:"Shop QR is not active"},404);
    return reply(env,{shop:rows[0]});
   }
   return reply(env,{error:"Not found"},404);
  } catch(error) {
   console.error("RRC API error",error?.message||error);
   return reply(env,{error:"Request could not be completed. Check Worker configuration."},500);
  }
 }
};
