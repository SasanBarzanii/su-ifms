import { describe, expect, it } from "vitest";
import { mkdtempSync, mkdirSync, readdirSync, readFileSync, rmSync, symlinkSync, writeFileSync } from "node:fs";
import { tmpdir } from "node:os";
import path from "node:path";
import { listDatabaseRegressionSuites, stageDatabaseRegressionSuites } from "./database-regression-suites.mjs";

describe("native SQL regression inventory", () => {
  it("includes every repository SQL suite, the three formerly omitted suites, and the nested uppercase regression", () => {
    const root = path.resolve("supabase/tests");
    // Independently enumerate recursively using the Node built-in API.
    const expected = readdirSync(root, { recursive: true })
      .filter((name) => /\.sql$/i.test(name)).map((name) => name.split(path.sep).join("/")).sort();
    const actual = listDatabaseRegressionSuites(root);
    expect(actual).toEqual(expected);
    expect(actual).toEqual(expect.arrayContaining([
      "accounting_record_audit_history.sql",
      "budget_complete_unit_labels.sql",
      "budget_dated_policy_options.sql",
      "ci/public_table_rls.SQL",
    ]));
  });

  it("discovers and stages future nested and mixed-case SQL suites without basename collisions", () => {
    const root = mkdtempSync(path.join(tmpdir(), "sql-regression-inventory-"));
    try {
      const source = path.join(root, "source");
      const destination = path.join(root, "staged");
      mkdirSync(source);
      expect(() => listDatabaseRegressionSuites(source)).toThrow(/No SQL regression/);
      const fixtures = [
        ["synthetic_new.sql", "SELECT 1;"],
        ["nested/new.sql", "SELECT 2;"],
        ["case.SQL", "SELECT 3;"],
        ["nested/case.SQL", "SELECT 4;"],
        ["nested/deep/other.SqL", "SELECT 5;"],
        [".additional/hidden.sql", "SELECT 6;"],
        ["README.md", "Documentation only"],
      ];
      for (const [relative, content] of fixtures) {
        const file = path.join(source, relative);
        mkdirSync(path.dirname(file), { recursive: true });
        writeFileSync(file, content);
      }
      const expected = fixtures.filter(([name]) => /\.sql$/i.test(name)).map(([name]) => name).sort();
      const names = listDatabaseRegressionSuites(source);
      expect(names).toEqual(expected);
      stageDatabaseRegressionSuites(source, destination, names);
      expect(listDatabaseRegressionSuites(destination)).toEqual(expected);
      for (const [relative, content] of fixtures.filter(([name]) => /\.sql$/i.test(name))) {
        expect(readFileSync(path.join(destination, relative), "utf8")).toBe(content);
      }
      writeFileSync(path.join(destination, "unexpected.sql"), "SELECT 7;");
      expect(() => stageDatabaseRegressionSuites(source, destination, names)).toThrow(/does not match/);
    } finally {
      rmSync(root, { recursive: true, force: true });
    }
  });

  it("fails explicitly for a directory masquerading as SQL or a linked directory that could conceal suites", () => {
    const root = mkdtempSync(path.join(tmpdir(), "sql-regression-inventory-"));
    try {
      writeFileSync(path.join(root, "regular.sql"), "SELECT 1;");
      mkdirSync(path.join(root, "invalid.SQL"));
      expect(() => listDatabaseRegressionSuites(root)).toThrow(/unsupported non-file/);
      rmSync(path.join(root, "invalid.SQL"), { recursive: true });
      mkdirSync(path.join(root, "actual"));
      symlinkSync(path.join(root, "actual"), path.join(root, "hidden_link"), "junction");
      expect(() => listDatabaseRegressionSuites(root)).toThrow(/unsupported non-file/);
    } finally {
      rmSync(root, { recursive: true, force: true });
    }
  });
});
