import {describe,expect,it} from "vitest";
import {isValidAcademicYear,isValidIsoDate,validateEnrollment,validateStudentCreate,validateStudentUpdate} from "./student-finance-validation";
const base={student_number:"SU-2026-001",full_name:"Ari Ahmad",full_name_ku:"ئاری ئەحمەد",full_name_ar:"آري أحمد",email:"ari@example.invalid",phone:"+9647500000000",admission_date:"2026-09-01",academic_year:"2026-2027",faculty_name:"Faculty of Science",department_name:"Computer Science",study_level:"Bachelor's",study_mode:"parallel",enrollment_start_date:"2026-09-15",is_current:true};
describe("student finance validation",()=>{
 it("accepts a student with an initial enrollment",()=>{expect(validateStudentCreate(base).data?.student_number).toBe("SU-2026-001");});
 it("normalizes empty optional values to null",()=>{expect(validateStudentCreate({...base,email:"",phone:""}).data?.email).toBeNull();});
 it("rejects unsupported or client-controlled fields",()=>{expect(validateStudentCreate({...base,archived_at:null}).error).toMatch(/Unsupported/);});
 it("rejects invalid email",()=>{expect(validateStudentCreate({...base,email:"bad-email"}).data).toBeNull();});
 it("rejects invalid calendar dates",()=>{expect(isValidIsoDate("2026-02-30")).toBe(false);});
 it("accepts consecutive academic years",()=>{expect(isValidAcademicYear("2026-2027")).toBe(true);});
 it("rejects non-consecutive academic years",()=>{expect(isValidAcademicYear("2026-2028")).toBe(false);});
 it("rejects unsupported study modes",()=>{expect(validateStudentCreate({...base,study_mode:"online"}).data).toBeNull();});
 it("rejects empty student names",()=>{expect(validateStudentCreate({...base,full_name:" "}).data).toBeNull();});
 it("rejects more than the allowed student number length",()=>{expect(validateStudentCreate({...base,student_number:"S".repeat(51)}).data).toBeNull();});
 it("accepts valid identity updates",()=>{expect(validateStudentUpdate({student_number:"SU-1",full_name:"Ari",full_name_ku:null,full_name_ar:null,email:null,phone:null,admission_date:"2026-09-01"}).data?.full_name).toBe("Ari");});
 it("rejects empty updates and protected fields",()=>{expect(validateStudentUpdate({archived_at:null}).error).toBeTruthy();});
 it("accepts a closed historical enrollment",()=>{expect(validateEnrollment({academic_year:"2026-2027",faculty_name:"Science",department_name:"Computer Science",study_level:"Bachelor's",study_mode:"parallel",enrollment_start_date:"2026-09-15",enrollment_end_date:"2027-06-30",is_current:false}).data?.is_current).toBe(false);});
 it("rejects an enrollment end date before its start date",()=>{expect(validateEnrollment({academic_year:"2026-2027",faculty_name:"Science",department_name:"Computer Science",study_level:"Bachelor's",study_mode:"parallel",enrollment_start_date:"2026-09-15",enrollment_end_date:"2026-09-01"}).data).toBeNull();});
});
