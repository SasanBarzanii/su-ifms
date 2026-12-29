import { isValidElement,type ReactElement,type ReactNode } from "react";
import { afterEach,beforeEach,describe,expect,it,vi } from "vitest";

const {h} = vi.hoisted(()=>({h:{states:[] as unknown[],effects:new Map<number,{deps:unknown[]|undefined;cleanup?:()=>void}>(),pending:[] as (()=>void)[],index:0}}));
vi.mock("react",async(original)=>{
  const actual=await original<typeof import("react")>();
  return {...actual,
    useState:(initial:unknown)=>{
      const i=h.index++;if(!(i in h.states))h.states[i]=typeof initial==="function"?initial():initial;
      return [h.states[i],(next:unknown)=>{h.states[i]=typeof next==="function"?next(h.states[i]):next;}];
    },
    useRef:(initial:unknown)=>{const i=h.index++;if(!(i in h.states))h.states[i]={current:initial};return h.states[i];},
    useEffect:(effect:()=>void|(()=>void),deps?:unknown[])=>{
      const i=h.index++;const prev=h.effects.get(i);
      if(prev&&deps&&prev.deps&&deps.length===prev.deps.length&&deps.every((item,j)=>Object.is(item,prev.deps![j])))return;
      h.pending.push(()=>{prev?.cleanup?.();h.effects.set(i,{deps,cleanup:effect()||undefined});});
    }
  };
});
import FinancialRegisterPanel from "./financial-register-panel";
type Props={children?:ReactNode;type?:string;disabled?:boolean;value?:unknown;role?:string;onClick?:()=>void;onChange?:(e:{target:{value:string}})=>void;onSubmit?:(e:{preventDefault:()=>void})=>void};
function nodes(node:ReactNode,type:string):ReactElement<Props>[] {
  if(Array.isArray(node))return node.flatMap(item=>nodes(item,type));
  if(!isValidElement<Props>(node))return [];
  return [...(node.type===type?[node]:[]),...nodes(node.props.children,type)];
}
const render=(language:string,permissions:string[])=>{h.index=0;const view=FinancialRegisterPanel({language,permissions});h.pending.splice(0).forEach(run=>run());return view;};
const payroll=["reports.view","reports.view_payroll","payroll.view","reports.export_payroll","payroll.export"];
const choose=(el:ReactElement<Props>,value:string)=>el.props.onChange!({target:{value}});
const flush=async()=>{for(let i=0;i<30;i++)await Promise.resolve();};
let fetchMock:ReturnType<typeof vi.fn>;
beforeEach(()=>{h.states=[];h.index=0;h.effects.clear();h.pending=[];fetchMock=vi.fn();vi.stubGlobal("fetch",fetchMock);});
afterEach(()=>{for(const effect of h.effects.values())effect.cleanup?.();vi.unstubAllGlobals();});
describe("Payroll financial register unit recovery",()=>{
  it.each(["EN","KU","AR"])("distinguishes failed, empty and loading units and retries safely (%s)",async language=>{
    const view=()=>render(language,payroll);
    fetchMock.mockResolvedValueOnce(Response.json({error:"Unavailable"},{status:503}));
    expect(nodes(view(),"select")[1].props.disabled).toBe(true);
    await flush();
    let tree=view();
    expect(nodes(tree,"p").some(p=>p.props.role==="alert")).toBe(true);
    expect(nodes(tree,"select")[1].props.disabled).toBe(true);
    expect(nodes(tree,"button").at(-1)?.props.disabled).toBe(true);
    const retry=()=>nodes(view(),"button")[0].props.onClick!();
    fetchMock.mockResolvedValueOnce(Response.json({units:[{id:"x",name:"No read",can_read:false}]}));
    retry();
    expect(nodes(view(),"p").some(p=>p.props.role==="status")).toBe(true);
    await flush();
    tree=view();
    expect(nodes(tree,"p").some(p=>p.props.role==="alert")).toBe(false);
    expect(nodes(tree,"select")[1].props.disabled).toBe(true);
    expect(nodes(tree,"button").at(-1)?.props.disabled).toBe(true);
    fetchMock.mockResolvedValueOnce(Response.json({units:[{id:"valid",name:"Synthetic unit",can_read:true},{id:"hidden",name:"No read",can_read:false}]}));
    retry();view();await flush();
    tree=view();
    expect(nodes(tree,"select")[1].props.disabled).toBe(false);
    expect(nodes(tree,"option").some(p=>p.props.children==="No read")).toBe(false);
    choose(nodes(tree,"select")[1],"valid");
    expect(nodes(view(),"button").at(-1)?.props.disabled).toBe(false);
  });
  it("blocks report loads with missing unit and ignores stale unit responses on domain changes",async()=>{
    const permissions=[...payroll,"reports.view_budget","budget.view"];
    const view=()=>render("EN",permissions);
    let resolve!: (r:Response)=>void;
    fetchMock.mockReturnValueOnce(new Promise<Response>(r=>resolve=r));
    choose(nodes(view(),"select")[0],"38");
    const tree=view();
    expect(nodes(tree,"select")[1].props.disabled).toBe(true);
    nodes(tree,"form")[0].props.onSubmit!({preventDefault(){}});
    expect(fetchMock).toHaveBeenCalledTimes(1);
    choose(nodes(tree,"select")[0],"34");view();
    fetchMock.mockResolvedValueOnce(Response.json({units:[{id:"fresh",name:"Fresh",can_read:true}]}));
    choose(nodes(view(),"select")[0],"38");view();await flush();
    resolve(Response.json({units:[{id:"stale",name:"Stale",can_read:true}]}));await flush();
    expect(nodes(view(),"option").some(p=>p.props.children==="Fresh")).toBe(true);
    expect(nodes(view(),"option").some(p=>p.props.children==="Stale")).toBe(false);
  });
  it.each([[2,2000],[4,100]])("shows the actual export limit for report %i",async (number,limit)=>{
    const view=()=>render("EN",["reports.view","reports.view_accounting","accounting.view","reports.export_accounting"]);
    choose(nodes(view(),"select")[0],String(number));
    for(const input of nodes(view(),"input").filter(el=>el.props.type==="date")) {
      if(input.props.onChange)choose(input,"2026-12-23");
    }
    fetchMock.mockResolvedValueOnce(Response.json({rows:[],count:limit+1}));
    nodes(view(),"form")[0].props.onSubmit!({preventDefault(){}});await flush();
    expect(nodes(view(),"p").some(p=>p.props.children===`Select a date range with no more than ${limit} records to export the full result.`)).toBe(true);
    expect(nodes(view(),"a")).toHaveLength(0);
  });
});
