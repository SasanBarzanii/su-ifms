import { isValidElement, type ComponentProps, type ReactElement, type ReactNode } from "react";
import { afterEach, beforeEach, describe, expect, it, vi } from "vitest";

// Drive the actual client event handlers and persistence hooks without a DOM dependency.
const { hooks, locale } = vi.hoisted(() => ({ hooks: { values: [] as unknown[], index: 0 }, locale: { language: "EN" as "EN" | "KU" | "AR" } }));
vi.mock("react", async (importOriginal) => {
  const actual = await importOriginal<typeof import("react")>();
  return {
    ...actual,
    useState: (initial?: unknown) => {
      const index = hooks.index++;
      if (!(index in hooks.values)) hooks.values[index] = typeof initial === "function" ? initial() : initial;
      return [hooks.values[index], (next: unknown) => {
        hooks.values[index] = typeof next === "function" ? next(hooks.values[index]) : next;
      }];
    },
    useRef: (initial: unknown) => {
      const index = hooks.index++;
      if (!(index in hooks.values)) hooks.values[index] = { current: initial };
      return hooks.values[index];
    },
    useCallback: (callback: unknown) => callback,
    useEffect: () => {},
  };
});
vi.mock("@/components/accounting-ui-language", async (importOriginal) => {
  const actual = await importOriginal<typeof import("@/components/accounting-ui-language")>();
  return { ...actual, useAccountingUi: () => ({ language: locale.language, t: (message: string) => actual.accountingText(message, locale.language) }) };
});

import BudgetManagementPanel, { BudgetManagementRegister } from "./budget-management-panel";
import BudgetWorkflowPanel from "./budget-workflow-panel";
import PlannedBudgetPanel, { PlannedBudgetRegister } from "./planned-budget-panel";

type Props = Record<string, unknown> & { children?: ReactNode; onClick?: () => unknown; onSubmit?: (event: {preventDefault: () => void}) => unknown; onChange?: (event: {target: {value: string}}) => void };
function elements(node: ReactNode, tag: unknown): ReactElement<Props>[] {
  if (Array.isArray(node)) return node.flatMap(n => elements(n, tag));
  if (!isValidElement<Props>(node)) return [];
  return [...(node.type === tag ? [node] : []), ...elements(node.props.children, tag)];
}
function button(node: ReactNode, title: string) { return elements(node, "button").find(element => element.props.children === title); }
function register(node: ReactNode) { return elements(node, BudgetManagementRegister)[0].props as unknown as ComponentProps<typeof BudgetManagementRegister>; }
function view() { hooks.index = 0; return BudgetManagementPanel({canView:true, canEdit:true}); }
function planned() { hooks.index = 0; return PlannedBudgetPanel({canView:true}); }
function workflow() { hooks.index = 0; return BudgetWorkflowPanel({language:locale.language, permissions:["budget.view", "budget.edit", "budget.approve"]}); }
const line = (year: number, id = `line-${year}`) => ({ id, financial_year: year, account_id: "account-1", account_code: "6100", account_name: "Test supplies", planned_amount: "123.45" });
const response = (year: number, id?: string, page=1) => Response.json({ planned_budget_lines:[line(year,id)], pagination:{page,page_size:50,total:100,has_more:page===1} });
function deferred() {
  let resolve!: (response: Response) => void;
  const promise = new Promise<Response>(done => { resolve = done; });
  return { promise, resolve };
}
async function settle() { for(let n=0;n<30;n++) await Promise.resolve(); }
let request: ReturnType<typeof vi.fn>;
beforeEach(() => {
  hooks.index=0; hooks.values=[]; locale.language="EN";
  request=vi.fn(); vi.stubGlobal("fetch", request);
});
afterEach(() => vi.unstubAllGlobals());

