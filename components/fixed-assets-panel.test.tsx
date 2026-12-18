import { createElement } from "react";
import { renderToStaticMarkup } from "react-dom/server";
import { describe, expect, it } from "vitest";
import FixedAssetsPanel from "./fixed-assets-panel";

describe("Fixed Assets panel", () => {
  it("does not expose records without assets.view", () => {
    const markup = renderToStaticMarkup(createElement(FixedAssetsPanel, {
      canView: false, canCreate: true, canEdit: true, canDispose: true, canViewAudit: true,
    }));
    expect(markup).toContain("does not have assets.view permission");
    expect(markup).not.toContain("Register a fixed asset");
  });

  it("explains estimate-only accounting treatment for authorized viewers", () => {
    const markup = renderToStaticMarkup(createElement(FixedAssetsPanel, {
      canView: true, canCreate: true, canEdit: true, canDispose: true, canViewAudit: true,
    }));
    expect(markup).toContain("Fixed Asset Register");
    expect(markup).toContain("not posted to the General Ledger");
    expect(markup).toContain("Register a fixed asset");
    expect(markup).toContain("Depreciation start date");
  });
});
