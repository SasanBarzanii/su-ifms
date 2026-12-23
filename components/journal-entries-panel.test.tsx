import { renderToStaticMarkup } from "react-dom/server";
import { describe,expect,it } from "vitest";
import JournalEntriesPanel from "./journal-entries-panel";
import { BrandLanguageDocument } from "./brand-experience";
import { accountingText } from "./accounting-ui-language";

describe("journal register localized controls",()=>{
 for(const language of ["EN","KU","AR"] as const) it("renders searchable, status-filtered register in "+language,()=>{
  const html=renderToStaticMarkup(<BrandLanguageDocument initialLanguage={language}><JournalEntriesPanel canCreate={true} /></BrandLanguageDocument>);
  for(const text of ["Search journal number, description or reference","All journal statuses","Matching Journal Entries",
    "Apply journal filters","Register totals include all selected statuses; they are not a posted ledger balance. Open a journal for authorized submission, independent approval, posting or correction."]){
   expect(html).toContain(accountingText(text,language));
   if(language!=="EN")expect(accountingText(text,language)).not.toBe(text);
  }
  expect(html).toContain('type="search"');
  expect(html).not.toContain("Latest 100 entries");
  expect(html).not.toContain("will be implemented");
 });
});
