import {describe,expect,it} from "vitest";
import {normalizeHrOptions} from "./hr-policy-options";

describe("date-specific HR policy option contract",()=>{
  const normalize=normalizeHrOptions(["leave_types","leave_measurement_units"] as const);
  it("preserves configured localized choices and ignores unrelated keys",()=>{
    const input={leave_types:[{value:"synthetic",label_en:"Synthetic",label_ku:"تاقیکردنەوە",label_ar:"اختبار"}],
      leave_measurement_units:[{value:"unit"}],unrelated:[{value:"ignored"}]};
    expect(normalize(input)).toEqual({leave_types:input.leave_types,leave_measurement_units:input.leave_measurement_units});
  });
  it("does not invent choices when configuration is absent",()=>{
    expect(normalize({})).toEqual({leave_types:[],leave_measurement_units:[]});
  });
  it.each([null,[],{leave_types:"invalid"},{leave_types:[null]},{leave_types:[{value:" "}]}])("rejects malformed policy payload %j",raw=>{
    expect(normalize(raw)).toBeNull();
  });
});
