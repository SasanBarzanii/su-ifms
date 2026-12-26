import { readdirSync } from "node:fs";

// supabase/tests is exclusively the checked-in, rollback-isolated SQL suite
// directory. Do not filter by module prefix: new tests must run automatically.
export function listDatabaseRegressionSuites(testsRoot) {
  const entries = readdirSync(testsRoot, { withFileTypes: true });
  const sql = entries.filter((entry) => entry.name.endsWith(".sql"));
  if (sql.some((entry) => !entry.isFile())) {
    throw new Error("SQL regression inventory contains a non-file entry.");
  }
  const names = sql.map((entry) => entry.name).sort();
  if (!names.length) throw new Error("No SQL regression suites were found.");
  return names;
}
