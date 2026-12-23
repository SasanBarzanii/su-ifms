import {createElement} from "react";
import {renderToStaticMarkup} from "react-dom/server";
import {describe,expect,it} from "vitest";
import HrHistoryControls,{hrHistoryQuery} from "./hr-history-controls";
import HrOrganisationPicker from "./hr-organisation-picker";
describe("HR searchable history controls",()=>{
 const base={page:4,employee:"",pending:true,hasMore:false,onPage:()=>{},onEmployee:()=>{},onPending:()=>{}};
 it("shows pending-only and page controls in all three languages",()=>{
  for(const [language,expected] of [["EN","Pending decisions only"],["KU","تەنها بڕیارە چاوەڕوانەکان"],["AR","القرارات المعلقة فقط"]] as const) {
   const html=renderToStaticMarkup(createElement(HrHistoryControls,{...base,language}));expect(html).toContain(expected);expect(html).toContain("4");expect(html).toContain("disabled");
  }
 });
 it("keeps organisation selections stable when off the queried page",()=>{
  const html=renderToStaticMarkup(createElement(HrOrganisationPicker,{language:"EN",value:"selected-id",onChange:()=>{},required:true}));
  expect(html).toContain("Search organisational units");expect(html).toContain('value="selected-id" selected=""');
 });
 it("serializes exact employee and pending filters",()=>expect(hrHistoryQuery(3,"employee-id",true)).toBe("?page=3&pending=1&employee=employee-id"));
});
