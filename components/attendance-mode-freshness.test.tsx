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
import AttendanceOperatingModesPanel from "./attendance-operating-modes-panel";
import AttendanceRegisterNav from "./attendance-register-nav";

type Props={onPage?:(page:number)=>void;children?:ReactNode;disabled?:boolean;value?:unknown;checked?:boolean;type?:string;role?:string;placeholder?:string;maxLength?:number;kind?:string;page?:number;"aria-label"?:string;onClick?:()=>void;onChange?:(e:{target:{value:string;checked?:boolean}})=>void;onSubmit?:(e:{preventDefault:()=>void})=>void};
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
const tick=async()=>{await vi.advanceTimersByTimeAsync(230);for(let i=0;i<20;i++)await Promise.resolve();};
let fetchMock:ReturnType<typeof vi.fn>;
beforeEach(()=>{h.values=[];h.effects.clear();h.memo.clear();h.pending=[];fetchMock=vi.fn();vi.useFakeTimers();vi.stubGlobal("window",globalThis);vi.stubGlobal("fetch",fetchMock);});
afterEach(()=>{h.effects.forEach(x=>x.cleanup?.());vi.useRealTimers();vi.unstubAllGlobals();});

describe("Attendance operating mode register freshness",()=>{
 const row=(id:string)=>({id,assignment_scope:"university",organisational_unit_id:null,group_id:null,employee_id:null,operating_mode:"manual",effective_from:"2026-12-01",effective_to:null,change_reason:null,status:"pending"});
 const response=(id:string)=>Response.json({assignments:[row(id)],departments:[],groups:[],employees:[],has_more:true});
 const view=()=>draw(()=>AttendanceOperatingModesPanel({language:"EN",permissions:["attendance.view","hr.view","attendance.approve_modes"]}));
 const named=(tree:ReactNode,name:string)=>nodes(tree,"button").find(x=>x.props.children===name)!;
 const text=(node:ReactNode):string=>Array.isArray(node)?node.map(text).join(""):isValidElement<Props>(node)?text(node.props.children):typeof node==="string"?node:"";
 it("clears old page approvals during refresh and failure, ignores superseded results, and retries",async()=>{
   fetchMock.mockResolvedValueOnce(response("prior"));let tree=view();await tick();tree=view();
   const stale=named(tree,"Approve");expect(stale.props.disabled).toBe(false);
   let resolveOld!: (r:Response)=>void;
   fetchMock.mockReturnValueOnce(new Promise<Response>(resolve=>{resolveOld=resolve;}));
   nodes(tree,AttendanceRegisterNav)[0].props.onPage!(2);tree=view();await tick();
   expect(named(tree,"Approve")).toBeUndefined();stale.props.onClick!();expect(fetchMock).toHaveBeenCalledTimes(2);
   fetchMock.mockResolvedValueOnce(Response.json({error:"failed"},{status:503}));
   nodes(tree,AttendanceRegisterNav)[0].props.onPage!(1);view();await tick();tree=view();
   expect(named(tree,"Approve")).toBeUndefined();expect(nodes(tree,"div").some(x=>x.props.role==="alert")).toBe(true);
   resolveOld(response("stale"));await tick();expect(named(view(),"Approve")).toBeUndefined();
   fetchMock.mockResolvedValueOnce(response("fresh"));named(view(),"Refresh").props.onClick!();view();await tick();
   const approval=named(view(),"Approve");expect(approval.props.disabled).toBe(false);
   fetchMock.mockResolvedValueOnce(Response.json({success:true})).mockResolvedValueOnce(Response.json({assignments:[],departments:[],groups:[],employees:[],has_more:false}));
   approval.props.onClick!();view();await tick();view();await tick();
   const post=fetchMock.mock.calls.find(c=>c[1]?.method==="POST");
   expect(JSON.parse(post![1].body)).toEqual({assignment_id:"fresh",decision:"approved"});
   expect(text(view())).toContain("Decision recorded.");
 });
});
