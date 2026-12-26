import {describe, expect, it} from "vitest";
import {createElement} from "react";
import {renderToStaticMarkup} from "react-dom/server";
import BudgetRegisterPicker, {budgetPickerPage} from "./budget-register-picker";
const options=Array.from({length:1005},(_,i)=>({id:`unit-${i}`,label:`Unit ${i}`}));
describe("Complete budget option selector",()=>{
  it("pages beyond 1000 and searches the entire authorized list, not only page one",()=>{
    const last=budgetPickerPage(options,"",21,"");
    expect(last.visible.map(row=>row.id)).toEqual(["unit-1000","unit-1001","unit-1002","unit-1003","unit-1004"]);
    expect(last.total).toBe(1005);
    expect(last.hasMore).toBe(false);
    expect(budgetPickerPage(options,"unit 1004",1,"").visible[0].id).toBe("unit-1004");
  });
  it("preserves a selected option while changing the search or page",()=>{
    expect(budgetPickerPage(options,"unit 1004",1,"unit-1").pinned?.id).toBe("unit-1");
    expect(budgetPickerPage(options,"",1,"unit-1004").pinned?.id).toBe("unit-1004");
  });
  it("renders only a bounded choice page with localized controls",()=>{
    for(const language of ["EN","KU","AR"]){
      const html=renderToStaticMarkup(createElement(BudgetRegisterPicker,{options,language,label:"UNIT",name:"unit_id",value:"unit-1004"}));
      expect(html).toContain("1005");
      expect(html).toContain('name="unit_id"');
      expect(html).toContain('value="unit-1004" selected=""');
      expect(html).not.toContain('value="unit-1003"');
      expect(html.match(/<option /g)).toHaveLength(52);
    }
  });
});
