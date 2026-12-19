import {createElement} from "react";
import {renderToStaticMarkup} from "react-dom/server";
import {describe,expect,it} from "vitest";
import StudentFinancePanel from "./student-finance-panel";
const base={canView:true,canCreate:true,canEdit:true,canArchive:true,canManageEnrollments:true,canViewAudit:true};
describe("Student Finance panel",()=>{
 it("renders the student register and initial enrollment form",()=>{
  const html=renderToStaticMarkup(createElement(StudentFinancePanel,{...base,language:"EN"}));
  expect(html).toContain("Student Register");
  expect(html).toContain("Student number");
  expect(html).toContain("Academic year");
  expect(html).toContain("Master&#x27;s");
  expect(html).toContain("PhD / Doctorate");
  expect(html).toContain("Higher Diploma");
  expect(html).toContain("Tuition charges and payment plans");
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
