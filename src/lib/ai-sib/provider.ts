import { UUID_REGEX } from "@/src/lib/journal-entry-validation";

export type AiProvider = { model:string;apiKey:string;endpoint:string;kind:"groq"|"self-hosted";profile:"free-cloud"|"university-hosted" };
export class AiProviderError extends Error {
  constructor(public code:"rate_limit"|"unavailable"|"invalid_response"){super(code);}
}

/** Never enable an inference backend by default. Exact database and owner allowlist
 * keep the experimental, externally processed feature away from production. */
export function pilotProvider(env:Readonly<Record<string,string|undefined>>=process.env):AiProvider|null {
  if(env.AI_SIB_ENABLED!=="true"||env.AI_SIB_SYNTHETIC_ONLY!=="true"||env.AI_SIB_DEPLOYMENT_CLASS!=="synthetic-development"||
     env.VERCEL_ENV==="production"||
     !env.AI_SIB_ALLOWED_SUPABASE_URL||env.AI_SIB_ALLOWED_SUPABASE_URL!==env.NEXT_PUBLIC_SUPABASE_URL||
     !env.AI_SIB_ALLOWED_USER_IDS?.split(",").every(id=>UUID_REGEX.test(id.trim())))return null;
  const model=env.AI_SIB_MODEL;
  if(!model||!/^[-a-zA-Z0-9._/]{2,100}$/.test(model))return null;
  // Both hosting modes are explicitly configured, with no automatic paid fallback.
  if(env.AI_SIB_PROVIDER==="groq-free"&&env.AI_SIB_FREE_PLAN_CONFIRMED==="true"&&env.GROQ_API_KEY)
    return {model,apiKey:env.GROQ_API_KEY,endpoint:"https://api.groq.com/openai/v1/chat/completions",kind:"groq",profile:"free-cloud"};
  if(env.AI_SIB_PROVIDER==="self-hosted"&&env.AI_SIB_SELF_HOSTED_CONFIRMED==="true"&&env.AI_SIB_SELF_HOSTED_API_KEY&&env.AI_SIB_SELF_HOSTED_ENDPOINT){
    // Operator-provisioned OpenAI-compatible university gateway only.
    // Never accept a URL from a question, policy or browser request.
    try {
      const endpoint=new URL(env.AI_SIB_SELF_HOSTED_ENDPOINT);
      const local=endpoint.protocol==="http:"&&["127.0.0.1","localhost","[::1]"].includes(endpoint.hostname)&&!env.VERCEL_ENV;
      if((endpoint.protocol!=="https:"&&!local)||endpoint.username||endpoint.password||endpoint.search||endpoint.hash||endpoint.pathname!=="/v1/chat/completions")return null;
      return {model,apiKey:env.AI_SIB_SELF_HOSTED_API_KEY,endpoint:endpoint.href,kind:"self-hosted",profile:"university-hosted"};
    }catch{return null;}
  }
  return null;
}
export function pilotAllowsUser(userId:string,env:Readonly<Record<string,string|undefined>>=process.env){
  return (env.AI_SIB_ALLOWED_USER_IDS??"").split(",").some(id=>id.trim().toLowerCase()===userId.toLowerCase()&&UUID_REGEX.test(id.trim()));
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
  if(response.status===429||response.status===402)throw new AiProviderError("rate_limit");
  if(!response.ok)throw new AiProviderError("unavailable");
  try{
    if(Number(response.headers.get("content-length"))>100000)throw Error();
    const text=await response.text();if(text.length>100000)throw Error();
    const result=JSON.parse(text), message=result?.choices?.[0]?.message;
    if(result?.choices?.[0]?.finish_reason!=="stop"||typeof message?.content!=="string"||message.content.length>18000)throw Error();
    return JSON.parse(message.content) as unknown;
  }catch{throw new AiProviderError("invalid_response");}
}
