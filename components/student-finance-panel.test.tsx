import {createElement} from "react";
import {renderToStaticMarkup} from "react-dom/server";
import {describe,expect,it,vi} from "vitest";
import * as academic from "./use-student-academic-options";
import StudentFinancePanel from "./student-finance-panel";
const base={canView:true,canCreate:true,canEdit:true,canArchive:true,canManageEnrollments:true,canViewAudit:true};
describe("Student Finance panel",()=>{
 it("renders the student register and initial enrollment form",()=>{
  const html=renderToStaticMarkup(createElement(StudentFinancePanel,{...base,language:"EN"}));
  expect(html).toContain("Student Register");
  expect(html).toContain("Student number");
  expect(html).toContain("Academic year");
  expect(html).toContain("Select an approved option");
  expect(html).toContain("Loading approved academic options");
  expect(html).not.toContain("Master&#x27;s");
  expect(html).not.toContain("PhD / Doctorate");
  expect(html).not.toContain("Higher Diploma");
  expect(html).not.toContain('value="morning"');
  expect(html).toMatch(/<button disabled=""[^>]*>Create student<\/button>/);
  expect(html).toContain("Tuition charges and payment plans");
 });
 it("renders localized configured options without preselecting them",()=>{
  const mockedOptions=vi.spyOn(academic,"useStudentAcademicOptions").mockReturnValue({
   study_levels:[{value:"synthetic-level",label_en:"Synthetic level",label_ku:"ئاستی تاقیکردنەوە"}],
   study_modes:[{value:"synthetic-mode",label_en:"Synthetic mode",label_ar:"نمط تجريبي"}],
   placeholder:"Pick a configured option",guidance:"",
  });
  try{
   const html=renderToStaticMarkup(createElement(StudentFinancePanel,{...base,language:"KU"}));
   expect(html).toContain('<option value="" selected="">Pick a configured option</option>');
   expect(html).toContain('<option value="synthetic-level">ئاستی تاقیکردنەوە</option>');
   expect(html).toContain('<option value="synthetic-mode">Synthetic mode</option>');
  }finally{mockedOptions.mockRestore();}
 });
 it("shows actionable setup guidance when there are no approved options",()=>{
  const mockedOptions=vi.spyOn(academic,"useStudentAcademicOptions").mockReturnValue({
   study_levels:[],study_modes:[],placeholder:"Select an approved option",
   guidance:"Ask an administrator to configure approved options in Institutional Configuration.",
  });
  try{
   const html=renderToStaticMarkup(createElement(StudentFinancePanel,{...base,language:"EN"}));
   expect(html).toContain("Ask an administrator to configure approved options in Institutional Configuration.");
  }finally{mockedOptions.mockRestore();}
 });
 it("renders Kurdish labels and RTL layout",()=>{
  const html=renderToStaticMarkup(createElement(StudentFinancePanel,{...base,language:"KU"}));
  expect(html).toContain("تۆماری خوێندکاران");
  expect(html).toContain('dir="rtl"');
 });
 it("renders Arabic labels and RTL layout",()=>{
  const html=renderToStaticMarkup(createElement(StudentFinancePanel,{...base,language:"AR"}));
  expect(html).toContain("سجل الطلبة");
  expect(html).toContain('dir="rtl"');
 });
 it("does not render student forms without view permission",()=>{
  const html=renderToStaticMarkup(createElement(StudentFinancePanel,{...base,canView:false,language:"EN"}));
  expect(html).toContain("do not have permission");
  expect(html).not.toContain("Register student");
 });
});
