// @vitest-environment node
import {isValidElement,type ReactElement,type ReactNode} from "react";
import {afterEach,beforeEach,describe,expect,it,vi} from "vitest";
import StudentFinancePanel from "./student-finance-panel";

// Minimal deterministic hook renderer: preserve hook state, rerender on
// demand, and flush effects with controlled timers/network responses. This
// tests real component actions without requiring an external browser/DOM.
const hooks=vi.hoisted(()=>{
 type Slot={value:unknown;deps?:readonly unknown[];cleanup?:()=>void};
 const slots:Slot[]=[];
 let cursor=0;
 let effects:(()=>void)[]=[];
 function slot(initial:()=>unknown){
  const i=cursor++;
  return slots[i]??(slots[i]={value:initial()});
 }
 return {
  renderStart(){cursor=0;effects=[];},
  renderCommit(){for(const run of effects)run();effects=[];},
  reset(){for(const entry of slots)entry.cleanup?.();slots.length=0;cursor=0;effects=[];},
  useState<T>(initial:T|(()=>T)){
   const entry=slot(()=>typeof initial==="function"?(initial as ()=>T)():initial);
   return [entry.value as T,(update:T|((old:T)=>T))=>{entry.value=typeof update==="function"?(update as (old:T)=>T)(entry.value as T):update;}] as const;
  },
  useReducer<T,A>(reducer:(s:T,a:A)=>T,initial:T){
   const entry=slot(()=>initial);
   return [entry.value as T,(action:A)=>{entry.value=reducer(entry.value as T,action);}] as const;
  },
  useRef<T>(initial:T){return slot(()=>({current:initial})).value as {current:T};},
  useEffect(effect:()=>void|(()=>void),deps:readonly unknown[]){
   const entry=slot(()=>undefined);
   if(!entry.deps||entry.deps.length!==deps.length||entry.deps.some((v,i)=>!Object.is(v,deps[i]))){
    effects.push(()=>{entry.cleanup?.();entry.deps=deps;const cleanup=effect();entry.cleanup=typeof cleanup==="function"?cleanup:undefined;});
   }
  },
 };
});
vi.mock("react",async importOriginal=>({...await importOriginal<typeof import("react")>(),...hooks}));
vi.mock("./use-student-academic-options",()=>({
 academicOptionLabel:()=> "Synthetic choice",
 useStudentAcademicOptions:()=>({study_levels:[{value:"level"}],study_modes:[{value:"mode"}],placeholder:"Select",guidance:""}),
}));

type Props=Record<string,unknown>;
type Element=ReactElement<Props>;
const permissions={language:"EN",canView:true,canCreate:false,canEdit:true,canArchive:true,canManageEnrollments:true,canViewAudit:true};
const student=(id:string,number:string)=>({id,student_number:number,full_name:"Synthetic "+number,full_name_ku:null,full_name_ar:null,email:null,phone:null,admission_date:"2026-01-01",archived_at:null,student_enrollments:[]});
const alpha=student("synthetic-alpha","ALPHA"),beta=student("synthetic-beta","BETA");
function success(records:ReturnType<typeof student>[],count=records.length){return new Response(JSON.stringify({success:true,students:records,count,page:1}),{status:200});}
function failed(){return new Response(JSON.stringify({error:"Unable to retrieve student records."}),{status:500});}
function deferred<T>(){let resolve!:(value:T)=>void;const promise=new Promise<T>(r=>{resolve=r;});return {promise,resolve};}
function render():ReactNode{
 hooks.renderStart();
 const element=StudentFinancePanel(permissions) as ReactElement<typeof permissions>;
 const component=element.type as (p:typeof permissions)=>ReactNode;
 const tree=component(element.props);
 hooks.renderCommit();
 return tree;
}
function nodes(tree:ReactNode):Element[]{
 if(Array.isArray(tree))return tree.flatMap(nodes);
 if(!isValidElement<Props>(tree))return [];
 return [tree,...nodes(tree.props.children as ReactNode)];
}
function copy(tree:ReactNode):string{
 if(typeof tree==="string"||typeof tree==="number")return String(tree);
 if(Array.isArray(tree))return tree.map(copy).join("");
 if(isValidElement<Props>(tree))return copy(tree.props.children as ReactNode);
 return "";
}
const buttons=(tree:ReactNode,name:string)=>nodes(tree).filter(node=>node.type==="button"&&copy(node.props.children as ReactNode)===name);
function button(tree:ReactNode,name:string):Element{
 const found=buttons(tree,name);expect(found.length).toBe(1);return found[0];
}
function click(element:Element){(element.props.onClick as ()=>void)();}
function search(tree:ReactNode,value:string){
 const label=nodes(tree).find(node=>node.type==="label"&&copy(node.props.children as ReactNode)==="Search student number or name")!;
 const input=nodes(label).find(node=>node.type==="input")!;
 (input.props.onChange as (e:{target:{value:string}})=>void)({target:{value}});
}
function submit(tree:ReactNode,label:string){
 const form=nodes(tree).find(node=>node.type==="form"&&buttons(node,label).length===1)!;
 return form.props.onSubmit as (e:{preventDefault:()=>void})=>Promise<void>;
}
const event={preventDefault:()=>{}};
async function settle(){
 await vi.advanceTimersByTimeAsync(180);
 // Await the fetch/json promise chain before committing a fresh render.
 for(let i=0;i<12;i++)await Promise.resolve();
 return render();
}

