import { describe, expect, it, vi } from "vitest";
import { getContext, modelContext, type Context } from "./context";
import { parseQuestion } from "./contract";
const question=(modules:string[])=>parseQuestion({question:"Help diagnose synthetic records",modules,effectiveDate:"2026-12-23",language:"EN",syntheticAcknowledgement:true})!;
type Db=Parameters<typeof getContext>[0];
describe("AI-S.I.B read-only diagnostic projections",()=>{
 it("uses existing authorized budget and requisition RPCs but never includes raw private records",async()=>{
  const rpc=vi.fn(async(name:string)=>{
   if(name==="ai_sib_policy_context")return {data:[],error:null};
   if(name==="read_budget_workflow")return {data:{allocations:[{closed:false,id:"internal fixture ID",allocated:"123",account_name:"private account label"},{closed:true}]},error:null};
   if(name==="read_purchase_requisitions")return {data:[{decision:null,justification:"private evidence"},{decision:"approved",reference:"private reference"}],error:null};
   throw Error("Unexpected RPC");
  });
  const from=vi.fn();
  const result=await getContext({rpc,from} as unknown as Db,question(["budget","procurement"]),["ai_sib.use","budget.view","purchase_requisitions.view_own"]);
  expect(rpc).toHaveBeenCalledWith("read_budget_workflow",{p_year:2026,p_offset:0});
  expect(rpc).toHaveBeenCalledWith("read_purchase_requisitions",{p_offset:0});
  expect(result[0].facts).toEqual([
   {label:"Budget allocations in selected calendar-number fiscal year",state:"available",count:2},
   {label:"Open budget allocations in selected calendar-number fiscal year",state:"available",count:1},
  ]);
  expect(result[1].facts[1].count).toBe(1);
  expect(JSON.stringify(result)).not.toMatch(/private account label|private evidence|private reference|internal fixture ID/);
  expect(from).not.toHaveBeenCalled();
 });
 it("describes incomplete paginated results as lower bounds rather than complete totals",async()=>{
  const rpc=vi.fn(async(name:string)=>name==="ai_sib_policy_context"?{data:[],error:null}:{data:{allocations:Array.from({length:51},()=>({closed:false}))},error:null});
  const result=await getContext({rpc} as unknown as Db,question(["budget"]),["ai_sib.use","budget.view"]);
  expect(result[0].facts).toEqual([{label:"First-page budget allocations (at least; use full register)",state:"available",count:50}]);
 });
 it("uses only selected date and allowed RLS count-only queries",async()=>{
  const eq=vi.fn().mockResolvedValue({count:7,error:null});
  const select=vi.fn(()=>({eq}));
  const from=vi.fn(()=>({select}));
  const rpc=vi.fn().mockResolvedValue({data:[],error:null});
  const result=await getContext({from,rpc} as unknown as Db,question(["ledger"]),["ai_sib.use","accounting.view"]);
  expect(select).toHaveBeenCalledWith("id",{head:true,count:"exact"});
  expect(eq).toHaveBeenCalledWith("entry_date","2026-12-23");
  expect(eq).toHaveBeenCalledWith("status","posted");
  expect(result[0].facts.every(f=>f.count===7)).toBe(true);
 });
});

it("refuses context when an assistant or module permission is absent before any database read",async()=>{
 const rpc=vi.fn(),from=vi.fn(),db={rpc,from} as unknown as Db;
 await expect(getContext(db,question(["payroll"]),["ai_sib.use","hr.view"],"live")).rejects.toThrow("not authorized");
 await expect(getContext(db,question(["hr"]),["hr.view"],"live")).rejects.toThrow("not authorized");
 expect(rpc).not.toHaveBeenCalled();expect(from).not.toHaveBeenCalled();
});

it("does not send scope-specific financial rates for a general policy question",()=>{
 const c:Context[]=[{module:"attendance",policyAvailability:"available",facts:[],policies:[
  {key:"attendance.options",state:"approved_effective",version:2,value:"general fixture"},
  {key:"attendance.scoped_financial_rules",scope:"Synthetic group/FIXTURE-STAFF/FIXTURE-ABSENCE",state:"approved_effective",version:1,value:"specific rate fixture"}
 ]}];
 const general=question(["attendance"]);
 const result=modelContext(general,c,null);
 expect(result.included[0].policies[1]).toMatchObject({state:"withheld",scope:"Synthetic group/FIXTURE-STAFF/FIXTURE-ABSENCE"});
 expect(JSON.stringify(result.data)).not.toContain("specific rate fixture");
 const specific=modelContext({...general,question:"Explain the FIXTURE-STAFF classification."},c,null);
 expect(specific.included[0].policies[1].value).toBe("specific rate fixture");
});
