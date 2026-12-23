import { createElement } from "react";
import { renderToStaticMarkup } from "react-dom/server";
import { describe, expect, it } from "vitest";
import GeneralLedgerPanel from "./general-ledger-panel";
import SourceJournalsPanel from "./source-journals-panel";

describe("General Ledger workspace localization", () => {
  it.each([
    ["KU", "ckb", "بەرواری دەستپێک", "جێبەجێکردنی بەروارەکان", "جوڵەی تۆمارکراوی دەفتەری گشتی بار دەکرێت"],
    ["AR", "ar", "تاريخ البداية", "تطبيق التواريخ", "تحميل حركة دفتر الأستاذ المرحّلة"],
  ])("renders localized %s date controls and loading state, not just a translated module title", (language, lang, start, apply, loading) => {
    const markup = renderToStaticMarkup(createElement(GeneralLedgerPanel, { language }));
    expect(markup).toContain(`lang="${lang}" dir="rtl"`);
    expect(markup).toContain(start);
    expect(markup).toContain(apply);
    expect(markup).toContain(loading);
    expect(markup).not.toContain("Start date");
    expect(markup).not.toContain("Apply dates");
  });

  it("keeps source journal permissions and locale labels under the same workspace", () => {
    const permissions = ["tuition.view", "student_finance.view"];
    const markup = renderToStaticMarkup(createElement(SourceJournalsPanel, { language: "AR", permissions }));
    expect(markup).toContain('lang="ar" dir="rtl"');
    expect(markup).toContain("تسوية قيود المصادر المالية");
    expect(markup).toContain('value="tuition_receipt"');
    expect(markup).not.toContain('value="tuition_refund"');
    expect(renderToStaticMarkup(createElement(SourceJournalsPanel, { language: "AR", permissions: [] }))).toBe("");
  });
});
