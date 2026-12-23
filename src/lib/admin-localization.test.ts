import {describe,expect,it} from "vitest";
import {auditActionLabel,auditDescriptionLabel,auditModuleLabel} from "./audit-display";
import {permissionActionLabel} from "./permission-display";
import {policyEffectiveStateCopy} from "./policy-effective-display";

describe("administration working labels",()=>{
 it("translates known privilege verbs and subjects without rewriting unknown identifiers",()=>{
  expect(permissionActionLabel("approve_payment_corrections","KU")).toBe("پەسەندکردنی ڕاستکردنەوەکانی پارەدان");
  expect(permissionActionLabel("manage_org_structure","AR")).toBe("إدارة الهيكل التنظيمي");
  expect(permissionActionLabel("approve_unrecognized","AR")).toBe("approve_unrecognized");
 });
 it("translates known audit evidence labels without rewriting authored descriptions",()=>{
  expect(auditActionLabel("update_permissions","AR")).toBe("حُدّثت الصلاحيات");
  expect(auditModuleLabel("reports","KU")).toBe("ڕاپۆرتە دارایییەکان");
  expect(auditDescriptionLabel("Assigned a role to a user.","KU","settings_users")).toBe("ڕۆڵێک بۆ بەکارهێنەرێک دیاری کرا.");
  expect(auditDescriptionLabel("Assigned a role to a user.","KU","accounting")).toBe("Assigned a role to a user.");
  expect(auditDescriptionLabel("Operator name and original evidence.","KU")).toBe("Operator name and original evidence.");
 });
 it("differentiates effective, scheduled, and expired states",()=>{
  expect(policyEffectiveStateCopy("current","AR")).toBe("سارية الآن");
  expect(policyEffectiveStateCopy("scheduled","KU")).toBe("بەرواری جێبەجێبوونی داهاتوو");
  expect(policyEffectiveStateCopy("expired","EN")).toBe("Expired");
  expect(policyEffectiveStateCopy("invalid","EN")).toBe("Invalid configuration");
  expect(policyEffectiveStateCopy("invalid","KU")).toBe("ڕێکخستنی نادروست");
  expect(policyEffectiveStateCopy("invalid","AR")).toBe("إعداد غير صالح");
  expect(policyEffectiveStateCopy(undefined,"EN")).toBe("Not effective");
 });
});
