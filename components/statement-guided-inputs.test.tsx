import React from "react";
import {renderToStaticMarkup} from "react-dom/server";
import {describe,it,expect} from "vitest";
import StatementGuidedInputs,{guidedStatementSchema,parseGuidedPayload,updateGuidedRow} from "./statement-guided-inputs";
import {statementNumbers,statementSetups} from "@/src/lib/reports/statement-setup";

describe("guided financial statement entry",()=>{
 it("covers every payload field and row key for all five report packages without seeding policy",()=>{
  for(const n of statementNumbers){
   const schema=guidedStatementSchema[n],template=statementSetups[n].template;
   expect([...schema.fields,...schema.groups].map(f=>f.key).sort()).toEqual(Object.keys(template).filter(k=>k!=="certified_complete").sort());
   expect(parseGuidedPayload(n,JSON.stringify(template))).toEqual(template);
   for(const f of schema.fields) expect((template as unknown as Record<string,unknown>)[f.key]).toBeNull();
  }
 });
 it("renders the guided entry UI in all three languages; indirect fields are available when selected",()=>{
  for(const language of ["EN","KU","AR"]){
   for(const n of statementNumbers){
    const payload=n===3?{...statementSetups[n].template,method:"indirect"}:statementSetups[n].template;
    const html=renderToStaticMarkup(<StatementGuidedInputs number={n} language={language} source={JSON.stringify(payload)} onChange={()=>{}}/>);
    const schema=guidedStatementSchema[n];
    const i=language==="EN"?0:language==="KU"?1:2;
    expect(html).toContain(schema.fields[0].label[i]);
    expect(html).toContain(schema.groups[0].label[i]);
    expect(html).not.toContain("font-mono");
   }
  }
 });
 it("preserves exact decimal text, unrelated fields, and imported row evidence",()=>{
  const group=guidedStatementSchema[2].groups[0];
  const p={ledger_currency:"TST",mappings:[{account_code:"S01",opening_balance:"900719925474099.01",extra:"evidence"},{account_code:"S02",opening_balance:"-900719925474099.01"}]};
  const updated=updateGuidedRow(p,group,0,"opening_balance","900719925474099.02");
  expect(updated.mappings).toEqual([{account_code:"S01",opening_balance:"900719925474099.02",extra:"evidence"},p.mappings[1]]);
  expect(p.mappings[0].opening_balance).toBe("900719925474099.01");
  expect(updated.ledger_currency).toBe("TST");
 });
 it("rejects unrepresentable structures for guided editing rather than dropping data",()=>{
  expect(parseGuidedPayload(2,'{"mappings":{"x":1}}')).toBeNull();
  expect(parseGuidedPayload(3,'{"cash_accounts":[{"code":"A"}]}')).toBeNull();
  expect(parseGuidedPayload(63,'{"indicators":[{"threshold":{"x":2}}]}')).toBeNull();
  expect(parseGuidedPayload(2,'{"mappings":[{"opening_balance":900719925474099.01}]}')).toBeNull();
  expect(parseGuidedPayload(2,'broken')).toBeNull();
 });
});
