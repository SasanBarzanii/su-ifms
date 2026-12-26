import { afterEach, describe, expect, it, vi } from "vitest";
import { createAssetRegisterLoader, type AssetRegisterQuery, type AssetRegisterState } from "./fixed-asset-register";

const january = {date:"2026-01-31",search:"",page:1};
const february = {date:"2026-02-28",search:"",page:1};
function deferred<T>() {
  let resolve!: (data: T) => void;
  let reject!: (error: Error) => void;
  const promise = new Promise<T>((res,rej)=>{resolve=res;reject=rej;});
  return {promise,resolve,reject};
}
function response(query: AssetRegisterQuery, value: string, total=1) {
  return new Response(JSON.stringify({as_of_date:query.date,assets:[{id:"asset-1", accumulated_depreciation:value}],pagination:{page:query.page,page_size:50,total,has_more:query.page*50<total}}));
}
afterEach(()=>vi.unstubAllGlobals());

describe("Fixed asset estimate register request freshness and page navigation",()=>{
  it("ignores a delayed January response after the February selection resolves", async()=>{
    const a=deferred<Response>(),b=deferred<Response>();
    const fetch=vi.fn().mockReturnValueOnce(a.promise).mockReturnValueOnce(b.promise);
    vi.stubGlobal("fetch",fetch);
    const states: AssetRegisterState[]=[];
    const runner=createAssetRegisterLoader(january,state=>states.push(state));
    const old=runner.load(january);const next=runner.load(february);
    // The new date never displays the previously loaded estimates while waiting.
    expect(states.at(-1)).toMatchObject({query:february,assets:[],loading:true});
    expect(fetch.mock.calls[0][1].signal.aborted).toBe(true);
    b.resolve(response(february,"20.00"));await next;
    a.resolve(response(january,"10.00"));await old;
    expect(states.at(-1)).toMatchObject({query:february,assets:[{accumulated_depreciation:"20.00"}],loading:false,error:""});
  });

  it("ignores a stale failure and refreshes the actual latest search/page instead of an old render's selection",async()=>{
    const a=deferred<Response>(),b=deferred<Response>();
    const page21={date:february.date,search:"LAB",page:21};
    const fetch=vi.fn().mockReturnValueOnce(a.promise).mockReturnValueOnce(b.promise).mockResolvedValueOnce(response(page21,"30.00",1001));
    vi.stubGlobal("fetch",fetch);
    const states: AssetRegisterState[]=[];
    const runner=createAssetRegisterLoader(january,s=>states.push(s));
    const old=runner.load(january);const latest=runner.load(page21);
    b.resolve(response(page21,"20.00",1001));await latest;
    a.reject(new Error("old request failed"));await old;
    expect(states.at(-1)).toMatchObject({query:page21,error:"",loading:false,pagination:{total:1001,page:21,has_more:false}});
    // A create/edit/lifecycle completion uses no explicit query argument; it refreshes page 21.
    await runner.load();
    expect(fetch.mock.calls[2][0]).toBe("/api/assets?as_of_date=2026-02-28&q=LAB&page=21");
    expect(states.at(-1)).toMatchObject({assets:[{accumulated_depreciation:"30.00"}]});
  });

  it("does not display mismatched date data or allow an invalidated load to publish",async()=>{
    const a=deferred<Response>();
    vi.stubGlobal("fetch",vi.fn().mockResolvedValueOnce(response(january,"10.00")).mockReturnValueOnce(a.promise));
    const publish=vi.fn();const runner=createAssetRegisterLoader(february,publish);
    await runner.load(february);
    expect(publish.mock.calls.at(-1)?.[0]).toMatchObject({query:february,loading:false,assets:[],error:"Unable to retrieve fixed assets."});
    const old=runner.load(january);runner.invalidate();a.resolve(response(january,"10.00"));await old;
    expect(publish.mock.calls.at(-1)?.[0]).toMatchObject({query:january,assets:[],loading:true});
  });
});