describe("Budget register request evidence", () => {
  it("rejects late prior-year results and targets only the current selected allocation", async () => {
    const delayed = deferred(), fresh = deferred();
    request.mockReturnValueOnce(delayed.promise).mockReturnValueOnce(fresh.promise);
    register(view()).onFilter!("2026", "");
    expect(register(view()).lines).toHaveLength(0);
    register(view()).onFilter!("2027", "");
    expect(request.mock.calls[0][1].signal.aborted).toBe(true);
    fresh.resolve(response(2027)); await settle();
    expect(register(view()).lines.map(row=>row.id)).toEqual(["line-2027"]);
    delayed.resolve(response(2026)); await settle();
    expect(register(view()).lines.map(row=>row.id)).toEqual(["line-2027"]);
    request.mockResolvedValueOnce(Response.json({success:true})).mockResolvedValueOnce(response(2027));
    await register(view()).onEdit("line-2027","200.00");
    expect(JSON.parse(request.mock.calls[2][1].body)).toEqual({id:"line-2027",planned_amount:"200.00"});
    expect(request.mock.calls[3][0]).toContain("financial_year=2027");
  });

  it.each(["rejected response", "transport rejection"])("clears the rows, pagination, and captured edit on a failed newer search (%s)", async failure => {
    request.mockResolvedValueOnce(response(2026)); register(view()).onFilter!("2026", ""); await settle();
    const previous = register(view());
    expect(previous.lines).toHaveLength(1);
    if(failure === "transport rejection") request.mockRejectedValueOnce(new Error("transport internals"));
    else request.mockResolvedValueOnce(Response.json({error:"A valid account filter is required."}, {status:400}));
    previous.onFilter!("2027", "invalid");
    expect(register(view()).lines).toHaveLength(0);
    await expect(previous.onEdit("line-2026","100")).rejects.toThrow();
    await settle();
    expect(register(view())).toMatchObject({lines:[],canEdit:false,loading:false});
    expect(register(view()).pagination).toBeUndefined();
    expect(register(view()).error).toMatch(/valid account filter|Unable to load budget allocations/);
    expect(request).toHaveBeenCalledTimes(2);
  });

  it("does not mistake a request for another year for valid result evidence", async () => {
    request.mockResolvedValueOnce(response(2026)); register(view()).onFilter!("2027", ""); await settle();
    expect(register(view())).toMatchObject({lines:[],canEdit:false,error:"Unable to load budget allocations."});
  });

  it("invalidates a captured edit even when the refreshed register contains the same ID", async () => {
    request.mockResolvedValueOnce(response(2026)); register(view()).onFilter!("2026", ""); await settle();
    const previous = register(view());
    request.mockResolvedValueOnce(response(2026)); previous.onRefresh(); await settle();
    expect(register(view()).lines).toHaveLength(1);
    await expect(previous.onEdit("line-2026","100")).rejects.toThrow();
    expect(request).toHaveBeenCalledTimes(2);
  });

  it.each(["network failure", "invalid JSON", "server error"])("reports an interrupted save and disables stale editing (%s)", async failure => {
    request.mockResolvedValueOnce(response(2026)); register(view()).onFilter!("2026", ""); await settle();
    const previous = register(view());
    if(failure === "network failure") request.mockRejectedValueOnce(new Error("transport internals"));
    else if(failure === "invalid JSON") request.mockResolvedValueOnce(new Response("not json"));
    else request.mockResolvedValueOnce(Response.json({error:"Unable to update the budget allocation."},{status:500}));
    await expect(previous.onEdit("line-2026","200.00")).rejects.toThrow();
    const failureView = register(view());
    expect(failureView).toMatchObject({error:"Unable to confirm allocation update. Refresh the register before trying again.",lines:[],canEdit:false,mutating:false});
    await expect(previous.onEdit("line-2026","200.00")).rejects.toThrow();
    expect(request).toHaveBeenCalledTimes(2);
    request.mockResolvedValueOnce(response(2026)); failureView.onRefresh(); await settle();
    expect(register(view())).toMatchObject({error:"",canEdit:true});
  });

  it("serializes a pending save and prevents captured filters from changing its target", async () => {
    request.mockResolvedValueOnce(response(2026)); register(view()).onFilter!("2026", ""); await settle();
    const previous = register(view()), saving = deferred();
    request.mockReturnValueOnce(saving.promise).mockResolvedValueOnce(response(2026));
    const result=previous.onEdit("line-2026","345.00");
    previous.onFilter!("2027", "");
    await expect(previous.onEdit("line-2026","400.00")).rejects.toThrow();
    expect(request).toHaveBeenCalledTimes(2);
    saving.resolve(Response.json({success:true})); await result;
    expect(request.mock.calls[2][0]).toContain("financial_year=2026");
  });

  it.each([["EN","Edit amount","Planned amount for"],["KU","دەستکاریکردنی بڕ","بڕی پلاندانراو بۆ"],["AR","تعديل المبلغ","المبلغ المخطط للحساب"]] as const)("localizes the accessible amount input label in %s", (language,edit,amount) => {
    locale.language=language;
    const props = { lines:[line(2026)], loading:false,error:"",canView:true,canEdit:true,onRefresh:vi.fn(),onEdit:vi.fn() };
    const rowView=()=>{hooks.index=0;return BudgetManagementRegister(props);};
    button(rowView(),edit)!.props.onClick!();
    const input = elements(rowView(),"input").find(element=>element.props.inputMode==="decimal");
    expect(input?.props["aria-label"]).toBe(`${amount} 6100`);
  });
});

