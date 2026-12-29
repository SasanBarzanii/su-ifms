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
    useMemo:(fn:()=>unknown,deps:unknown[])=>{const i=h.index++;const prev=h.memo.get(i);if(prev&&same(prev.deps,deps))return prev.value;const value=fn();h.memo.set(i,{deps,value});return value;},
    useCallback:(fn:unknown,deps:unknown[])=>{const i=h.index++;const prev=h.memo.get(i);if(prev&&same(prev.deps,deps))return prev.value;h.memo.set(i,{deps,value:fn});return fn;},
    useEffect:(effect:()=>void|(()=>void),deps:unknown[])=>{
      const i=h.index++;const prev=h.effects.get(i);if(prev&&same(prev.deps,deps))return;
      h.pending.push(()=>{prev?.cleanup?.();h.effects.set(i,{deps,cleanup:effect()||undefined});});
    }};
});
const {rpc}=vi.hoisted(()=>({rpc:vi.fn()}));
vi.mock("@/src/lib/supabase-client",()=>({createClient:()=>({rpc})}));
import InstitutionalPolicySettingsPanel from "./institutional-policy-settings-panel";

type Props={children?:ReactNode;disabled?:boolean;value?:unknown;checked?:boolean;type?:string;role?:string;placeholder?:string;id?:string;maxLength?:number;kind?:string;page?:number;onPage?:(p:number)=>void;"aria-label"?:string;onClick?:()=>void;onChange?:(e:{target:{value:string;checked?:boolean}})=>void;onSubmit?:(e:{preventDefault:()=>void})=>void};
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
beforeEach(()=>{rpc.mockReset();h.values=[];h.effects.clear();h.memo.clear();h.pending=[];fetchMock=vi.fn();vi.useFakeTimers();vi.stubGlobal("window",globalThis);vi.stubGlobal("fetch",fetchMock);});
afterEach(()=>{h.effects.forEach(x=>x.cleanup?.());vi.useRealTimers();vi.unstubAllGlobals();});

describe("Institutional policy register and file freshness",()=>{
 const row={id:"draft",setting_key:"synthetic.option",category:"synthetic",label:"Synthetic policy",description:null,value_text:"text",value_type:"text",effective_from:"2026-12-01",effective_to:null,version:1,status:"draft",created_by:"author",created_at:"2026-12-01",approved_by:null,approved_at:null,approval_reference:null};
 const view=()=>draw(()=>InstitutionalPolicySettingsPanel({language:"EN",permissions:["policy_settings.manage","policy_settings.approve"]}));
 const named=(tree:ReactNode,name:string)=>nodes(tree,"button").find(x=>x.props.children===name)!;
 const text=(node:ReactNode):string=>Array.isArray(node)?node.map(text).join(""):isValidElement<Props>(node)?text(node.props.children):typeof node==="string"?node:"";
 const lookup=()=>nodes(view(),"input").find(x=>x.props.placeholder==="Approval reference")!;
 it("clears stale approvals during a failed refresh and recovers the register only after success",async()=>{
   rpc.mockResolvedValueOnce({data:[row],error:null});
   view();await tick();let tree=view();
   change(lookup(),"synthetic approval");
   const stale=named(view(),"Approve & activate");
   expect(stale.props.disabled).toBe(false);
   let resolve!: (r:unknown)=>void;rpc.mockReturnValueOnce(new Promise(r=>{resolve=r;}));
   named(view(),"Refresh").props.onClick!();tree=view();
   expect(named(tree,"Approve & activate")).toBeUndefined();stale.props.onClick!();expect(rpc).toHaveBeenCalledTimes(2);
   resolve({data:null,error:{code:"503",message:"unavailable"}});await tick();tree=view();
   expect(text(tree)).toContain("Unable to load the policy register.");expect(text(tree)).not.toContain("No settings have been configured.");
   rpc.mockResolvedValueOnce({data:[row],error:null});named(tree,"Refresh").props.onClick!();await tick();
   expect(named(view(),"Approve & activate").props.disabled).toBe(true);
   stale.props.onClick!();expect(rpc).toHaveBeenCalledTimes(3);
 });
 it("allows a newer paste to replace a pending file and never imports the superseded contents",async()=>{
   rpc.mockResolvedValueOnce({data:[],error:null});view();await tick();
   let resolve!: (v:string)=>void;
   const input=nodes(view(),"input").find(x=>x.props.id==="policy-import-file")!;
   const pending=(input.props.onChange as unknown as (e:unknown)=>Promise<void>)({currentTarget:{files:[{name:"old.json",text:()=>new Promise<string>(r=>{resolve=r;})}],value:"old"}});
   expect(named(view(),"Import as drafts").props.disabled).toBe(true);
   const area=nodes(view(),"textarea")[0];change(area,'[{"setting_key":"newest"}]');
   resolve('[{"setting_key":"old"}]');await pending;
   expect(nodes(view(),"textarea")[0].props.value).toBe('[{"setting_key":"newest"}]');
   rpc.mockResolvedValueOnce({data:[{}],error:null}).mockResolvedValueOnce({data:[],error:null});
   named(view(),"Import as drafts").props.onClick!();await tick();
   expect(rpc).toHaveBeenNthCalledWith(2,"policy_settings_import_drafts",{p_items:[{setting_key:"newest"}]});
 });
});
