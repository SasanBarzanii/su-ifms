// Browser transport helpers. Treat network and malformed-response failures as
// localized recovery states, not as disabled AI or raw browser error text.
import { AI_MODULES, type AiModuleId } from "./catalog";
import { readCapacity,type AiCapacity } from "./contract";
import { aiCopy } from "./copy";

export type AiSibStatus={enabled:true;actorId:string;model:string;capacity:AiCapacity;modules:AiModuleId[];dataMode?:"synthetic"|"live"};
export type AiAvailability={status:"ready";data:AiSibStatus}|{status:"disabled"|"unavailable"};
export type AiErrorCode=keyof typeof aiCopy.EN.errors;
const errorCode=(value:unknown):AiErrorCode=>typeof value==="string"&&Object.hasOwn(aiCopy.EN.errors,value)?value as AiErrorCode:"unavailable";
const isObject=(value:unknown):value is Record<string,unknown>=>!!value&&typeof value==="object"&&!Array.isArray(value);

export async function fetchAiAvailability(actorId:string,signal?:AbortSignal,fetcher:typeof fetch=fetch):Promise<AiAvailability>{
 try{
  const response=await fetcher("/api/ai-sib",{cache:"no-store",signal});
  if(!response.ok)return {status:"unavailable"};
  const data:unknown=await response.json();
  if(!isObject(data))return {status:"unavailable"};
  if(data.enabled===false)return {status:"disabled"};
  const capacity=readCapacity(data.capacity);
  const supplied=data.modules;
  const modules=Array.isArray(supplied)?AI_MODULES.filter(m=>supplied.includes(m.id)).map(m=>m.id):null;
  if(data.enabled!==true||data.actorId!==actorId||typeof data.model!=="string"||!capacity||!modules||
     (data.dataMode!==undefined&&data.dataMode!=="synthetic"&&data.dataMode!=="live"))return {status:"unavailable"};
  if(!modules.length)return {status:"disabled"};
  return {status:"ready",data:{enabled:true,actorId,model:data.model,capacity,modules,dataMode:data.dataMode}};
 }catch{return {status:"unavailable"};}
}

export class AiClientError extends Error {
 constructor(public code:AiErrorCode){super(code);this.name="AiClientError";}
}
export function aiClientErrorCode(error:unknown):AiErrorCode{
 return error instanceof AiClientError?error.code:"unavailable";
}

export async function requestAiAnswer(body:unknown,signal?:AbortSignal,fetcher:typeof fetch=fetch):Promise<Record<string,unknown>>{
 try{
  const response=await fetcher("/api/ai-sib",{method:"POST",headers:{"Content-Type":"application/json"},cache:"no-store",signal,body:JSON.stringify(body)});
  const data:unknown=await response.json();
  if(!response.ok)throw new AiClientError(errorCode(isObject(data)?data.error:undefined));
  if(!isObject(data))throw new AiClientError("invalid_response");
  return data;
 }catch(error){
  throw new AiClientError(aiClientErrorCode(error));
 }
}
