// A register snapshot belongs to one search/page/refresh revision only.
// Starting a newer read immediately removes the previous actionable evidence.
export type RegisterState<Row extends {id:string}> = {
 revision:number;
 status:"loading"|"ready"|"failed";
 rows:Row[];
 count:number;
 error:string;
};
export type RegisterAction<Row extends {id:string}> =
 | {type:"start";revision:number}
 | {type:"success";revision:number;rows:Row[];count:number}
 | {type:"failure";revision:number;error:string};

export function initialRegisterState<Row extends {id:string}>(revision=0):RegisterState<Row>{
 return {revision,status:"loading",rows:[],count:0,error:""};
}
export function studentRegisterReducer<Row extends {id:string}>(state:RegisterState<Row>,action:RegisterAction<Row>):RegisterState<Row>{
 if(action.type==="start")return action.revision>state.revision?initialRegisterState<Row>(action.revision):state;
 if(action.revision!==state.revision||state.status!=="loading")return state;
 if(action.type==="failure")return {...state,status:"failed",rows:[],count:0,error:action.error};
 return {...state,status:"ready",rows:action.rows,count:action.count,error:""};
}
export function studentRegisterCanUse<Row extends {id:string}>(state:RegisterState<Row>,currentRevision:number,id:string):boolean{
 return state.status==="ready"&&state.revision===currentRevision&&state.rows.some(row=>row.id===id);
}
