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
    useCallback:(fn:unknown,deps:unknown[])=>{const i=h.index++;const prev=h.memo.get(i);if(prev&&same(prev.deps,deps))return prev.value;h.memo.set(i,{deps,value:fn});return fn;},
    useEffect:(effect:()=>void|(()=>void),deps:unknown[])=>{
      const i=h.index++;const prev=h.effects.get(i);if(prev&&same(prev.deps,deps))return;
      h.pending.push(()=>{prev?.cleanup?.();h.effects.set(i,{deps,cleanup:effect()||undefined});});
    }};
});
import AttendanceApprovedPicker from "./attendance-approved-picker";
import AttendanceCalculationPreviewPanel from "./attendance-calculation-preview-panel";
import WorkforceEmployeePicker from "./workforce-employee-picker";
import AttendanceSharedSchedulesPanel from "./attendance-shared-schedules-panel";
import AttendanceBiometricDevicesPanel from "./attendance-biometric-devices-panel";
import AttendanceFinancialPoliciesPanel from "./attendance-financial-policies-panel";
import AttendanceRegisterNav from "./attendance-register-nav";
import HrEmployeeSeparationPanel from "./hr-employee-separation-panel";
vi.mock("@/src/lib/use-dated-policy-options",()=>({useDatedPolicyOptions:()=>({options:{separation_types:[{value:"type"}],separation_reasons:[{value:"reason"}],employment_statuses:[{value:"status"}]},loading:false,unavailable:false,invalidate:()=>{}})}));

type Props={children?:ReactNode;disabled?:boolean;value?:unknown;checked?:boolean;type?:string;role?:string;placeholder?:string;kind?:string;page?:number;onPage?:(p:number)=>void;"aria-label"?:string;onClick?:()=>void;onChange?:(e:{target:{value:string;checked?:boolean}})=>void;onSubmit?:(e:{preventDefault:()=>void})=>void};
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

