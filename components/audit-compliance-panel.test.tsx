import { createElement, type ComponentProps } from "react";
import { renderToStaticMarkup } from "react-dom/server";
import { describe, expect, it } from "vitest";
import AuditCompliancePanel, {AuditRecordIdentifier} from "./audit-compliance-panel";
import { workspaceTimestamp } from "@/src/lib/workspace-format";
import { auditActionLabel, auditDescriptionLabel } from "@/src/lib/audit-display";

type Props = ComponentProps<typeof AuditCompliancePanel>;
function render(props: Props = {}) {
  return renderToStaticMarkup(createElement(AuditCompliancePanel, props));
}

describe("Audit & Compliance panel", () => {
  it("renders a read-only audit register and filters in English", () => {
    const markup = render({ language: "EN" });
    expect(markup).toContain("Audit &amp; Compliance");
    expect(markup).toContain("Apply filters");
    expect(markup).toContain("Actor user ID");
    expect(markup).toContain("Sensitive before/after data is not exposed");
    expect(markup).toContain("Previous");
    expect(markup).toContain("Next");
  });

  it("renders Kurdish and Arabic labels with right-to-left direction", () => {
    expect(render({ language: "KU" })).toContain('dir="rtl"');
    expect(render({ language: "KU" })).toContain("چاودێری و پابەندبوون");
    expect(render({ language: "AR" })).toContain('dir="rtl"');
    expect(render({ language: "AR" })).toContain("التدقيق والامتثال");
  });

  it("falls back safely to English for an unknown language", () => {
    expect(render({ language: "xx" })).toContain("Audit &amp; Compliance");
  });
});

describe("Localized audit evidence", () => {
  it("shows translated filter options but preserves exact module values", () => {
    expect(render({ language: "KU" })).toContain('<option value="accounting">ژمێریاری</option>');
    expect(render({ language: "AR" })).toContain('<option value="accounting">المحاسبة</option>');
  });

  it("localizes known system templates and never rewrites operator descriptions or unknown identifiers", () => {
    expect(auditActionLabel("UPDATE", "AR")).toBe("حُدّث");
    expect(auditActionLabel("fixture_custom_event", "KU")).toBe("fixture_custom_event");
    expect(auditDescriptionLabel("UPDATE operation on accounting_periods", "AR")).toBe("حُدّث سجل في الفترات المحاسبية.");
    expect(auditDescriptionLabel("Operator note as entered", "KU")).toBe("Operator note as entered");
  });
});

it("offers complete module filters and administration-only scope",()=>{
 const global=renderToStaticMarkup(createElement(AuditCompliancePanel,{language:"AR"}));
 for(const code of ["policy_settings","reports","attendance","student_grants"])expect(global).toContain(`value="${code}"`);
 const admin=renderToStaticMarkup(createElement(AuditCompliancePanel,{language:"AR",scope:"administration"}));
 expect(admin).toContain('value="policy_settings"');
 expect(admin).toContain('value="settings_users"');
 expect(admin).not.toContain('value="payroll"');
 expect(admin).toContain("البحث في أحداث التدقيق");
});

it("shows complete, selectable audit IDs in RTL",()=>{
 const id="cccccccc-7700-4000-8000-000000000003";
 const html=renderToStaticMarkup(createElement(AuditRecordIdentifier,{id,label:"معرّف السجل",copyLabel:"نسخ",onCopy:()=>{}}));
 expect(html).toContain(id);
 expect(html).toContain('dir="ltr"');
 expect(html).toContain('aria-label="نسخ: معرّف السجل"');
});

it("uses one explicitly labelled UTC date basis in all languages", () => {
  for (const language of ["EN", "KU", "AR"]) {
    const html=render({language});
    // The From/To controls, timestamp heading and explanation all disclose UTC.
    expect(html.match(/UTC/g)?.length).toBeGreaterThanOrEqual(4);
    // A Baghdad date after midnight remains the prior UTC audit date.
    expect(workspaceTimestamp("2026-12-23T00:30:00+03:00",language,"UTC"))
      .toBe(workspaceTimestamp("2026-12-22T21:30:00Z",language,"UTC"));
  }
  expect(workspaceTimestamp("2026-12-23T00:30:00+03:00","EN","UTC")).toMatch(/22 December 2026.*21:30:00/);
});
