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
import AttendanceSchedulingPanel from "./attendance-scheduling-panel";
import WorkforceEmployeePicker from "./workforce-employee-picker";

type Props={children?:ReactNode;disabled?:boolean;value?:unknown;checked?:boolean;type?:string;role?:string;placeholder?:string;maxLength?:number;kind?:string;page?:number;onPage?:(p:number)=>void;"aria-label"?:string;onClick?:()=>void;onChange?:(e:{target:{value:string;checked?:boolean}})=>void;onSubmit?:(e:{preventDefault:()=>void})=>void};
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

describe("Manual attendance record context",()=>{
  it("clears employee-specific status and notes and blocks submission until the selected date policy succeeds",async()=>{
    let resolvePolicy!: (r:Response)=>void;
    let failedPolicy=true;
    fetchMock.mockImplementation((url:string,init?:RequestInit)=>{
      if(init?.method==="POST")return Promise.resolve(Response.json({success:true}));
      if(url.includes("policy-options?date=2026-12-02")&&failedPolicy)return new Promise<Response>(resolve=>{resolvePolicy=resolve;});
      if(url.includes("policy-options"))return Promise.resolve(Response.json({policyOptions:{manual_attendance_allowed:true,attendance_approval_required:true,attendance_statuses:[{value:"absent",label_en:"Absent",session_requirement:"forbidden"}]}}));
      if(url.includes("schedule-resolution"))return Promise.resolve(Response.json({resolution:{status:"unassigned"}}));
      return Promise.resolve(Response.json({records:[],employees:[],schedules:[],assignments:[]}));
    });
    const view=()=>draw(()=>AttendanceSchedulingPanel({language:"EN",permissions:["attendance.view","attendance.record","hr.view"]}));
    const named=(tree:ReactNode,name:string)=>nodes(tree,"button").find(x=>x.props.children===name)!;
    const date=(tree:ReactNode)=>nodes(tree,"input").find(x=>x.props.type==="date")!;
    const status=(tree:ReactNode)=>nodes(tree,"select")[0];
    const notes=(tree:ReactNode)=>nodes(tree,"input").find(x=>x.props.maxLength===2000)!;
    const employee=(tree:ReactNode,id:string)=>(nodes(tree,WorkforceEmployeePicker)[0].props.onChange as unknown as (id:string)=>void)(id);
    let tree=view();await tick();named(view(),"Attendance register").props.onClick!();
    tree=view();change(date(tree),"2026-12-01");tree=view();await tick();employee(view(),"employee-a");tree=view();await tick();tree=view();
    change(status(tree),"absent");change(notes(tree),"Prior employee private reason");
    tree=view();expect(named(tree,"Save attendance record").props.disabled).toBe(false);
    employee(tree,"employee-b");tree=view();await tick();tree=view();
    expect(status(tree).props.value).toBe("");expect(notes(tree).props.value).toBe("");expect(named(tree,"Save attendance record").props.disabled).toBe(true);
    change(status(tree),"absent");change(notes(tree),"Prior day private reason");tree=view();
    change(date(tree),"2026-12-02");tree=view();await tick();employee(view(),"employee-b");tree=view();await tick();tree=view();
    expect(status(tree).props.value).toBe("");expect(status(tree).props.disabled).toBe(true);expect(notes(tree).props.value).toBe("");
    expect(named(tree,"Save attendance record").props.disabled).toBe(true);
    await nodes(tree,"form")[0].props.onSubmit!({preventDefault:()=>{}});
    expect(fetchMock.mock.calls.some(c=>c[1]?.method==="POST")).toBe(false);
    resolvePolicy(Response.json({error:"failed"},{status:503}));await tick();tree=view();
    expect(status(tree).props.disabled).toBe(true);expect(named(tree,"Save attendance record").props.disabled).toBe(true);
    failedPolicy=false;const alert=nodes(tree,"div").find(x=>x.props.role==="alert")!;
    named(alert,"Refresh").props.onClick!();view();await tick();tree=view();
    expect(status(tree).props.disabled).toBe(false);change(status(tree),"absent");tree=view();
    expect(named(tree,"Save attendance record").props.disabled).toBe(false);
    await nodes(tree,"form")[0].props.onSubmit!({preventDefault:()=>{}});
    const write=fetchMock.mock.calls.find(c=>c[1]?.method==="POST");
    expect(JSON.parse(write![1].body)).toMatchObject({employee_id:"employee-b",attendance_date:"2026-12-02",attendance_status:"absent",notes:null});
  });
});