describe("Attendance context fencing",()=>{
  it("hides pending and failed approved-picker choices, resets paging on date/kind changes and ignores superseded reads",async()=>{
    let kind:"schedule"|"calendar"="schedule",date="2026-12-01";
    const onChange=vi.fn();
    const view=()=>draw(()=>AttendanceApprovedPicker({kind,language:"EN",value:"",onChange,date}));
    fetchMock.mockResolvedValueOnce(Response.json({rows:[{id:"A",name:"First"}],has_more:true}));
    expect(nodes(view(),"select")[0].props.disabled).toBe(true);
    await tick();
    let tree=view();
    expect(nodes(tree,"option").some(x=>x.props.children==="First")).toBe(true);
    const previous=nodes(tree,"button").find(x=>x.props.children==="Next")!;
    let resolve!: (res:Response)=>void;fetchMock.mockReturnValueOnce(new Promise<Response>(r=>resolve=r));
    previous.props.onClick!();tree=view();await tick();
    expect(nodes(tree,"select")[0].props.disabled).toBe(true);
    expect(String(fetchMock.mock.calls.at(-1)?.[0])).toContain("page=2");
    kind="calendar";date="2026-12-02";
    fetchMock.mockResolvedValueOnce(Response.json({error:"failed"},{status:503}));
    tree=view();await tick();
    expect(String(fetchMock.mock.calls.at(-1)?.[0])).toContain("page=1");
    tree=view();
    expect(nodes(tree,"p").some(x=>x.props.role==="alert")).toBe(true);
    expect(nodes(tree,"option").some(x=>x.props.children==="First")).toBe(false);
    resolve(Response.json({rows:[{id:"stale",name:"Stale"}],has_more:true}));await tick();
    expect(nodes(view(),"option").some(x=>x.props.children==="Stale")).toBe(false);
    fetchMock.mockResolvedValueOnce(Response.json({rows:[{id:"fresh",name:"Fresh"}]}));
    nodes(view(),"button").find(x=>x.props.children==="Retry loading choices")!.props.onClick!();view();await tick();
    tree=view();expect(nodes(tree,"select")[0].props.disabled).toBe(false);
    change(nodes(tree,"select")[0],"fresh");
    expect(onChange).toHaveBeenCalledWith("fresh",expect.objectContaining({id:"fresh"}));
  });
  it("clears biometric event selections and evidence confirmation on scope changes",async()=>{
    const view=()=>draw(()=>AttendanceCalculationPreviewPanel({language:"EN",permissions:["attendance.view","attendance.calculate","hr.view","attendance.confirm_evidence"]}));
    fetchMock.mockImplementation((url:string,init?:RequestInit)=>{
      if(init?.method==="POST")return Promise.resolve(Response.json({success:true}));
      if(url.includes("employee_id=")){
        const date=new URL("https://test.invalid"+url).searchParams.get("date");
        return Promise.resolve(Response.json({events:[{id:date,occurred_at:"2026-12-01T08:00:00Z",event_kind:"check_in",device_code:"SYNTHETIC"}]}));
      }
      return Promise.resolve(Response.json({runs:[],has_more:false}));
    });
    let tree=view();await tick();
    (nodes(tree,WorkforceEmployeePicker)[0].props.onChange as unknown as (id:string)=>void)("synthetic");
    tree=view();await tick();
    change(nodes(tree,"input").find(x=>x.props.type==="date")!,"2026-12-01");
    tree=view();change(nodes(tree,"select")[0],"biometric");tree=view();await tick();
    tree=view();
    const checks=()=>nodes(view(),"input").filter(x=>x.props.type==="checkbox");
    expect(checks()).toHaveLength(3);
    change(checks()[0],"",true);change(checks()[1],"",true);
    expect(checks()[1].props.checked).toBe(true);
    change(nodes(view(),"input").find(x=>x.props.type==="date")!,"2026-12-02");
    tree=view();
    expect(checks()).toHaveLength(2);
    expect(checks()[0].props.checked).toBe(false);
    expect(checks()[0].props.disabled).toBe(true);
    expect(nodes(tree,"button").find(x=>x.props.children==="Calculate")?.props.disabled).toBe(true);
    await tick();tree=view();
    expect(checks()[0].props.checked).toBe(false);
    expect(checks()[1].props.checked).toBe(false);
    nodes(tree,"form")[0].props.onSubmit!({preventDefault(){}});await tick();
    const post=fetchMock.mock.calls.find(([,init])=>init?.method==="POST");
    const body=JSON.parse(String(post?.[1]?.body));
    expect(body).toMatchObject({attendance_date:"2026-12-02",biometric_event_ids:[],evidence_complete:false});
  });
  it("retains failed shared group draft and prevents an old target/date preview from resurfacing",async()=>{
    const view=()=>draw(()=>AttendanceSharedSchedulesPanel({language:"EN",permissions:["attendance.view","hr.view","attendance.manage_assignments","attendance.approve_assignments"],employees:[],schedules:[]}));
    let postOk=false,resolvePreview!: (r:Response)=>void;
    fetchMock.mockImplementation((url:string,init?:RequestInit)=>{
      if(init?.method==="POST")return Promise.resolve(Response.json(postOk?{success:true}:{error:"failed"},{status:postOk?201:500}));
      if(url.includes("schedule-assignment-preview"))return new Promise<Response>(resolve=>{resolvePreview=resolve;});
      if(url.includes("schedule-groups"))return Promise.resolve(Response.json({groups:[],memberships:[],has_more:false}));
      return Promise.resolve(Response.json({assignments:[],has_more:false}));
    });
    let tree=view();await tick();
    const input=(placeholder:string)=>nodes(view(),"input").find(x=>x.props.placeholder===placeholder)!;
    change(input("Group code"),"TEST");change(input("Group name"),"Synthetic group");
    nodes(view(),"form")[0].props.onSubmit!({preventDefault(){}});await tick();
    expect(input("Group code").props.value).toBe("TEST");
    expect(input("Group name").props.value).toBe("Synthetic group");
    postOk=true;
    nodes(view(),"form")[0].props.onSubmit!({preventDefault(){}});await tick();
    expect(input("Group code").props.value).toBe("");
    expect(input("Group name").props.value).toBe("");
    const pickTarget=(id:string)=>{const picker=nodes(view(),AttendanceApprovedPicker).find(el=>el.props.kind==="department")!;(picker.props.onChange as unknown as (id:string)=>void)(id);};
    const changeDate=(date:string)=>{tree=view();const form=nodes(tree,"form")[2];const dateField=nodes(form,"input").find(x=>x.props["aria-label"]==="Effective from")!;change(dateField,date);};
    changeDate("2026-12-01");pickTarget("target-a");
    nodes(view(),"button").find(x=>x.props.children==="Preview affected employees")!.props.onClick!();view();
    changeDate("2026-12-02");pickTarget("target-b");view();
    resolvePreview(Response.json({preview:{count:1,employees:[{id:"stale",employee_number:"OLD",full_name:"Prior employee"}]}}));await tick();
    expect(nodes(view(),"li")).toHaveLength(0);
  });
  it("hides stale biometric rows and blocks captured decision handlers after page change or failed refresh",async()=>{
    const view=()=>draw(()=>AttendanceBiometricDevicesPanel({language:"KU",permissions:["attendance.view","hr.view","attendance.approve_devices"]}));
    fetchMock.mockResolvedValueOnce(Response.json({devices:[{id:"device",device_code:"SYNTHETIC",display_name:"Fixture",status:"pending"}],runs:[],runDevices:[],has_more:true}));
    view();await tick();
    let tree=view();
    const stale=nodes(tree,"button").find(x=>x.props.children==="پەسەند")!;
    expect(stale).toBeDefined();
    fetchMock.mockResolvedValueOnce(Response.json({error:"failed"},{status:500}));
    nodes(tree,AttendanceRegisterNav)[0].props.onPage!(2);tree=view();
    expect(nodes(tree,"td").some(x=>x.props.children==="SYNTHETIC")).toBe(false);
    stale.props.onClick!();await tick();tree=view();
    expect(fetchMock.mock.calls.some(([,init])=>init?.method==="POST")).toBe(false);
    expect(nodes(tree,"span").some(x=>x.props.role==="alert")).toBe(true);
    expect(nodes(tree,"td").some(x=>x.props.children==="SYNTHETIC")).toBe(false);
  });
  it("allows separation request for an employee selected through the paginated picker when the initial directory is empty",async()=>{
    const view=()=>draw(()=>HrEmployeeSeparationPanel({language:"EN",permissions:["hr.view","hr.view_separations","hr.manage_separations"]}));
    fetchMock.mockImplementation(()=>Promise.resolve(Response.json({separations:[],employees:[]})));
    view();await tick();
    let tree=view();
    nodes(tree,"button").find(x=>x.props.children==="New separation request")!.props.onClick!();tree=view();
    const form=()=>nodes(view(),"form")[0];
    const selected=nodes(form(),WorkforceEmployeePicker)[0];
    (selected.props.onChange as unknown as (id:string)=>void)("older-synthetic");
    const options=["type","reason","status"];
    options.forEach((value,index)=>change(nodes(form(),"select")[index],value));
    expect(nodes(form(),"button").find(x=>x.props.children==="Submit request")?.props.disabled).toBe(false);
  });

});

