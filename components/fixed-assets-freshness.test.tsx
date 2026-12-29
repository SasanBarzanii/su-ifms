import { isValidElement,type ReactElement,type ReactNode } from "react";
import { afterEach,beforeEach,describe,expect,it,vi } from "vitest";

const {h}=vi.hoisted(()=>({h:{values:[] as unknown[],effects:new Map<number,{deps:unknown[];cleanup?:()=>void}>(),memo:new Map<number,{deps:unknown[];value:unknown}>(),pending:[] as (()=>void)[],index:0,rendering:false,rerender:false}}));
vi.mock("react",async(original)=>{
  const actual=await original<typeof import("react")>();
  const same=(a:unknown[],b:unknown[])=>a.length===b.length&&a.every((v,i)=>Object.is(v,b[i]));
  return {...actual,useState:(initial:unknown)=>{
    const i=h.index++;if(!(i in h.values))h.values[i]=typeof initial==="function"?initial():initial;
    return [h.values[i],(next:unknown)=>{h.values[i]=typeof next==="function"?next(h.values[i]):next;if(h.rendering)h.rerender=true;}];
  },useRef:(initial:unknown)=>{const i=h.index++;if(!(i in h.values))h.values[i]={current:initial};return h.values[i];},
    useMemo:(fn:()=>unknown)=>{h.index++;return fn();},
    useCallback:(fn:unknown,deps:unknown[])=>{const i=h.index++;const prev=h.memo.get(i);if(prev&&same(prev.deps,deps))return prev.value;h.memo.set(i,{deps,value:fn});return fn;},
    useEffect:(effect:()=>void|(()=>void),deps:unknown[])=>{
      const i=h.index++;const prev=h.effects.get(i);if(prev&&same(prev.deps,deps))return;
      h.pending.push(()=>{prev?.cleanup?.();h.effects.set(i,{deps,cleanup:effect()||undefined});});
    }};
});
import FixedAssetsPanel from "./fixed-assets-panel";

type Props={children?:ReactNode;disabled?:boolean;value?:unknown;checked?:boolean;type?:string;role?:string;placeholder?:string;maxLength?:number;name?:string;kind?:string;page?:number;onPage?:(p:number)=>void;"aria-label"?:string;onClick?:()=>void;onChange?:(e:{target:{value:string;checked?:boolean}})=>void;onSubmit?:(e:{preventDefault:()=>void})=>void};
function nodes(node:ReactNode,type:unknown):ReactElement<Props>[] {
  if(Array.isArray(node))return node.flatMap(item=>nodes(item,type));
  if(!isValidElement<Props>(node))return [];
  return [...(node.type===type?[node]:[]),...nodes(node.props.children,type)];
}
function draw(render:()=>ReactNode){
  let view:ReactNode;
  do{h.index=0;h.pending=[];h.rendering=true;h.rerender=false;view=render();h.rendering=false;}while(h.rerender);
  h.pending.splice(0).forEach(run=>run());return view;
}
const change=(el:ReactElement<Props>,value:string,checked?:boolean)=>el.props.onChange!({target:{value,checked}});
const tick=async()=>{await vi.advanceTimersByTimeAsync(230);for(let i=0;i<20;i++)await Promise.resolve();};
let fetchMock:ReturnType<typeof vi.fn>;
beforeEach(()=>{h.values=[];h.effects.clear();h.memo.clear();h.pending=[];fetchMock=vi.fn();vi.useFakeTimers();vi.stubGlobal("window",globalThis);vi.stubGlobal("fetch",fetchMock);});
afterEach(()=>{h.effects.forEach(x=>x.cleanup?.());vi.useRealTimers();vi.unstubAllGlobals();});

