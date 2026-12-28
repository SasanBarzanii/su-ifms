import { isValidElement, type ReactElement, type ReactNode } from "react";
import { afterEach, beforeEach, describe, expect, it, vi } from "vitest";

const {hooks}=vi.hoisted(()=>({hooks:{values:[] as unknown[],index:0}}));
vi.mock("react",async(importOriginal)=>{
  const actual=await importOriginal<typeof import("react")>();
  return {...actual,useState:(initial?:unknown)=>{
    const i=hooks.index++;
    if(!(i in hooks.values))hooks.values[i]=typeof initial==="function"?initial():initial;
    return [hooks.values[i],(next:unknown)=>{hooks.values[i]=typeof next==="function"?next(hooks.values[i]):next;}];
  },useRef:(initial:unknown)=>{
    const i=hooks.index++;
    if(!(i in hooks.values))hooks.values[i]={current:initial};
    return hooks.values[i];
  },useReducer:(reducer:(state:unknown,action:unknown)=>unknown,initial:unknown)=>{
    const i=hooks.index++;if(!(i in hooks.values))hooks.values[i]=initial;
    return [hooks.values[i],(action:unknown)=>{hooks.values[i]=reducer(hooks.values[i],action);}];
  },useEffect:()=>{},useCallback:<T,>(fn:T)=>fn};
});
vi.mock("@/src/lib/use-dated-policy-options",()=>({useDatedPolicyOptions:()=>({options:null,loading:false,unavailable:false,invalidate:()=>{}})}));
vi.mock("@/components/workspace-authorization",()=>({useWorkspaceAuthorization:()=>({
  authorization:{status:"ready",identity:{permissions:["accounting.view","accounting.edit","accounting.delete"]}},retry:()=>{}
}),AuthorizationStatus:()=>null}));
vi.mock("@/components/accounting-ui-language",()=>({
  useAccountingUi:()=>({t:(s:string)=>s,dir:"ltr",lang:"en-GB",language:"EN"}),
  accountingAccountName:(row:{account_name:string})=>row.account_name,accountingBalance:(s:string)=>s,accountingType:(s:string)=>s,
}));

import ProcurementPanel,{ProcurementRegister} from "./procurement-panel";
import PurchaseOrderWorkflowPanel from "./purchase-order-workflow-panel";
import ExpensesPanel from "./expenses-panel";
import FinancialRegisterPanel from "./financial-register-panel";
import ChartOfAccountsPage from "@/app/chart-of-accounts/page";
import AccountingPeriodsPanel,{AccountingPeriodRegister} from "./accounting-periods-panel";
import FixedAssetsPanel from "./fixed-assets-panel";
import AssetLifecyclePanel from "./asset-lifecycle-panel";

type Props=Record<string,unknown>&{children?:ReactNode;onChange?:(event:{target:{value:string}})=>void;onClick?:()=>unknown;onSubmit?:(event:{preventDefault:()=>void})=>void};
function nodes(node:ReactNode,type:unknown):ReactElement<Props>[] {
  if(Array.isArray(node))return node.flatMap(item=>nodes(item,type));
  if(!isValidElement<Props>(node))return [];
  return [...(node.type===type?[node]:[]),...nodes(node.props.children,type)];
}
const draw=<T,>(render:()=>T)=>{hooks.index=0;return render();};
const submit=(node:ReactNode)=>nodes(node,"form")[0].props.onSubmit!({preventDefault(){}});
const change=(el:ReactElement<Props>,value:string)=>el.props.onChange!({target:{value}});
async function settle(){for(let i=0;i<20;i++)await Promise.resolve();}
function pending(){let resolve!:(r:Response)=>void;const promise=new Promise<Response>(r=>{resolve=r;});return{promise,resolve};}
let fetchMock:ReturnType<typeof vi.fn>;
beforeEach(()=>{hooks.values=[];hooks.index=0;fetchMock=vi.fn();vi.stubGlobal("fetch",fetchMock);});
afterEach(()=>vi.unstubAllGlobals());

