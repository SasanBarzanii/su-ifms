import { describe, expect, it, vi } from "vitest";
import { demoReferences,liveReferences,getDemoRecordEvidence } from "./records";
import { parseQuestion } from "./contract";
type Db=Parameters<typeof getDemoRecordEvidence>[0];
const question=(query:string)=>parseQuestion({question:query,modules:["procurement"],effectiveDate:"2026-12-23",language:"EN",syntheticAcknowledgement:true})!;
describe("Explicit synthetic record lookup",()=>{
 it("accepts only a small number of exact DEMO references",()=>{
  expect(demoReferences("DEMO-PO-1 and demo-po-1, DEMO-PO-2 and DEMO-PO-3")).toEqual(["DEMO-PO-1","DEMO-PO-2"]);
  expect(demoReferences("ordinary staff name or record 12345")).toEqual([]);
 });
 it("queries exact RLS-scoped fields and never sends unrelated names or private data",async()=>{
  const limit=vi.fn().mockResolvedValue({data:[{status:"approved",currency_code:"IQD",workflow_total:"1000.01",description:"private fixture notes",supplier_id:"private supplier identifier"}],error:null});
  const eq=vi.fn(()=>({limit})),select=vi.fn(()=>({eq})),from=vi.fn(()=>({select}));
  const result=await getDemoRecordEvidence({from} as unknown as Db,"procurement",question("What happened to DEMO-PO-01?"),["procurement.view"]);
  expect(eq).toHaveBeenCalledWith("po_number","DEMO-PO-01");
  expect(result[0]).toMatchObject({state:"found",fields:{status:"approved",currency_code:"IQD",workflow_total:"1000.01"}});
  expect(JSON.stringify(result)).not.toContain("private fixture notes");
  expect(JSON.stringify(result)).not.toContain("private supplier identifier");
 });
 it("never queries if permission is absent or question contains no exact demo reference",async()=>{
  const from=vi.fn();
  expect(await getDemoRecordEvidence({from} as unknown as Db,"procurement",question("DEMO-PO-01"),[])).toEqual([]);
  expect(await getDemoRecordEvidence({from} as unknown as Db,"procurement",question("All supplier invoices"),["procurement.view"])).toEqual([]);
  expect(from).not.toHaveBeenCalled();
 });
 it("reports nonvisible and ambiguous record evidence without revealing any records",async()=>{
  const limit=vi.fn().mockResolvedValueOnce({data:[],error:null}).mockResolvedValueOnce({data:[{},{}],error:null});
  const from=vi.fn(()=>({select:()=>({eq:()=>({limit})})}));
  const q=question("DEMO-PO-01 and DEMO-PO-02");
  const r=await getDemoRecordEvidence({from} as unknown as Db,"procurement",q,["procurement.view"]);
  expect(r.map(x=>x.state)).toEqual(["not_visible","ambiguous"]);
  expect(r.every(x=>!x.fields)).toBe(true);
 });
});

describe("Live exact record retrieval",()=>{
 it("uses institutional identifiers without a demo prefix and re-reads changed records",async()=>{
  expect(liveReferences("Status of purchase order PO-2027-015?")).toEqual(["PO-2027-015"]);
  expect(liveReferences("Show account code 101")).toEqual(["101"]);
  const limit=vi.fn().mockResolvedValueOnce({data:[{status:"approved"}],error:null}).mockResolvedValueOnce({data:[{status:"completed"}],error:null});
  const eq=vi.fn(()=>({limit})),from=vi.fn(()=>({select:()=>({eq})}));
  const db={from} as unknown as Db,q=question("Status of purchase order PO-2027-015?");
  expect((await getDemoRecordEvidence(db,"procurement",q,["procurement.view"],"live"))[0].fields?.status).toBe("approved");
  expect((await getDemoRecordEvidence(db,"procurement",q,["procurement.view"],"live"))[0].fields?.status).toBe("completed");
  expect(eq).toHaveBeenCalledWith("po_number","PO-2027-015");
  expect(await getDemoRecordEvidence(db,"procurement",q,[],"live")).toEqual([]);
 });
});

it("uses live correction-aware tuition totals only with both module permissions",async()=>{
 const limit=vi.fn().mockResolvedValue({data:[],error:null});
 const from=vi.fn(()=>({select:()=>({eq:()=>({limit})})}));
 const rpc=vi.fn().mockResolvedValue({data:[{academic_year:"2026-2027",currency:"IQD",assessed:"250000.00",net_paid:"125000.00",outstanding:"125000.00",full_name:"Do not disclose"}],error:null});
 const db={from,rpc} as unknown as Db,q=question("Balance of student number ST-2026-001?");
 await getDemoRecordEvidence(db,"tuition",q,["tuition.view"],"live");
 expect(rpc).not.toHaveBeenCalled();
 const evidence=await getDemoRecordEvidence(db,"tuition",q,["tuition.view","student_finance.view"],"live");
 expect(rpc).toHaveBeenCalledWith("ai_sib_live_tuition_totals",{p_reference:"ST-2026-001"});
 expect(evidence.find(r=>r.state==="found")?.fields).toMatchObject({currency:"IQD",outstanding:"125000.00"});
 expect(JSON.stringify(evidence)).not.toContain("Do not disclose");
});