describe("Attendance financial register freshness",()=>{
  it("hides stale calculated impacts and rejects captured approvals when paging or refreshing fails",async()=>{
    const view=()=>draw(()=>AttendanceFinancialPoliciesPanel({language:"EN",permissions:["attendance.view","hr.view","attendance.approve_financial_impacts"]}));
    const page=(id:string,more:boolean)=>({values:[],valueLabels:[],employees:[],assignments:[],policies:[],impacts:[{id,employee_id:"synthetic",event_type:"lateness",impact_status:"calculated",proposed_amount:10,currency_code:"IQD",quantity:null,breakdown:{},decision:null}],otherEvents:[],currencies:[],impacts_more:more});
    let fail=false;
    let release!: (res:Response)=>void;
    const delayed=new Promise<Response>(r=>release=r);
    fetchMock.mockImplementation((url:string,init?:RequestInit)=>{
      if(init?.method==="POST")return Promise.resolve(Response.json({success:true}));
      if(url.includes("financial-impact-periods"))return Promise.resolve(Response.json({periods:[],employees:[],has_more:false}));
      if(url.includes("impacts_page=2")&&!fail)return delayed;
      if(fail)return Promise.resolve(Response.json({error:"network"},{status:503}));
      return Promise.resolve(Response.json(page("first",true)));
    });
    view();await tick();let tree=view();
    expect(nodes(tree,"td").some(x=>x.props.children==="Calculated")).toBe(true);
    expect(nodes(tree,"td").some(x=>x.props.children==="Financial impacts calculated.")).toBe(false);
    const oldApprove=nodes(tree,"button").find(x=>x.props.children==="Approve")!;
    const impactNav=nodes(tree,AttendanceRegisterNav).find(x=>x.props.page===1&&x.props.onPage)!;
    impactNav.props.onPage!(2);tree=view();
    expect(nodes(tree,"button").some(x=>x.props.children==="Approve")).toBe(false);
    oldApprove.props.onClick!();expect(fetchMock.mock.calls.some(([,init])=>init?.method==="POST")).toBe(false);
    release(Response.json(page("second",false)));await tick();
    tree=view();expect(nodes(tree,"button").some(x=>x.props.children==="Approve")).toBe(true);
    fail=true;
    nodes(tree,AttendanceRegisterNav).find(x=>x.props.page===2)!.props.onPage!(1);view();await tick();
    tree=view();expect(nodes(tree,"button").some(x=>x.props.children==="Approve")).toBe(false);
    expect(nodes(tree,"button").some(x=>x.props.children==="Refresh")).toBe(true);
    expect(nodes(tree,"td").some(x=>x.props.children==="No records.")).toBe(false);
    fail=false;nodes(tree,"button").find(x=>x.props.children==="Refresh")!.props.onClick!();view();await tick();
    expect(nodes(view(),"button").some(x=>x.props.children==="Approve")).toBe(true);
  });
});
