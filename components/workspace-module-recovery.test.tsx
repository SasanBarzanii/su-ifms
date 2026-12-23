import { renderToStaticMarkup } from "react-dom/server";
import { describe, expect, it } from "vitest";
import WorkspaceModuleBoundary, { WorkspaceModuleRecovery } from "./workspace-module-recovery";

describe("module recovery", () => {
  it("keeps the healthy section available", () => {
    expect(renderToStaticMarkup(<WorkspaceModuleBoundary language="EN"><p>Expense register</p></WorkspaceModuleBoundary>)).toContain("Expense register");
  });

  it("shows actionable recovery controls in the active language", () => {
    const arabic = renderToStaticMarkup(<WorkspaceModuleRecovery language="AR" onRetry={() => undefined}/>);
    expect(arabic).toContain('role="alert"');
    expect(arabic).toContain('dir="rtl"');
    expect(arabic).toContain("أعد المحاولة");
    const sorani = renderToStaticMarkup(<WorkspaceModuleRecovery language="KU" onRetry={() => undefined}/>);
    expect(sorani).toContain('lang="ckb"');
    expect(sorani).toContain("دووبارە هەوڵ بدەوە");
  });
});
