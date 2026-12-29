import { isValidElement,type ReactElement,type ReactNode } from "react";
import { afterEach,beforeEach,describe,expect,it,vi } from "vitest";
const {hooks}=vi.hoisted(()=>({hooks:{values:[] as unknown[],index:0}}));
vi.mock("react",async(original)=>{
  const actual=await original<typeof import("react")>();
  return {...actual,useState:(initial:unknown)=>{
    const i=hooks.index++;if(!(i in hooks.values))hooks.values[i]=typeof initial==="function"?initial():initial;
    return [hooks.values[i],(next:unknown)=>{hooks.values[i]=typeof next==="function"?next(hooks.values[i]):next;}];
  },useRef:(initial:unknown)=>{
    const i=hooks.index++;if(!(i in hooks.values))hooks.values[i]={current:initial};return hooks.values[i];
  }};
});
import PurchaseOrderWorkflowPanel from "./purchase-order-workflow-panel";
type Props={children?:ReactNode;name?:string;value?:string;disabled?:boolean;role?:string;onChange?:(e:{target:{value:string}})=>void;onClick?:()=>void;onSubmit?:(e:unknown)=>void};
function nodes(node:ReactNode,type:unknown):ReactElement<Props>[] {
  if(Array.isArray(node))return node.flatMap(item=>nodes(item,type));
  if(!isValidElement<Props>(node))return [];
  return [...(node.type===type?[node]:[]),...nodes(node.props.children,type)];
}
const NativeFormData=FormData;
let fetchMock:ReturnType<typeof vi.fn>;
class SyntheticButton { constructor(public value:string){} }
const order={id:"a",number:"A",currency:"IQD",status:"draft",total:"10",maker:true,submitter:false,approver:false,payment_terms:"cash",allocation_id:"budget-a",lines:[{id:"line",description:"Synthetic",unit:"item",quantity:"1.000",unit_price:"9999999999999.01",remaining:"1",gross_amount:"10"}],terms_options:[{value:"cash"},{value:"credit"}],events:[],receipts:[]};
const change=(node:ReactElement<Props>,value:string)=>node.props.onChange!({target:{value}});
const tick=async()=>{for(let i=0;i<30;i++)await Promise.resolve();};
const named=(tree:ReactNode,name:string)=>nodes(tree,"button").find(x=>x.props.children===name)!;
const submit=(tree:ReactNode,index:number,action?:string)=>nodes(tree,"form")[index].props.onSubmit!({preventDefault(){},currentTarget:{reset(){}},nativeEvent:{submitter:action?new SyntheticButton(action):null}});
beforeEach(()=>{
  hooks.values=[];hooks.index=0;fetchMock=vi.fn();vi.stubGlobal("fetch",fetchMock);vi.stubGlobal("HTMLButtonElement",SyntheticButton);
  vi.stubGlobal("FormData",class {constructor(){const form=new NativeFormData();form.set("reference","test");return form;}});
});
afterEach(()=>vi.unstubAllGlobals());
function viewFactory(onChange=async()=>true){
  return ()=>{hooks.index=0;return PurchaseOrderWorkflowPanel({orders:[{id:"a",po_number:"A"}],language:"EN",permissions:["procurement.create","procurement.submit"],onChange});};
}
async function open(view:ReturnType<typeof viewFactory>){
  change(nodes(view(),"select")[0],"a");fetchMock.mockResolvedValueOnce(Response.json(order));submit(view(),0);await tick();
}
describe("Purchase order draft acknowledgement",()=>{
  it("blocks both submit button and submission handler for exact line, term and allocation edits until discarded",async()=>{
    const view=viewFactory();await open(view);
    expect(named(view(),"Submit").props.disabled).toBe(false);
    const terms=()=>nodes(view(),"select").find(x=>x.props.name==="payment_terms")!;
    change(terms(),"credit");
    expect(named(view(),"Submit").props.disabled).toBe(true);submit(view(),2,"submit");await tick();
    expect(fetchMock).toHaveBeenCalledTimes(1);
    named(view(),"Discard unsaved changes").props.onClick!();expect(terms().props.value).toBe("cash");
    const allocation=()=>nodes(view(),"input").find(x=>x.props.name==="allocation_id")!;
    change(allocation(),"budget-b");expect(named(view(),"Submit").props.disabled).toBe(true);
    named(view(),"Discard unsaved changes").props.onClick!();expect(allocation().props.value).toBe("budget-a");
    const price=()=>nodes(view(),"input").find(x=>x.props.value==="9999999999999.01")!;
    change(price(),"9999999999999.02");expect(named(view(),"Submit").props.disabled).toBe(true);
    named(view(),"Discard unsaved changes").props.onClick!();expect(price()).toBeDefined();expect(named(view(),"Submit").props.disabled).toBe(false);
  });
  it("writes exact edited data, then hides actions and identifies a successful save despite failed refresh",async()=>{
    const view=viewFactory();await open(view);
    change(nodes(view(),"select").find(x=>x.props.name==="payment_terms")!,"credit");
    change(nodes(view(),"input").find(x=>x.props.name==="allocation_id")!,"budget-b");
    change(nodes(view(),"input").find(x=>x.props.value==="9999999999999.01")!,"9999999999999.02");
    fetchMock.mockResolvedValueOnce(Response.json({success:true})).mockResolvedValueOnce(Response.json({error:"unavailable"},{status:503}));
    submit(view(),1);await tick();
    expect(JSON.parse(fetchMock.mock.calls[1][1].body)).toMatchObject({action:"save_lines",data:{payment_terms:"credit",allocation_id:"budget-b",lines:[{unit_price:"9999999999999.02"}]}});
    expect(nodes(view(),"form")).toHaveLength(1);
    expect(nodes(view(),"p").some(p=>p.props.children==="The operation was saved, but refreshing the order failed. Reopen the order before taking another action.")).toBe(true);
    expect(nodes(view(),"p").some(p=>p.props.role==="alert")).toBe(false);
  });
  it("requires a confirmed refresh before submitting a saved edit",async()=>{
    const view=viewFactory();await open(view);
    change(nodes(view(),"select").find(x=>x.props.name==="payment_terms")!,"credit");
    fetchMock.mockResolvedValueOnce(Response.json({success:true})).mockResolvedValueOnce(Response.json({...order,payment_terms:"credit"}));
    submit(view(),1);await tick();
    expect(named(view(),"Submit").props.disabled).toBe(false);
    expect(nodes(view(),"select").find(x=>x.props.name==="payment_terms")?.props.value).toBe("credit");
  });
  it("distinguishes a saved order from a separate failed register refresh",async()=>{
    const view=viewFactory(async()=>false);await open(view);
    change(nodes(view(),"select").find(x=>x.props.name==="payment_terms")!,"credit");
    fetchMock.mockResolvedValueOnce(Response.json({success:true})).mockResolvedValueOnce(Response.json({...order,payment_terms:"credit"}));
    submit(view(),1);await tick();
    expect(nodes(view(),"form")).toHaveLength(1);
    expect(nodes(view(),"p").some(p=>p.props.children==="The operation was saved, but refreshing the order failed. Reopen the order before taking another action.")).toBe(true);
  });
});
