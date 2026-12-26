import { copyFileSync, lstatSync, mkdirSync, readdirSync } from "node:fs";
import path from "node:path";

// supabase/tests is exclusively the checked-in, rollback-isolated SQL suite
// tree. Recursively discover every SQL file, regardless of extension case or
// module naming. Never silently follow or ignore a link or special file.
export function listDatabaseRegressionSuites(testsRoot) {
  if (!lstatSync(testsRoot).isDirectory()) {
    throw new Error("SQL regression root must be a real directory.");
  }
  const names = [];
  function visit(directory, segments) {
    for (const entry of readdirSync(directory, { withFileTypes: true })) {
      const parts = [...segments, entry.name];
      const relativeName = parts.join("/");
      const isSql = /\.sql$/i.test(entry.name);
      if (entry.isDirectory() && !isSql) {
        visit(path.join(directory, entry.name), parts);
      } else if (entry.isFile()) {
        if (isSql) names.push(relativeName);
      } else {
        throw new Error("SQL regression inventory contains an unsupported non-file entry: " + relativeName);
      }
    }
  }
  visit(testsRoot, []);
  if (!names.length) throw new Error("No SQL regression suites were found.");
  return names.sort();
}

// Keep the discovered relative paths intact in the disposable workspace.
// This also preserves distinct suites with the same basename in two folders.
export function stageDatabaseRegressionSuites(testsRoot, tempTests, names) {
  for (const name of names) {
    const relativeParts = name.split("/");
    const target = path.join(tempTests, ...relativeParts);
    mkdirSync(path.dirname(target), { recursive: true });
    copyFileSync(path.join(testsRoot, ...relativeParts), target);
  }
  const staged = listDatabaseRegressionSuites(tempTests);
  if (JSON.stringify(staged) !== JSON.stringify(names)) {
    throw new Error("Staged SQL regression inventory does not match the discovered inventory.");
  }
}
