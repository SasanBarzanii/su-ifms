import { describe,expect,it,vi } from "vitest";
import { registryPage, registryMeta, registrySearch, fetchRegistryOptions } from "./operational-registry";
describe("operational registry pages",()=>{
 it("accesses older records without a hidden 500/1000 record cap",()=>{expect(registryPage(new Request("http://test.invalid?page=22"))).toMatchObject({page:22,offset:1050,end:1099});expect(registryMeta(22,1051,1)).toEqual({page:22,page_size:50,total:1051,has_more:false});});
 it("rejects invalid and excessively large offsets",()=>{for(const value of ["0","-1","2.2","999999999999"])expect(registryPage(new Request("http://test.invalid?page="+value))).toBeNull();});
 it("keeps ordinary multilingual search terms without PostgREST separators",()=>{expect(registrySearch(new URLSearchParams({q:"سۆران,) OR %"}))).toBe("سۆران OR");});
 it("loads selectable older records through every page",async()=>{
    const original=globalThis.fetch;
    const items=Array.from({length:1051},(_,i)=>i);
    const fn=vi.fn().mockImplementation(async (url:string)=>{
      const page=Number(new URL(url,"http://localhost").searchParams.get("page"));
      const rows=items.slice((page-1)*50,page*50);
      return new Response(JSON.stringify({items:rows,pagination:registryMeta(page,items.length,rows.length)}));
    });
    globalThis.fetch=fn;
    try{
      expect(await fetchRegistryOptions<number>("/api/test?q=one","items")).toEqual(items);
      expect(fn).toHaveBeenCalledTimes(22);
      expect(fn.mock.calls[21][0]).toBe("/api/test?q=one&page=22");
    }finally{globalThis.fetch=original}
  });
  it("rejects missing or inconsistent pagination and incomplete pages",async()=>{
    const original=globalThis.fetch;
    const items=Array.from({length:50},(_,i)=>i);
    try{
      globalThis.fetch=vi.fn().mockResolvedValueOnce(new Response(JSON.stringify({items})));
      await expect(fetchRegistryOptions<number>("/api/test","items")).rejects.toThrow("Unable to load registry options.");
      globalThis.fetch=vi.fn().mockResolvedValueOnce(new Response(JSON.stringify({items,pagination:registryMeta(1,1001,50)})))
        .mockResolvedValueOnce(new Response(JSON.stringify({items:[],pagination:registryMeta(2,1001,0)})));
      await expect(fetchRegistryOptions<number>("/api/test","items")).rejects.toThrow("Unable to load registry options.");
    }finally{globalThis.fetch=original}
  });
});
