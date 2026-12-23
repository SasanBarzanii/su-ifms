import { describe,expect,it,vi } from "vitest";
import { registryPage, registryMeta, registrySearch, fetchRegistryOptions } from "./operational-registry";
describe("operational registry pages",()=>{
 it("accesses older records without a hidden 500/1000 record cap",()=>{expect(registryPage(new Request("http://test.invalid?page=22"))).toMatchObject({page:22,offset:1050,end:1099});expect(registryMeta(22,1051,1)).toEqual({page:22,page_size:50,total:1051,has_more:false});});
 it("rejects invalid and excessively large offsets",()=>{for(const value of ["0","-1","2.2","999999999999"])expect(registryPage(new Request("http://test.invalid?page="+value))).toBeNull();});
 it("keeps ordinary multilingual search terms without PostgREST separators",()=>{expect(registrySearch(new URLSearchParams({q:"سۆران,) OR %"}))).toBe("سۆران OR");});
 it("loads selectable older records through every page",async()=>{const original=globalThis.fetch;const fn=vi.fn().mockResolvedValueOnce(new Response(JSON.stringify({items:[1,2],pagination:{page:1,has_more:true}}))).mockResolvedValueOnce(new Response(JSON.stringify({items:[3],pagination:{page:2,has_more:false}})));globalThis.fetch=fn;try{expect(await fetchRegistryOptions<number>("/api/test?q=one","items")).toEqual([1,2,3]);expect(fn.mock.calls[1][0]).toBe("/api/test?q=one&page=2")}finally{globalThis.fetch=original}});
});