describe("operational register freshness",()=>{
  it("clears procurement rows while another filter loads, ignores old responses and clears failed searches",async()=>{
    const procurement=()=>draw(()=>ProcurementPanel({canCreate:false,permissions:[]}));
    const register=()=>nodes(procurement(),ProcurementRegister)[0].props;
    const filter=(q:string)=>(register().onOrderFilter as (...x:string[])=>void)(q,"all","","","");
    const supplierResponse=()=>Response.json({suppliers:[{id:"supplier"}],pagination:{total:1}});
    const orderResponse=(id:string)=>Response.json({purchase_orders:[{id,po_number:id}],pagination:{total:1}});
    fetchMock.mockResolvedValueOnce(supplierResponse()).mockResolvedValueOnce(orderResponse("prior"));
    filter("prior");await settle();
    expect(register().purchaseOrders).toEqual([{id:"prior",po_number:"prior"}]);
    const old=pending();
    fetchMock.mockResolvedValueOnce(supplierResponse()).mockReturnValueOnce(old.promise);
    filter("old");
    expect(register().purchaseOrders).toEqual([]);
    fetchMock.mockResolvedValueOnce(supplierResponse()).mockResolvedValueOnce(Response.json({error:"unavailable"},{status:503}));
    filter("new");await settle();
    expect(register().registerFailed).toBe(true);
    expect(register().purchaseOrders).toEqual([]);
    expect(register().orderPage).toBeUndefined();
    old.resolve(orderResponse("old"));await settle();
    expect(register().purchaseOrders).toEqual([]);
    fetchMock.mockResolvedValueOnce(supplierResponse()).mockResolvedValueOnce(orderResponse("fresh"));
    filter("fresh");await settle();
    expect(register().purchaseOrders).toEqual([{id:"fresh",po_number:"fresh"}]);
    expect(register().registerFailed).toBe(false);
  });

  it("removes a previously opened purchase order's actions when a different order is selected or fails",async()=>{
    const workflow=()=>draw(()=>PurchaseOrderWorkflowPanel({orders:[{id:"a",po_number:"A"},{id:"b",po_number:"B"}],language:"EN",permissions:["procurement.create"],onChange:async()=>{}}));
    const order=(id:string)=>Response.json({id,number:id,currency:"IQD",status:"draft",total:null,maker:true,submitter:false,approver:false,payment_terms:null,allocation_id:null,lines:[{id:"line",description:"test",unit:"item",quantity:"1",unit_price:"2",remaining:"1",gross_amount:"2"}],terms_options:[],events:[],receipts:[]});
    change(nodes(workflow(),"select")[0],"a");
    fetchMock.mockResolvedValueOnce(order("a"));submit(workflow());await settle();
    expect(nodes(workflow(),"form").length).toBeGreaterThan(1);
    change(nodes(workflow(),"select")[0],"b");
    expect(nodes(workflow(),"form")).toHaveLength(1);
    fetchMock.mockRejectedValueOnce(new Error("network interrupted"));submit(workflow());await settle();
    expect(nodes(workflow(),"form")).toHaveLength(1);
    expect(nodes(workflow(),"p").some(p=>p.props.role==="alert")).toBe(true);
    fetchMock.mockResolvedValueOnce(order("b"));submit(workflow());await settle();
    expect(nodes(workflow(),"form").length).toBeGreaterThan(1);
  });

  it("invalidates expense actions on new and failed searches, including a captured action",async()=>{
    const expenses=()=>draw(()=>ExpensesPanel({language:"EN",canCreate:false,canSubmit:true,canApprove:true,canReject:true,canCancel:true,canPay:true,canViewSuppliers:true,canViewAudit:false}));
    const row=(id:string)=>({id,reference_number:id,expense_type:"direct",category:"test",description:"test",expense_date:"2026-01-01",due_date:null,amount:"1",net_amount:"1",tax_and_fees:null,currency_code:"IQD",supplier_invoice_number:null,purchase_order_id:null,status:"draft",rejection_reason:null,created_by:"synthetic",suppliers:null,expense_payments:[]});
    const response=(id:string)=>Response.json({expenses:[row(id)],pagination:{total:1}});
    const search=(value:string)=>{change(nodes(expenses(),"input")[0],value);submit(expenses());};
    fetchMock.mockResolvedValueOnce(response("prior"));search("prior");await settle();
    expect(nodes(expenses(),"article")).toHaveLength(1);
    const stale=nodes(expenses(),"button").find(b=>b.props.children==="Submit")!;
    const older=pending();fetchMock.mockReturnValueOnce(older.promise);search("old");
    expect(nodes(expenses(),"article")).toHaveLength(0);
    await stale.props.onClick!();
    expect(fetchMock).toHaveBeenCalledTimes(2);
    fetchMock.mockRejectedValueOnce(new Error("connection interrupted"));search("new");await settle();
    expect(nodes(expenses(),"article")).toHaveLength(0);
    older.resolve(response("old"));await settle();
    expect(nodes(expenses(),"article")).toHaveLength(0);
    expect(nodes(expenses(),"div").some(x=>x.props.role==="alert")).toBe(true);
    fetchMock.mockResolvedValueOnce(response("fresh"));search("fresh");await settle();
    expect(nodes(expenses(),"article")).toHaveLength(1);
  });

  it("hides generic financial report rows and all export/print links on a pending or failed refresh",async()=>{
    const report=()=>draw(()=>FinancialRegisterPanel({language:"EN",permissions:["reports.view","reports.view_budget","budget.view","reports.export_budget"]}));
    change(nodes(report(),"select")[0],"34");
    change(nodes(report(),"input")[0],"2026");
    fetchMock.mockResolvedValueOnce(Response.json({rows:[{account_code:"SYNTHETIC",closed:false}],count:1}));submit(report());await settle();
    expect(nodes(report(),"tbody")).toHaveLength(1);
    expect(nodes(report(),"a")).toHaveLength(3);
    const delayed=pending();fetchMock.mockReturnValueOnce(delayed.promise);submit(report());
    expect(nodes(report(),"tbody")).toHaveLength(0);
    expect(nodes(report(),"a")).toHaveLength(0);
    delayed.resolve(Response.json({error:"unavailable"},{status:503}));await settle();
    expect(nodes(report(),"a")).toHaveLength(0);
    expect(nodes(report(),"p").some(p=>p.props.role==="alert")).toBe(true);
    fetchMock.mockResolvedValueOnce(Response.json({rows:[{account_code:"FRESH",closed:true}],count:1}));submit(report());await settle();
    expect(nodes(report(),"a")).toHaveLength(3);
  });

  it("refreshes the current accounting-period filter after a mutation that began under the earlier filter",async()=>{
    const periods=()=>draw(()=>AccountingPeriodsPanel({language:"EN",canCreate:true,canClose:true,canReopen:true,canViewAuditHistory:false}));
    const props=()=>nodes(periods(),AccountingPeriodRegister)[0].props;
    const filter=(year:string)=>(props().onFilter as (x:{financial_year:string;status:string;q:string})=>void)({financial_year:year,status:"",q:""});
    const response=(year:number)=>Response.json({periods:[{id:"period-"+year,period_name:"Synthetic "+year,financial_year:year,start_date:year+"-01-01",end_date:year+"-01-31",status:"open"}],pagination:{page:1,page_size:50,total:1}});
    fetchMock.mockResolvedValueOnce(response(2025));filter("2025");await settle();
    const close=pending();fetchMock.mockReturnValueOnce(close.promise);
    (props().onClosePeriod as (id:string)=>void)("period-2025");
    fetchMock.mockResolvedValueOnce(response(2026));filter("2026");await settle();
    fetchMock.mockResolvedValueOnce(response(2026));close.resolve(Response.json({message:"Closed"}));await settle();
    expect(fetchMock.mock.calls.at(-1)?.[0]).toContain("financial_year=2026");
    expect(props().periods).toEqual([expect.objectContaining({financial_year:2026})]);
  });

  it("closes a fixed-asset edit form before a new register search can fail",async()=>{
    const assets=()=>draw(()=>FixedAssetsPanel({language:"EN",canView:true,canCreate:false,canEdit:true,canDispose:false,canViewAudit:false}));
    const fixture={id:"asset",asset_tag:"SYNTHETIC",asset_name:"Asset",category:"test",description:null,serial_number:null,acquisition_date:"2026-01-01",location:null,custodian_name:"none",currency_code:"IQD",acquisition_cost:"1",monthly_depreciation:"0.00",accumulated_depreciation:"0.00",net_book_value:"1",status:"active"};
    const date=nodes(assets(),"input").find(el=>el.props.type==="date")!.props.value as string;
    fetchMock.mockResolvedValueOnce(Response.json({as_of_date:date,assets:[fixture],pagination:{page:1,page_size:50,total:1}}));
    submit(assets());await settle();
    fetchMock.mockResolvedValueOnce(Response.json({policyOptions:{categories:[{value:"test"}]}}));
    nodes(assets(),"button").find(el=>el.props.children==="Edit details")!.props.onClick!();await settle();
    expect(nodes(assets(),"form")).toHaveLength(2);
    const editForm=nodes(assets(),"form")[0];
    const delayed=pending();fetchMock.mockReturnValueOnce(delayed.promise);
    change(nodes(assets(),"input").find(el=>el.props.type==="search")!,"another");
    nodes(assets(),"form")[1].props.onSubmit!({preventDefault(){}});
    expect(nodes(assets(),"form")).toHaveLength(1);
    editForm.props.onSubmit!({preventDefault(){}});
    expect(fetchMock).toHaveBeenCalledTimes(3);
    delayed.resolve(Response.json({error:"unavailable"},{status:503}));await settle();
    expect(nodes(assets(),"form")).toHaveLength(1);
  });

  it("removes asset lifecycle actions when reopening the same selected asset fails",async()=>{
    const panel=()=>draw(()=>AssetLifecyclePanel({assets:[{id:"asset",asset_tag:"SYNTHETIC",asset_name:"Asset"}],language:"EN",canRequest:true,canDispose:true,canApprove:true,onChange:async()=>{}}));
    change(nodes(panel(),"select")[0],"asset");
    fetchMock.mockResolvedValueOnce(Response.json({id:"asset",tag:"SYNTHETIC",currency:"IQD",status:"active",capitalized:false,acquisition_date:"2026-01-01",depreciate_from:null,acquisition_cost:"1",accumulated:"0",requests:[],depreciation:[]}));
    submit(panel());await settle();
    expect(nodes(panel(),"form")).toHaveLength(2);
    fetchMock.mockRejectedValueOnce(new Error("interrupted"));submit(panel());await settle();
    expect(nodes(panel(),"form")).toHaveLength(1);
    expect(nodes(panel(),"p").some(x=>x.props.role==="alert")).toBe(true);
  });

  it("clears chart of accounts results on filter change and a failed or superseded read",async()=>{
    const chart=()=>draw(ChartOfAccountsPage);
    const search=(value:string)=>change(nodes(chart(),"input").find(el=>el.props.placeholder==="Search code or account name...")!,value);
    const row=(id:string)=>({id,account_code:id,account_name:id,account_name_ku:null,account_name_ar:null,account_type:"asset",normal_balance:"debit",parent_id:null,description:null,is_postable:true,is_active:true,created_at:"",updated_at:""});
    const response=(id:string)=>Response.json({accounts:[row(id)],count:1,hasMore:false});
    const summary=()=>Response.json({summary:{active:1,inactive:0,postable:1}});
    fetchMock.mockResolvedValueOnce(response("prior")).mockResolvedValueOnce(summary()).mockResolvedValueOnce(Response.json({accounts:[],hasMore:false}));
    search("prior");await settle();
    expect(nodes(chart(),"td").some(el=>el.props.children==="prior")).toBe(true);
    const old=pending();fetchMock.mockReturnValueOnce(old.promise).mockResolvedValueOnce(summary());
    search("old");
    expect(nodes(chart(),"td").some(el=>el.props.children==="prior")).toBe(false);
    fetchMock.mockResolvedValueOnce(Response.json({error:"unavailable"},{status:503})).mockResolvedValueOnce(summary());
    search("new");await settle();
    old.resolve(response("old"));await settle();
    expect(nodes(chart(),"td").some(el=>el.props.children==="old"||el.props.children==="prior")).toBe(false);
    fetchMock.mockResolvedValueOnce(response("fresh")).mockResolvedValueOnce(summary()).mockResolvedValueOnce(Response.json({accounts:[],hasMore:false}));
    search("fresh");await settle();
    expect(nodes(chart(),"td").some(el=>el.props.children==="fresh")).toBe(true);
  });
});
