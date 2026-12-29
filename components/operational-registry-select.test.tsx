import {describe,expect,it,vi} from "vitest";
import {isValidElement,type ReactNode,type ReactElement} from "react";
const {state}=vi.hoisted(()=>({state:{values:[] as unknown[],idx:0}}));
vi.mock("react",async(f)=>{
 const actual=await f<typeof import("react")>();
 return {...actual,useState:(init:unknown)=>{
  const i=state.idx++;if(!(i in state.values))state.values[i]=init;
  return [state.values[i],(next:unknown)=>{state.values[i]=typeof next==="function"?next(state.values[i]):next;}];
 },useEffect:()=>{}};
});
import OperationalRegistrySelect from "./operational-registry-select";
type P={children?:ReactNode;disabled?:boolean;onChange?:(event:{target:{value:string}})=>void;value?:string;role?:string};
function nodes(n:ReactNode,name:string):ReactElement<P>[]{
 if(Array.isArray(n))return n.flatMap(x=>nodes(x,name));
 if(!isValidElement<P>(n))return [];
 return [...(n.type===name?[n]:[]),...nodes(n.props.children,name)];
}
const endpoint="/api/procurement/suppliers";
function draw(){
 state.idx=0;return OperationalRegistrySelect({endpoint,field:"suppliers",kind:"supplier",label:"Supplier",emptyLabel:"Select",value:"",onChange:()=>{}});
}
describe("operational register selector freshness",()=>{
 it("invalidates old results immediately throughout debounce, including returning to the original query",()=>{
  state.values=[];let ui=draw();
  expect(nodes(ui,"select")[0].props.disabled).toBe(true);
  const scope=JSON.stringify([endpoint,"suppliers","supplier"]);
  state.values[2]={key:JSON.stringify([scope,"",1,0,0,false]),rows:[{id:"prior",label:"Prior"}],failed:false};
  ui=draw();expect(nodes(ui,"select")[0].props.disabled).toBe(false);
  expect(nodes(ui,"option").map(x=>x.props.value)).toContain("prior");
  nodes(ui,"input")[0].props.onChange!({target:{value:"new"}});
  ui=draw();expect(nodes(ui,"select")[0].props.disabled).toBe(true);
  expect(nodes(ui,"option").map(x=>x.props.value)).not.toContain("prior");
  nodes(ui,"input")[0].props.onChange!({target:{value:""}});
  ui=draw();expect(nodes(ui,"select")[0].props.disabled).toBe(true);
  expect(nodes(ui,"option").map(x=>x.props.value)).not.toContain("prior");
  state.values[2]={key:JSON.stringify([scope,"",1,0,2,false]),rows:[],failed:true};
  ui=draw();expect(nodes(ui,"select")[0].props.disabled).toBe(true);
  expect(nodes(ui,"div").some(x=>x.props.role==="alert")).toBe(true);
 });
});
