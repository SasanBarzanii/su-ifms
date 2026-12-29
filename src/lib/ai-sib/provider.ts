import { UUID_REGEX } from "@/src/lib/journal-entry-validation";

export type AiProvider = { model:string;apiKey:string;endpoint:string;kind:"groq"|"self-hosted";profile:"free-cloud"|"university-hosted";dataMode?:"synthetic"|"live" };
export class AiProviderError extends Error {
  constructor(public code:"rate_limit"|"unavailable"|"invalid_response"){super(code);}
}

type RuntimeEnv=Readonly<Record<string,string|undefined>>;
export type AiDataMode="synthetic"|"live";
const validAllowlist=(env:RuntimeEnv)=>!!env.AI_SIB_ALLOWED_USER_IDS?.split(",").every(id=>UUID_REGEX.test(id.trim()));
/** A real installation is explicitly configured, not inferred from its host.
 * Development uses a bounded account allowlist; production uses RBAC. The
 * operator must affirm the configured model's authorized data processing
 * before confidential operational context may leave the application. */
export function aiRuntimeMode(env:RuntimeEnv=process.env):AiDataMode|null{
  if(env.AI_SIB_ENABLED!=="true"||!env.AI_SIB_ALLOWED_SUPABASE_URL||env.AI_SIB_ALLOWED_SUPABASE_URL!==env.NEXT_PUBLIC_SUPABASE_URL)return null;
  const deployment=env.AI_SIB_DEPLOYMENT_CLASS;
  if(deployment==="synthetic-development")
    return env.AI_SIB_SYNTHETIC_ONLY==="true"&&env.VERCEL_ENV!=="production"&&validAllowlist(env)?"synthetic":null;
  if(deployment==="live-development")
    return env.AI_SIB_SYNTHETIC_ONLY==="false"&&env.AI_SIB_LIVE_PROCESSING_AUTHORIZED==="true"&&env.VERCEL_ENV!=="production"&&validAllowlist(env)?"live":null;
  if(deployment==="production")
    return env.AI_SIB_SYNTHETIC_ONLY==="false"&&env.AI_SIB_LIVE_PROCESSING_AUTHORIZED==="true"&&(!env.VERCEL_ENV||env.VERCEL_ENV==="production")?"live":null;
  return null;
}
export function pilotProvider(env:RuntimeEnv=process.env):AiProvider|null {
  const dataMode=aiRuntimeMode(env);if(!dataMode)return null;
  const model=env.AI_SIB_MODEL;
  if(!model||!/^[-a-zA-Z0-9._/]{2,100}$/.test(model))return null;
  // Both hosting modes are explicitly configured, with no automatic paid fallback.
  if(env.AI_SIB_PROVIDER==="groq-free"&&env.AI_SIB_FREE_PLAN_CONFIRMED==="true"&&env.GROQ_API_KEY&&(env.AI_SIB_DEPLOYMENT_CLASS!=="production"||env.AI_SIB_CLOUD_DATA_CONTROLS_CONFIRMED==="true"))
    return {model,apiKey:env.GROQ_API_KEY,endpoint:"https://api.groq.com/openai/v1/chat/completions",kind:"groq",profile:"free-cloud",dataMode};
  if(env.AI_SIB_PROVIDER==="self-hosted"&&env.AI_SIB_SELF_HOSTED_CONFIRMED==="true"&&env.AI_SIB_SELF_HOSTED_API_KEY&&env.AI_SIB_SELF_HOSTED_ENDPOINT){
    // Operator-provisioned OpenAI-compatible university gateway only.
    // Never accept a URL from a question, policy or browser request.
    try {
      const endpoint=new URL(env.AI_SIB_SELF_HOSTED_ENDPOINT);
      const local=endpoint.protocol==="http:"&&["127.0.0.1","localhost","[::1]"].includes(endpoint.hostname)&&!env.VERCEL_ENV;
      if((endpoint.protocol!=="https:"&&!local)||endpoint.username||endpoint.password||endpoint.search||endpoint.hash||endpoint.pathname!=="/v1/chat/completions")return null;
      return {model,apiKey:env.AI_SIB_SELF_HOSTED_API_KEY,endpoint:endpoint.href,kind:"self-hosted",profile:"university-hosted",dataMode};
    }catch{return null;}
  }
  return null;
}
export function pilotAllowsUser(userId:string,env:Readonly<Record<string,string|undefined>>=process.env){
  if(!UUID_REGEX.test(userId)||!aiRuntimeMode(env))return false;
  if(env.AI_SIB_DEPLOYMENT_CLASS==="production")return true; // caller must also enforce ai_sib.use and module permissions
  return (env.AI_SIB_ALLOWED_USER_IDS??"").split(",").some(id=>id.trim().toLowerCase()===userId.toLowerCase()&&UUID_REGEX.test(id.trim()));
}

