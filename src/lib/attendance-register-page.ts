export const attendanceRegisterPageSize=50;
export function attendanceRegisterPage(request?:Request,key="page"){
 const raw=request?new URL(request.url).searchParams.get(key)??"1":"1";
 if(!/^[1-9]\d{0,4}$/.test(raw)||Number(raw)>20000)return null;
 const page=Number(raw),offset=(page-1)*attendanceRegisterPageSize;
 return {page,offset,end:offset+attendanceRegisterPageSize};
}
