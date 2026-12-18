export type StudentStudyMode = "morning" | "parallel" | "evening";
export type StudentCreateInput = {
 student_number:string;full_name:string;full_name_ku:string|null;full_name_ar:string|null;
 email:string|null;phone:string|null;admission_date:string;academic_year:string;
 faculty_name:string;department_name:string;study_level:string;study_mode:StudentStudyMode;
 enrollment_start_date:string;is_current:boolean;
};
export type StudentUpdateInput = Omit<StudentCreateInput,"academic_year"|"faculty_name"|"department_name"|"study_level"|"study_mode"|"enrollment_start_date"|"is_current">;
export type EnrollmentInput = {
 academic_year:string;faculty_name:string;department_name:string;study_level:string;
 study_mode:StudentStudyMode;enrollment_start_date:string;enrollment_end_date:string|null;is_current:boolean;
};
const STUDENT_MODES = ["morning","parallel","evening"] as const;
function object(value:unknown):Record<string,unknown>|null {
 return value!==null&&typeof value==="object"&&!Array.isArray(value)?value as Record<string,unknown>:null;
}
function onlyKeys(value:Record<string,unknown>,allowed:string[]):boolean {
 return Object.keys(value).every(key=>allowed.includes(key));
}
function required(value:unknown,max:number):value is string {
 return typeof value==="string"&&value.trim().length>0&&value.trim().length<=max;
}
function optional(value:unknown,max:number):string|null|undefined {
 if(value===undefined||value===null||value==="")return null;
 return typeof value==="string"&&value.length<=max?value.trim():undefined;
}
export function isValidIsoDate(value:unknown):value is string {
 if(typeof value!=="string"||!/^\d{4}-\d{2}-\d{2}$/.test(value))return false;
 const date=new Date(value+"T00:00:00Z");
 return Number.isFinite(date.getTime())&&date.toISOString().slice(0,10)===value;
}
export function isValidAcademicYear(value:unknown):value is string {
 if(typeof value!=="string"||!/^\d{4}-\d{4}$/.test(value))return false;
 const start=Number(value.slice(0,4)),end=Number(value.slice(5,9));
 return start>=1&&end===start+1;
}
function validEmail(value:string|null):boolean {
 return value===null||(/^[^\s@]+@[^\s@]+\.[^\s@]+$/.test(value)&&value.length<=254);
}
function enrollmentFields(v:Record<string,unknown>):EnrollmentInput|null {
 const academic_year=v.academic_year,faculty_name=v.faculty_name,department_name=v.department_name,study_level=v.study_level,study_mode=v.study_mode,enrollment_start_date=v.enrollment_start_date,is_current=v.is_current===undefined?true:v.is_current;
 const end=v.enrollment_end_date===undefined||v.enrollment_end_date===null||v.enrollment_end_date===""?null:v.enrollment_end_date;
 if(!isValidAcademicYear(academic_year)||!required(faculty_name,200)||!required(department_name,200)||!required(study_level,60)
  ||typeof study_mode!=="string"||!STUDENT_MODES.includes(study_mode as StudentStudyMode)
  ||!isValidIsoDate(enrollment_start_date)||(end!==null&&!isValidIsoDate(end))
  ||(end!==null&&typeof end==="string"&&end<(enrollment_start_date as string))||typeof is_current!=="boolean")return null;
 return {academic_year,faculty_name:faculty_name.trim(),department_name:department_name.trim(),study_level:study_level.trim(),
  study_mode:study_mode as StudentStudyMode,enrollment_start_date,enrollment_end_date:end as string|null,is_current};
}
export function validateStudentCreate(value:unknown):{data:StudentCreateInput|null;error?:string} {
 const v=object(value);if(!v)return {data:null,error:"Invalid student details."};
 const allowed=["student_number","full_name","full_name_ku","full_name_ar","email","phone","admission_date","academic_year","faculty_name","department_name","study_level","study_mode","enrollment_start_date","is_current"];
 if(!onlyKeys(v,allowed))return {data:null,error:"Unsupported student fields were supplied."};
 const student_number=v.student_number,full_name=v.full_name,full_name_ku=optional(v.full_name_ku,200),full_name_ar=optional(v.full_name_ar,200),email=optional(v.email,254),phone=optional(v.phone,50);
 const enrollment=enrollmentFields(v);
 if(!required(student_number,50)||!required(full_name,200)||full_name_ku===undefined||full_name_ar===undefined||email===undefined||phone===undefined
  ||!validEmail(email)||!isValidIsoDate(v.admission_date)||!enrollment)
  return {data:null,error:"Enter a valid student number, name, contact details, admission date and initial enrollment."};
 return {data:{student_number:student_number.trim(),full_name:full_name.trim(),full_name_ku,full_name_ar,email,phone,admission_date:v.admission_date,...enrollment},error:undefined};
}
export function validateStudentUpdate(value:unknown):{data:StudentUpdateInput|null;error?:string} {
 const v=object(value);if(!v)return {data:null,error:"Invalid student details."};
 const allowed=["student_number","full_name","full_name_ku","full_name_ar","email","phone","admission_date"];
 if(!onlyKeys(v,allowed)||Object.keys(v).length===0)return {data:null,error:"Unsupported or empty student update."};
 const student_number=v.student_number,full_name=v.full_name,full_name_ku=optional(v.full_name_ku,200),full_name_ar=optional(v.full_name_ar,200),email=optional(v.email,254),phone=optional(v.phone,50);
 if(!required(student_number,50)||!required(full_name,200)||full_name_ku===undefined||full_name_ar===undefined||email===undefined||phone===undefined
  ||!validEmail(email)||!isValidIsoDate(v.admission_date))return {data:null,error:"Enter valid student identity and contact details."};
 return {data:{student_number:student_number.trim(),full_name:full_name.trim(),full_name_ku,full_name_ar,email,phone,admission_date:v.admission_date}};
}
export function validateEnrollment(value:unknown):{data:EnrollmentInput|null;error?:string} {
 const v=object(value);if(!v)return {data:null,error:"Invalid enrollment details."};
 if(!onlyKeys(v,["academic_year","faculty_name","department_name","study_level","study_mode","enrollment_start_date","enrollment_end_date","is_current"]))
  return {data:null,error:"Unsupported enrollment fields were supplied."};
 const data=enrollmentFields(v);
 if(!data)return {data:null,error:"Enter a consecutive academic year, faculty, department, study level, study mode and valid dates."};
 return {data};
}
