/**
 * An installment percentage is stored as numeric(7,4). Count ten-thousandths
 * of one percentage point; a plan must contain 1–24 valid positive lines and
 * sum to exactly 100.0000%, not a floating-point approximation. Each
 * parsed component is an integer and the total is bounded at 24 million.
 */
export function installmentPercentageUnits(value:unknown):number|null{
 if(typeof value!=="string"||!/^\d{1,3}(?:\.\d{1,4})?$|^\.\d{1,4}$/.test(value))return null;
 const [whole,fraction=""]=value.split(".");
 const scaled=Number(whole||"0")*10000+Number(fraction.padEnd(4,"0"));
 return scaled>0&&scaled<=1000000?scaled:null;
}

export function installmentPlanPercentageSummary(values:readonly unknown[]){
 let total=0;
 for(const value of values){
  const units=installmentPercentageUnits(value);
  if(units===null)return {display:"—",complete:false};
  total+=units;
 }
 return {display:Math.floor(total/10000).toString()+"."+(total%10000).toString().padStart(4,"0")+"%",complete:values.length>=1&&values.length<=24&&total===1000000};
}
