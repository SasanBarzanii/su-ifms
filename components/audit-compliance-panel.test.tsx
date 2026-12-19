import { createElement, type ComponentProps } from "react";
import { renderToStaticMarkup } from "react-dom/server";
import { describe, expect, it } from "vitest";
import AuditCompliancePanel from "./audit-compliance-panel";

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