describe("Student Finance register interactions",()=>{
 const mockFetch=vi.fn<typeof fetch>();
 beforeEach(()=>{
  hooks.reset();mockFetch.mockReset();vi.useFakeTimers();
  vi.stubGlobal("fetch",mockFetch);vi.stubGlobal("window",{setTimeout,clearTimeout});
 });
 afterEach(()=>{hooks.reset();vi.useRealTimers();vi.unstubAllGlobals();});

 it("invalidates captured edit/archive actions at filter change, shows failed state, and permits actions after retry",async()=>{
  mockFetch.mockResolvedValueOnce(success([alpha],51)).mockResolvedValueOnce(failed()).mockResolvedValueOnce(success([beta]));
  let tree=render();tree=await settle();
  click(button(tree,"Edit student"));tree=render();
  const staleSubmit=submit(tree,"Update student");
  click(button(tree,"Archive"));tree=render();
  const staleArchive=button(tree,"Confirm archive");
  search(tree,"missing");
  // The old handlers still exist in this synthetic previous render, but the
  // current revision has already advanced synchronously.
  await staleSubmit(event);click(staleArchive);
  tree=render();
  expect(copy(tree)).not.toContain("ALPHA");
  expect(buttons(tree,"Edit student")).toHaveLength(0);
  expect(buttons(tree,"Confirm archive")).toHaveLength(0);
  expect(buttons(tree,"Update student")).toHaveLength(0);
  tree=await settle();
  expect(copy(tree)).toContain("Unable to retrieve student records.");
  expect(copy(tree)).not.toContain("ALPHA");
  expect(buttons(tree,"Archive")).toHaveLength(0);
  expect(mockFetch).toHaveBeenCalledTimes(2);
  click(button(tree,"Retry student register"));tree=render();tree=await settle();
  expect(copy(tree)).toContain("BETA");
  expect(buttons(tree,"Edit student")).toHaveLength(1);
  expect(buttons(tree,"Archive")).toHaveLength(1);
  expect(String(mockFetch.mock.calls[2][0])).toContain("q=missing");
 });

 it("does not let a late search response restore the previous record",async()=>{
  const old=deferred<Response>();
  mockFetch.mockResolvedValueOnce(success([alpha])).mockReturnValueOnce(old.promise).mockResolvedValueOnce(success([beta]));
  let tree=render();tree=await settle();
  search(tree,"old");tree=render();tree=await settle();
  expect(copy(tree)).not.toContain("ALPHA");
  search(tree,"new");tree=render();tree=await settle();
  expect(copy(tree)).toContain("BETA");
  old.resolve(success([alpha]));
  tree=await settle();
  expect(copy(tree)).toContain("BETA");
  expect(copy(tree)).not.toContain("ALPHA");
 });

 it("refreshes the active search after an older edit completes without starting the old filter again",async()=>{
  const write=deferred<Response>();
  mockFetch.mockResolvedValueOnce(success([alpha])).mockReturnValueOnce(write.promise).mockResolvedValueOnce(success([beta])).mockResolvedValueOnce(success([beta]));
  let tree=render();tree=await settle();
  click(button(tree,"Edit student"));tree=render();
  const saved=submit(tree,"Update student")(event);tree=render();
  expect(mockFetch.mock.calls[1][0]).toBe("/api/student-finance/students/synthetic-alpha");
  expect(mockFetch.mock.calls[1][1]?.method).toBe("PATCH");
  search(tree,"BETA");tree=render();tree=await settle();
  expect(copy(tree)).toContain("BETA");
  write.resolve(new Response(JSON.stringify({success:true}),{status:200}));
  await saved;tree=render();tree=await settle();
  expect(copy(tree)).toContain("BETA");
  expect(copy(tree)).toContain("Student details updated.");
  expect(copy(tree)).not.toContain("ALPHA");
  expect(String(mockFetch.mock.calls[3][0])).toContain("q=BETA");
 });
});
