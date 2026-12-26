import {describe,expect,it} from "vitest";
import {createDatedOptionRequests} from "./dated-option-requests";

describe("independently scoped dated option requests",()=>{
 it("ignores late successes and failures for the same form, without invalidating other forms",async()=>{
  const requests=createDatedOptionRequests<"program"|"award"|"payment">();
  const accepted:string[]=[];
  let resolveOlder!:()=>void;
  const older=new Promise<void>(resolve=>resolveOlder=resolve);
  const old=requests.begin("program");
  const task=older.then(()=>{if(old())accepted.push("old program");});
  const award=requests.begin("award");
  const next=requests.begin("program");
  if(next())accepted.push("latest program");
  if(award())accepted.push("award");
  resolveOlder();await task;
  expect(accepted).toEqual(["latest program","award"]);
  expect(old()).toBe(false);
  expect(requests.begin("payment")()).toBe(true);
  expect(next()).toBe(true);
 });
 it("distinguishes separate requests even if the date eventually becomes the same",()=>{
  const requests=createDatedOptionRequests<"payment">();
  const initial=requests.begin("payment"),middle=requests.begin("payment"),replacement=requests.begin("payment");
  expect(initial()).toBe(false);expect(middle()).toBe(false);expect(replacement()).toBe(true);
 });
});