describe("Other Budget reads", () => {
  it("clears previous Planned Budget rows after a failed replacement page and ignores late results", async () => {
    const prior=deferred();
    request.mockReturnValueOnce(prior.promise).mockResolvedValueOnce(Response.json({}, {status:500}));
    const getProps=()=>elements(planned(),PlannedBudgetRegister)[0].props as unknown as ComponentProps<typeof PlannedBudgetRegister>;
    getProps().onPage!(2); getProps().onPage!(3); await settle();
    expect(getProps()).toMatchObject({lines:[],pagination:undefined});
    prior.resolve(response(2026,undefined,2)); await settle();
    expect(getProps()).toMatchObject({lines:[],pagination:undefined});
  });

  it("removes workflow decisions and submission evidence on a failed same-year refresh", async () => {
    const data={actor:"maker", allocations:[], currency_options:["IQD"], units:[], events:[], requests:[{id:"request",action:"allocate", effective_date:"2026-12-01",reference:"TEST",approval_action:"approve",decision:null,created_by:"other",policy_version:1,account_code:"100",amount:"10",currency:"IQD"}]};
    const accounts={accounts:[],pagination:{page:1,page_size:50,total:0,has_more:false}};
    request.mockResolvedValueOnce(Response.json(data)).mockResolvedValueOnce(Response.json(accounts));
    const submitLoad=()=>elements(workflow(),"form")[0].props.onSubmit!({preventDefault(){}});
    submitLoad(); await settle();
    expect(button(workflow(),"Approve")).toBeDefined();
    const staleDecision = elements(workflow(),"form").at(-1)?.props.onSubmit;
    request.mockResolvedValueOnce(Response.json({}, {status:500})).mockResolvedValueOnce(Response.json(accounts));
    submitLoad();
    expect(button(workflow(),"Approve")).toBeUndefined();
    await settle(); expect(button(workflow(),"Approve")).toBeUndefined();
    staleDecision?.({preventDefault(){}});
    expect(request).toHaveBeenCalledTimes(4);
  });

  it.each(["acknowledged", "lost response", "malformed success"])("separates decision confirmation from replacement-read evidence (%s)", async outcome => {
    const id="00877123-5d9a-428a-bbee-74c1b107d272";
    const data={actor:"maker",allocations:[],currency_options:["IQD"],units:[],events:[],requests:[{id,action:"allocate",effective_date:"2026-12-01",reference:"TEST",approval_action:"approve",decision:null,created_by:"other",policy_version:1,account_code:"100",amount:"10",currency:"IQD"}]};
    request.mockResolvedValueOnce(Response.json(data)).mockResolvedValueOnce(Response.json({accounts:[],pagination:{page:1,page_size:50,total:0,has_more:false}}));
    elements(workflow(),"form")[0].props.onSubmit!({preventDefault(){}}); await settle();
    class SyntheticButton { value="approved"; }
    vi.stubGlobal("HTMLButtonElement",SyntheticButton);
    vi.stubGlobal("FormData",class { get(name:string) { return name === "reference" ? "Approval TEST" : null; } });
    const action=elements(workflow(),"form").at(-1)?.props.onSubmit;
    if(outcome === "acknowledged") request.mockResolvedValueOnce(Response.json({id})).mockResolvedValueOnce(Response.json({}, {status:500}));
    else if(outcome === "lost response") request.mockRejectedValueOnce(new Error("transport internals"));
    else request.mockResolvedValueOnce(Response.json({}));
    const decisionEvent={preventDefault(){},nativeEvent:{submitter:new SyntheticButton()},currentTarget:{}};
    action?.(decisionEvent); await settle();
    expect(button(workflow(),"Approve")).toBeUndefined();
    const copy=elements(workflow(),"p").map(p=>p.props.children);
    if(outcome === "acknowledged") {
      expect(copy).toContain("Budget decision recorded.");
      expect(copy).toContain("The budget operation could not be completed.");
      expect(request).toHaveBeenCalledTimes(4);
    } else {
      expect(copy).not.toContain("Budget decision recorded.");
      expect(copy).toContain("The outcome could not be confirmed. Load the selected fiscal year and verify the register before trying again.");
      expect(request).toHaveBeenCalledTimes(3);
    }
  });

});
