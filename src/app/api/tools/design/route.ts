import {GetSecretValueCommand, SecretsManagerClient} from "@aws-sdk/client-secrets-manager";
import {createClient} from "@/lib/supabase/server";
import {enforceRateLimit} from "@/lib/security/rate-limit";
import {propose} from "@/lib/modeler/propose.mjs";

import {proposeLayout} from "@/lib/modeler/layout.mjs";

const origins = new Set(["https://www.microcdlabs.com","https://microcdlabs.com"]);
const secrets = new SecretsManagerClient({});
const secretId = "microcdlabs/modeler/openai";
let cached: {key:string; expires:number} | undefined;

async function serverKey() {
  if (cached && cached.expires > Date.now()) return cached.key;
  const result = await secrets.send(new GetSecretValueCommand({SecretId:secretId}));
  if (!result.SecretString?.startsWith("sk-")) throw new Error("Missing Modeler key");
  cached = {key:result.SecretString, expires:Date.now()+300000};
  return cached.key;
}

async function route(request:Request) {
  const origin = request.headers.get("origin") || "";
  const headers = new Headers({"Cache-Control":"private, no-store",Vary:"Origin"});
  if (!origins.has(origin)) return new Response(null,{status:403,headers});
  headers.set("Access-Control-Allow-Origin",origin);
  headers.set("Access-Control-Allow-Credentials","true");
  if(request.method==="OPTIONS"){
    headers.set("Access-Control-Allow-Methods","GET, POST, OPTIONS");
    headers.set("Access-Control-Allow-Headers","Content-Type");
    return new Response(null,{status:204,headers});
  }
  const reply = (body:object,status=200)=>Response.json(body,{status,headers});
  try {
    const client = await createClient();
    const {data:{user}} = await client.auth.getUser();
    if(!user) return reply({error:"Sign in to use the Modeler design assistant."},401);
    if(request.method==="GET"){
      await serverKey();
      return reply({service:"microcd-modeler-ai",available:true});
    }
    if(request.headers.get("content-type")?.split(";")[0]!=="application/json") return reply({error:"JSON required."},415);
    if(Number(request.headers.get("content-length"))>64000) return reply({error:"Request is too large."},413);
    const body=await request.text();
    if(body.length>64000) return reply({error:"Request is too large."},413);
    let input; try {input=JSON.parse(body);} catch {return reply({error:"Invalid request."},400);}
    if(!input || typeof input!=="object") return reply({error:"Invalid request."},400);
    const limit=await enforceRateLimit(user.id,"modeler_design",20,3600);
    if(!limit.allowed) return reply({error:"Hourly design request limit reached."},429);
    const key=await serverKey();
    try {return reply(input.mode === "layout" ? await proposeLayout(input,key) : await propose(input,key));}
    catch(error){
      if(error instanceof Error && "status" in error && typeof error.status==="number")
        return reply({error:error.message},error.status);
      throw error;
    }
  } catch {return reply({error:"Design service is temporarily unavailable."},503);}
}
export const GET=route, POST=route, OPTIONS=route;
