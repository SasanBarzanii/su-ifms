import {createElement} from "react";
import {renderToStaticMarkup} from "react-dom/server";
import {describe,expect,it,vi} from "vitest";
import * as academic from "./use-student-academic-options";
import StudentFinancePanel from "./student-finance-panel";
import {initialRegisterState,studentRegisterReducer,studentRegisterCanUse} from "./student-finance-register-state";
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


// Model a debounced search/page transition independently of the network's
// willingness to honour cancellation; the panel uses this same reducer and
// freshness predicate before opening or submitting any record-based action.
describe("Student Finance register freshness",()=>{
 const alice={id:"synthetic-alice"},bob={id:"synthetic-bob"};
 function loaded(){
  return studentRegisterReducer(initialRegisterState<typeof alice>(),{type:"success",revision:0,rows:[alice],count:51});
 }
 it("immediately invalidates the previous editable record and pager totals when a new search starts",()=>{
  const previous=loaded();
  expect(studentRegisterCanUse(previous,0,alice.id)).toBe(true);
  // A captured row callback from the old render is invalid before React commits.
  expect(studentRegisterCanUse(previous,1,alice.id)).toBe(false);
  const pending=studentRegisterReducer(previous,{type:"start",revision:1});
  expect(pending).toMatchObject({status:"loading",rows:[],count:0});
  expect(studentRegisterCanUse(pending,1,alice.id)).toBe(false);
 });
 it("keeps all old records and counts absent after an interrupted search",()=>{
  const pending=studentRegisterReducer(loaded(),{type:"start",revision:1});
  const failed=studentRegisterReducer(pending,{type:"failure",revision:1,error:"Unable to load"});
  expect(failed).toEqual({revision:1,status:"failed",rows:[],count:0,error:"Unable to load"});
  expect(studentRegisterCanUse(failed,1,alice.id)).toBe(false);
  // A delayed success from the previous query cannot restore it.
  expect(studentRegisterReducer(failed,{type:"success",revision:0,rows:[alice],count:51})).toBe(failed);
 });
 it("recovers only from a successful new request, with current record actions restored",()=>{
  const pending=studentRegisterReducer(loaded(),{type:"start",revision:1});
  const failed=studentRegisterReducer(pending,{type:"failure",revision:1,error:"Unable to load"});
  const retry=studentRegisterReducer(failed,{type:"start",revision:2});
  expect(retry).toMatchObject({status:"loading",error:"",rows:[],count:0});
  const recovered=studentRegisterReducer(retry,{type:"success",revision:2,rows:[bob],count:1});
  expect(studentRegisterCanUse(recovered,2,bob.id)).toBe(true);
  expect(studentRegisterCanUse(recovered,2,alice.id)).toBe(false);
  expect(studentRegisterCanUse(recovered,1,bob.id)).toBe(false);
 });
 it("ignores stale failures and successes across repeated identical search/page contexts",()=>{
  const first=studentRegisterReducer(loaded(),{type:"start",revision:1});
  const second=studentRegisterReducer(first,{type:"start",revision:2});
  const latest=studentRegisterReducer(second,{type:"start",revision:3});
  expect(studentRegisterReducer(latest,{type:"failure",revision:2,error:"stale failure"})).toBe(latest);
  expect(studentRegisterReducer(latest,{type:"success",revision:1,rows:[alice],count:51})).toBe(latest);
  const current=studentRegisterReducer(latest,{type:"success",revision:3,rows:[bob],count:1});
  expect(studentRegisterReducer(current,{type:"failure",revision:1,error:"stale failure"})).toBe(current);
  expect(studentRegisterReducer(current,{type:"start",revision:2})).toBe(current);
  expect(studentRegisterCanUse(current,3,bob.id)).toBe(true);
 });
 it("distinguishes a verified empty search from an unavailable register",()=>{
  const empty=studentRegisterReducer(initialRegisterState<typeof alice>(),{type:"success",revision:0,rows:[],count:0});
  expect(empty.status).toBe("ready");
  expect(studentRegisterCanUse(empty,0,alice.id)).toBe(false);
  const failed=studentRegisterReducer(initialRegisterState<typeof alice>(),{type:"failure",revision:0,error:""});
  expect(failed.status).toBe("failed");
 });
});