/** The ingress may rewrite a request's internal URL. An explicitly bound
 * installation origin is authoritative when configured; never trust an
 * arbitrary forwarded-host header or wildcard. */
export function aiOriginAllowed(request:Request,env:RuntimeEnv=process.env):boolean{
  try{
    const configured=env.AI_SIB_ALLOWED_APP_ORIGIN;
    const expected=new URL(configured||request.url);
    if(configured&&(configured!==expected.origin||(expected.protocol!=="https:"&&!(expected.protocol==="http:"&&["127.0.0.1","localhost","[::1]"].includes(expected.hostname)))))return false;
    return request.headers.get("origin")===expected.origin;
  }catch{return false;}
}

/** One bounded genuine model call; no paid reroute, no automatic retries,
 * no external tools and no raw error details returned to clients. */
export async function generateAiResponse(provider:AiProvider,system:string,user:string,fetcher:typeof fetch=fetch,options:{maxTokens?:number;reasoning?:"low"|"medium";timeoutMs?:number}={}):Promise<unknown>{
  if(system.length+user.length>16000)throw new AiProviderError("invalid_response");
  let response:Response;
  try{
    response=await fetcher(provider.endpoint,{
      method:"POST",redirect:"error",cache:"no-store",
      headers:{"Authorization":`Bearer ${provider.apiKey}`,"Content-Type":"application/json"},
      signal:AbortSignal.timeout(options.timeoutMs??45000),
      body:JSON.stringify({model:provider.model,messages:[{role:"system",content:system},{role:"user",content:user}],
        max_completion_tokens:options.maxTokens??2500,stream:false,response_format:{type:"json_object"},...(provider.kind==="groq"?{reasoning_effort:options.reasoning??"medium"}:{})})
    });
  }catch{throw new AiProviderError("unavailable");}
  if(!response.ok){
    void response.body?.cancel().catch(()=>undefined);
    throw new AiProviderError(response.status===429||response.status===402?"rate_limit":"unavailable");
  }
  try{
    if(Number(response.headers.get("content-length"))>100000||!response.body){void response.body?.cancel().catch(()=>undefined);throw Error();}
    const reader=response.body.getReader(),decoder=new TextDecoder("utf-8",{fatal:true});let bytes=0,text="";
    try{
      for(;;){
        const chunk=await reader.read();
        if(chunk.done)break;
        bytes+=chunk.value.byteLength;
        if(bytes>100000){void reader.cancel().catch(()=>undefined);throw Error();}
        text+=decoder.decode(chunk.value,{stream:true});
      }
      text+=decoder.decode();
    }finally{reader.releaseLock();}
    const result=JSON.parse(text), message=result?.choices?.[0]?.message;
    if(result?.choices?.[0]?.finish_reason!=="stop"||typeof message?.content!=="string"||message.content.length>18000)throw Error();
    return JSON.parse(message.content) as unknown;
  }catch{throw new AiProviderError("invalid_response");}
}
