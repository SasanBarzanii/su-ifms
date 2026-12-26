/** Independent request sequences per form. An earlier completion (including
 * failure) is never authoritative after a newer request begins, even for the
 * same date or when an operator returns to a date previously selected. */
export function createDatedOptionRequests<Target extends string>() {
 const latest=new Map<Target,number>();
 return {
  begin(target:Target) {
   const version=(latest.get(target)??0)+1;
   latest.set(target,version);
   return ()=>latest.get(target)===version;
  },
 };
}
