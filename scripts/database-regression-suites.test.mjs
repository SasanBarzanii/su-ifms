import { describe, expect, it } from "vitest";
import { mkdtempSync, mkdirSync, readdirSync, rmSync, writeFileSync } from "node:fs";
import { tmpdir } from "node:os";
import path from "node:path";
import { listDatabaseRegressionSuites } from "./database-regression-suites.mjs";

describe("native SQL regression inventory", () => {
  it("includes every repository SQL suite, including the three formerly omitted files", () => {
    const root = path.resolve("supabase/tests");
    const expected = readdirSync(root).filter((name) => name.endsWith(".sql")).sort();
    const actual = listDatabaseRegressionSuites(root);
    expect(actual).toEqual(expected);
    expect(actual).toEqual(expect.arrayContaining([
      "accounting_record_audit_history.sql",
      "budget_complete_unit_labels.sql",
      "budget_dated_policy_options.sql",
    ]));
  });

  it("automatically discovers future suite names, ignores non-SQL files, and fails closed on an invalid inventory", () => {
    const root = mkdtempSync(path.join(tmpdir(), "sql-regression-inventory-"));
    try {
      expect(() => listDatabaseRegressionSuites(root)).toThrow(/No SQL regression/);
      for (const filename of ["new_module_after_today.sql", "another_module.sql", "README.md"]) {
        writeFileSync(path.join(root, filename), "");
      }
      expect(listDatabaseRegressionSuites(root)).toEqual(["another_module.sql", "new_module_after_today.sql"]);
      mkdirSync(path.join(root, "invalid.sql"));
      expect(() => listDatabaseRegressionSuites(root)).toThrow(/non-file/);
    } finally {
      rmSync(root, { recursive: true, force: true });
    }
  });
});
