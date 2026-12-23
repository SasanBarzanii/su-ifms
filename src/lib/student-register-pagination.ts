export const studentRegisterPageSize=25;

export function studentRegisterPage(raw:string|null){
 if(raw===null)return {page:1,offset:0,limit:studentRegisterPageSize};
 if(!/^[1-9][0-9]*$/.test(raw))return null;
 const page=Number(raw),offset=(page-1)*studentRegisterPageSize;
 if(!Number.isSafeInteger(page)||offset+studentRegisterPageSize>2147483647)return null;
 return {page,offset,limit:studentRegisterPageSize};
}

/** Only letters/numbers/space and ordinary code or name punctuation are inserted into PostgREST filters. */
export const studentRegisterSearch=(raw:string|null)=>(raw??"").replace(/[^\p{L}\p{M}\p{N}\s'-]/gu," ").trim().slice(0,80);
