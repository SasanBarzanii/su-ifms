import { createElement, type ComponentProps } from "react";
import { renderToStaticMarkup } from "react-dom/server";
import { describe, expect, it } from "vitest";
import AuditCompliancePanel from "./audit-compliance-panel";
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