describe("Fixed asset detail freshness",()=>{
 const fixture={id:"asset",asset_tag:"SYNTHETIC",asset_name:"Asset",category:"test",description:null,serial_number:null,acquisition_date:"2026-01-01",location:null,custodian_name:"none",currency_code:"IQD",acquisition_cost:"1",monthly_depreciation:"0.00",accumulated_depreciation:"0.00",net_book_value:"1",status:"active"};
 const named=(tree:ReactNode,name:string)=>nodes(tree,"button").find(x=>x.props.children===name)!;
 const text=(node:ReactNode):string=>Array.isArray(node)?node.map(text).join(""):isValidElement<Props>(node)?text(node.props.children):typeof node==="string"?node:"";
 function registerResponse(url:string){const date=new URL("https://test.invalid"+url).searchParams.get("as_of_date");return Response.json({as_of_date:date,assets:[fixture],pagination:{page:1,page_size:50,total:1}});}
 it("reopens audit history with a fresh request, distinguishes loading/error/empty, retries and ignores a superseded result",async()=>{
   const view=()=>draw(()=>FixedAssetsPanel({language:"EN",canView:true,canCreate:false,canEdit:false,canDispose:false,canViewAudit:true}));
   let auditCount=0,resolveOld!: (r:Response)=>void;
   fetchMock.mockImplementation((url:string)=>{
     if(!url.includes("audit-history"))return Promise.resolve(registerResponse(url));
     auditCount++;
     if(auditCount===1)return Promise.resolve(Response.json({audit_history:[{created_at:"2026-01-01T00:00:00Z",action:"OLD",description:"Old evidence"}]}));
     if(auditCount===2)return new Promise<Response>(resolve=>{resolveOld=resolve;});
     if(auditCount===3)return Promise.resolve(Response.json({error:"failed"},{status:503}));
     return Promise.resolve(Response.json({audit_history:[]}));
   });
   view();await tick();named(view(),"View audit history").props.onClick!();await tick();
   expect(text(view())).toContain("Old evidence");
   named(view(),"Hide audit history").props.onClick!();named(view(),"View audit history").props.onClick!();
   expect(text(view())).not.toContain("Old evidence");expect(text(view())).toContain("Loading audit history");
   named(view(),"Hide audit history").props.onClick!();named(view(),"View audit history").props.onClick!();await tick();
   expect(text(view())).toContain("Unable to load audit history.");expect(text(view())).not.toContain("No audit history is available.");
   resolveOld(Response.json({audit_history:[{created_at:"2026-01-01T00:00:00Z",action:"STALE",description:" stale evidence"}]}));await tick();
   expect(text(view())).not.toContain("stale evidence");
   const error=nodes(view(),"p").find(p=>p.props.role==="alert")!;
   named(error,"Refresh").props.onClick!();await tick();
   expect(text(view())).toContain("No audit history is available.");expect(auditCount).toBe(4);
 });
 it("shows policy fetch failure rather than missing configuration and permits retry",async()=>{
   const view=()=>draw(()=>FixedAssetsPanel({language:"EN",canView:true,canCreate:true,canEdit:false,canDispose:false,canViewAudit:false}));
   let policyCount=0;
   fetchMock.mockImplementation((url:string)=>{
     if(!url.includes("policy-options"))return Promise.resolve(registerResponse(url));
     policyCount++;
     if(policyCount===1)return Promise.resolve(Response.json({error:"failed"},{status:503}));
     if(policyCount===2)return Promise.resolve(Response.json({policyOptions:{}}));
     return Promise.resolve(Response.json({policyOptions:{categories:[{value:"test"}],currencies:[{value:"IQD"}],useful_life_months:[12]}}));
   });
   view();await tick();let tree=view();
   expect(text(tree)).toContain("Unable to load approved asset policy.");expect(text(tree)).not.toContain("An approved asset policy is not configured");
   expect(named(tree,"Register asset").props.disabled).toBe(true);
   const error=nodes(tree,"p").find(p=>p.props.role==="alert")!;
   named(error,"Refresh").props.onClick!();view();await tick();tree=view();
   expect(text(tree)).toContain("An approved asset policy is not configured");expect(text(tree)).not.toContain("Unable to load approved asset policy.");
   const date=nodes(tree,"input").filter(x=>x.props.type==="date")[1];change(date,"2026-01-01");view();await tick();tree=view();
   expect(text(tree)).not.toContain("An approved asset policy is not configured");expect(named(tree,"Register asset").props.disabled).toBe(false);
 });
});
