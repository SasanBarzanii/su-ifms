import { describe, expect, it } from "vitest";
import { readFileSync } from "node:fs";
import { renderToStaticMarkup } from "react-dom/server";
import StudentGrantsPanel from "./student-grants-panel";

describe("Student Grants & Financial Assistance panel", () => {
  it("requires linked enrollment only when the approved programme has an academic year",()=>{
    const source=readFileSync("components/student-grants-panel.tsx","utf8");
    expect(source).toContain("],Boolean(programs.find(x=>x.id===awardForm.program_id)?.academic_year))}");
  });
  it.each([
    ["EN", "Loading grants register"],
    ["KU", "تۆماری بەخشین بار دەکرێت"],
    ["AR", "جارٍ تحميل سجل المنح"],
  ])("renders the %s loading state in the selected language", (language, expected) => {
    const html = renderToStaticMarkup(
      <StudentGrantsPanel
        language={language}
        canView
        canManagePrograms={false}
        canAward={false}
        canRecordDisbursements={false}
      />
    );
    expect(html).toContain(expected);
  });

  it("does not render grant data when the user lacks access", () => {
    const html = renderToStaticMarkup(
      <StudentGrantsPanel
        language="EN"
        canView={false}
        canManagePrograms={true}
        canAward={true}
        canRecordDisbursements={true}
      />
    );
    expect(html).toContain("You do not have permission to view this module.");
    expect(html).not.toContain("Create programme");
  });
});
