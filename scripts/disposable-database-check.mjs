import { execFileSync } from "node:child_process";
import { mkdtempSync, mkdirSync, readFileSync, readdirSync, rmSync, writeFileSync, copyFileSync, accessSync, constants } from "node:fs";
import { createServer } from "node:net";
import os from "node:os";
import path from "node:path";
import { randomBytes } from "node:crypto";

const repoRoot = process.cwd();
const installedSupabaseExecutable = process.env.SUPABASE_CLI || (() => {
  for (const entry of (process.env.PATH || "").split(path.delimiter)) {
    const candidate = path.join(entry, process.platform === "win32" ? "supabase.exe" : "supabase");
    try { accessSync(candidate, constants.X_OK); return candidate; } catch {}
  }
  return null;
})();
// CI and Codespaces may provide the CLI through npm's ephemeral package cache.
// Invoke that pinned package directly as a child process rather than adding a
// project dependency or relying on npm exec to mutate this process's PATH.
const supabaseCommand = installedSupabaseExecutable || (process.platform === "win32" ? "npm.cmd" : "npm");
const supabasePrefix = installedSupabaseExecutable ? [] : ["exec", "--yes", "--package=supabase@3.0.0", "--", "supabase"];
const migrationsRoot = path.join(repoRoot, "supabase", "migrations");
const testsRoot = path.join(repoRoot, "supabase", "tests");
const migrationFiles = readdirSync(migrationsRoot).filter((name) => name.endsWith(".sql")).sort();
if (!migrationFiles.length) throw new Error("No migration files were found.");

const runId = (process.env.GITHUB_RUN_ID || "local").replace(/[^a-zA-Z0-9-]/g, "-").toLowerCase();
const attempt = (process.env.GITHUB_RUN_ATTEMPT || "1").replace(/[^0-9]/g, "") || "1";
const nonce = randomBytes(4).toString("hex");
const project = ("su-ifms-r1r2-" + runId + "-" + attempt + "-" + nonce).slice(0, 55);
const tempRoot = mkdtempSync(path.join(os.tmpdir(), project + "-"));
const supabaseDir = path.join(tempRoot, "supabase");
const tempMigrations = path.join(supabaseDir, "migrations");
const tempTests = path.join(supabaseDir, "tests");
mkdirSync(tempMigrations, { recursive: true });
mkdirSync(tempTests, { recursive: true });

function run(command, args, options = {}) {
  try {
    return {
      ok: true,
      output: execFileSync(command, args, {
        cwd: repoRoot,
        input: options.input,
        encoding: "utf8",
        stdio: [options.input === undefined ? "ignore" : "pipe", "pipe", "pipe"],
        env: process.env,
      }),
    };
  } catch (error) {
    if (options.allowFailure) return { ok: false, output: "" };
    if (options.safeFailureDetails && error.stderr) {
      const details = Buffer.from(error.stderr).toString("utf8").trim().split(/\r?\n/).slice(-18).join("\n");
      throw new Error((options.label || command) + " failed (exit " + (error.status || "unknown") + "):\n" + details);
    }
    throw new Error((options.label || command) + " failed (exit " + (error.status || "unknown") + "); details withheld from CI output.");
  }
}

function dockerNames(args) {
  return run("docker", args, { label: "Docker inventory" }).output.trim().split(/\r?\n/).filter(Boolean);
}

function verifyNoPriorResources() {
  const containers = dockerNames(["ps", "-aq", "--filter", "label=com.supabase.cli.project=" + project]);
  const volumes = dockerNames(["volume", "ls", "-q", "--filter", "label=com.supabase.cli.project=" + project]);
  const networks = dockerNames(["network", "ls", "-q", "--filter", "label=com.docker.compose.project=" + project]);
  if (containers.length || volumes.length || networks.length) throw new Error("Unique disposable project identity already exists; refusing startup.");
  for (const name of ["supabase_db_" + project, "supabase_storage_" + project, "supabase_pg_meta_" + project]) {
    if (dockerNames(["volume", "ls", "-q", "--filter", "name=^" + name + "$"]).length) {
      throw new Error("A project-named Docker volume already exists; refusing startup.");
    }
  }
}

function ownedContainers() {
  const ids = dockerNames(["ps", "-aq", "--filter", "label=com.supabase.cli.project=" + project]);
  for (const id of ids) {
    const label = run("docker", ["inspect", "--format", "{{index .Config.Labels \"com.supabase.cli.project\"}}", id]).output.trim();
    if (label !== project) throw new Error("Container ownership check failed; cleanup is disabled.");
  }
  return ids;
}

function cleanupOwnedResources() {
  for (const id of ownedContainers()) run("docker", ["rm", "-f", id], { label: "Owned container cleanup" });
  const volumes = dockerNames(["volume", "ls", "-q", "--filter", "label=com.supabase.cli.project=" + project]);
  for (const id of volumes) {
    const label = run("docker", ["volume", "inspect", "--format", "{{index .Labels \"com.supabase.cli.project\"}}", id]).output.trim();
    if (label !== project) throw new Error("Volume ownership check failed; cleanup is disabled.");
    run("docker", ["volume", "rm", id], { label: "Owned volume cleanup" });
  }
  const networks = dockerNames(["network", "ls", "-q", "--filter", "label=com.docker.compose.project=" + project]);
  for (const id of networks) {
    const label = run("docker", ["network", "inspect", "--format", "{{index .Labels \"com.docker.compose.project\"}}", id]).output.trim();
    if (label !== project) throw new Error("Network ownership check failed; cleanup is disabled.");
    run("docker", ["network", "rm", id], { label: "Owned network cleanup" });
  }
}

function cli(...args) {
  return run(supabaseCommand, supabasePrefix.concat(args, ["--workdir", tempRoot]), { label: "Supabase " + args[0], safeFailureDetails: true });
}

function psql(container, sql) {
  return run("docker", ["exec", "-i", container, "psql", "-U", "postgres", "-d", "postgres", "-v", "ON_ERROR_STOP=1"], {
    input: sql,
    label: "Disposable database SQL check",
    safeFailureDetails: true,
  });
}

let started = false;
try {
  verifyNoPriorResources();
  let basePort = 44000 + (Number.parseInt(nonce.slice(0, 4), 16) % 12000);
  const ports = [0, 0, 0, 0, 0];
  const available = (port) => new Promise((resolve) => {
    const server = createServer();
    server.once("error", () => resolve(false));
    server.listen(port, "0.0.0.0", () => server.close(() => resolve(true)));
  });
  while (basePort < 64000) {
    const checks = await Promise.all(ports.map((_, index) => available(basePort + index)));
    if (checks.every(Boolean)) break;
    basePort += 5;
  }
  if (basePort >= 64000) throw new Error("No unique disposable port block is available.");

  const cliVersion = run(supabaseCommand, supabasePrefix.concat(["--version"]), { label: "Supabase CLI version" }).output.trim();
  if (!/3\.0\.0/.test(cliVersion)) throw new Error("Supabase CLI 3.0.0 is required for the disposable harness.");
  run(supabaseCommand, supabasePrefix.concat(["init", "--workdir", tempRoot, "--force"]), { label: "Temporary CLI configuration generation" });
  const configPath = path.join(supabaseDir, "config.toml");
  let config = readFileSync(configPath, "utf8");
  config = config.replace(/^project_id\s*=\s*"[^"]+"/m, 'project_id = "' + project + '"');
  config = config.replace(/^(\[api\][\s\S]*?^enabled = )true/m, "$1false");
  config = config.replace(/^(\[api\][\s\S]*?^port = )\d+/m, "$1" + (basePort + 0));
  config = config.replace(/^(\[db\][\s\S]*?^port = )\d+/m, "$1" + (basePort + 1));
  config = config.replace(/^(\[db\][\s\S]*?^shadow_port = )\d+/m, "$1" + (basePort + 2));
  config = config.replace(/^(\[studio\][\s\S]*?^enabled = )true/m, "$1false");
  config = config.replace(/^(\[studio\][\s\S]*?^port = )\d+/m, "$1" + (basePort + 3));
  config = config.replace(/^(\[local_smtp\][\s\S]*?^enabled = )true/m, "$1false");
  config = config.replace(/^(\[local_smtp\][\s\S]*?^port = )\d+/m, "$1" + (basePort + 4));
  config = config.replace(/^(\[db\.migrations\][\s\S]*?^enabled = )true/m, "$1false");
  config = config.replace(/^(\[db\.seed\][\s\S]*?^enabled = )true/m, "$1false");
  writeFileSync(configPath, config);

  for (const name of migrationFiles) copyFileSync(path.join(migrationsRoot, name), path.join(tempMigrations, name));
  for (const name of readdirSync(testsRoot).filter((name) => name.endsWith(".sql"))) copyFileSync(path.join(testsRoot, name), path.join(tempTests, name));

  const exclude = "gotrue,realtime,storage-api,imgproxy,kong,mailpit,postgrest,postgres-meta,studio,edge-runtime,logflare,vector,supavisor";
  started = true;
  cli("start", "--exclude", exclude);
  const containerIds = ownedContainers();
  const dbContainer = "supabase_db_" + project;
  if (containerIds.length !== 1) throw new Error("Disposable startup did not produce exactly one owned database container.");
  const identity = run("docker", ["exec", dbContainer, "psql", "-U", "postgres", "-d", "postgres", "-Atc",
    "select current_database() || '|' || current_setting('server_version') || '|' || current_user"], { label: "Disposable database identity check" }).output.trim();
  if (!identity.startsWith("postgres|17.")) throw new Error("Disposable database identity/version check failed.");
  console.log("DISPOSABLE_DB_CREATED project=" + project + " database=" + identity + " port=" + (basePort + 1));

  const auditVersion = "20261209120000";
  const laterFiles = migrationFiles.filter((name) => name.slice(0, 14) >= auditVersion);
  for (const name of laterFiles) rmSync(path.join(tempMigrations, name));
  config = config.replace(/^(\[db\.migrations\][\s\S]*?^enabled = )false/m, "$1true");
  writeFileSync(configPath, config);
  cli("migration", "up");

  const sentinel = "INSERT INTO public.audit_logs (id,user_id,action,module,table_name,record_id,description,old_values,new_values,ip_address,created_at) VALUES ('aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa',NULL,'PRESERVATION_SENTINEL','local_validation','audit_logs_test','bbbbbbbb-aaaa-4bbb-8aaa-bbbbbbbbbbbb','Synthetic row created before privilege migration','{\"before\":\"full-row-sentinel\"}'::jsonb,'{\"after\":\"full-row-sentinel\"}'::jsonb,'192.0.2.10'::inet,TIMESTAMPTZ '2026-12-10 00:00:00+00');";
  psql(dbContainer, sentinel);
  for (const name of laterFiles) copyFileSync(path.join(migrationsRoot, name), path.join(tempMigrations, name));
  cli("migration", "up");

  const expectedVersions = migrationFiles.map((name) => name.slice(0, 14));
  const ledger = run("docker", ["exec", dbContainer, "psql", "-U", "postgres", "-d", "postgres", "-Atc",
    "SELECT version FROM supabase_migrations.schema_migrations ORDER BY version"], { label: "Exact migration ledger check" }).output.trim().split(/\r?\n/).filter(Boolean);
  if (JSON.stringify(ledger) !== JSON.stringify(expectedVersions)) throw new Error("Exact migration ledger does not match checked-in files.");
  console.log("MIGRATION_LEDGER_PASS versions=" + ledger.length + " staged_from_empty_database=true");

  const testNames = [
    "audit_logs_privilege_hardening.sql",
    "core_permission_catalog.sql",
    "journal_register_pagination.sql",
    "financial_operation_transaction_fences.sql",
    "institutional_policy_typed_values.sql",
    "hr_leave_history_pages.sql",
    "audit_register_scope_and_snapshots.sql",
    "organizational_identity_foundation.sql",
    "planned_budget_read_security.sql",
    "budget_management_security.sql",
    "fixed_assets_security.sql",
    "exchange_rate_pair_ledger.sql",
    "student_finance_security.sql",
    "student_academic_options_integrity.sql",
    "student_grants_security.sql",
    "tuition_installments_security.sql",
    "tuition_fee_schedule_approval_security.sql",
    "tuition_payment_corrections_security.sql",
    "tuition_payment_correction_migration_alignment.sql",
    "settings_users_admin_security.sql",
    "settings_user_review_pagination.sql",
    "institutional_policy_settings_security.sql",
    "institutional_policy_effective_indicators.sql",
    "institutional_policy_import_security.sql",
    "procurement_creation_audit.sql",
    "procurement_supplier_policy_fail_closed.sql",
    "purchase_order_draft_status_hardening.sql",
    "r1_accounting_privileges.sql",
    "r1_accounting_behavior.sql",
    "chart_of_accounts_hierarchy_security.sql",
    "financial_reports_security.sql",
    "general_ledger_rpc_bounds_security.sql",
    "expenses_workflow_security.sql",
    "attendance_scheduling_security.sql",
    "attendance_register_security.sql",
    "attendance_holiday_calendars_security.sql",
  ];
  // Run workforce-to-payroll and the Batch 2 financial regressions on the
  // same migrated database as the existing authorization and ledger tests.
  // Use exact suite families, not every unmanaged SQL file that may be
  // added to the repository for inspection or operator use.
  const workflowTests = readdirSync(tempTests)
    .filter((name) => name === "human_resources_foundation.sql" || name === "reporting_release_verification.sql" || name === "operational_reporting_acceptance.sql" || name === "configurable_statement_workflow.sql" ||
      /^(?:hr_|attendance_|payroll_|workforce_|settled_expense_|expense_correction|procurement_invoice_).*\.sql$/.test(name))
    .sort();
  for (const name of new Set([...testNames, ...workflowTests])) {
    psql(dbContainer, readFileSync(path.join(tempTests, name), "utf8"));
    console.log("SQL_PASS " + name);
  }

  const financialConcurrency = run(process.execPath, [path.join(repoRoot, "scripts", "financial-operation-concurrency-check.mjs"), dbContainer, project], {
    label: "Concurrent financial operation PostgreSQL regression",
    safeFailureDetails: true,
  });
  process.stdout.write(financialConcurrency.output);

  const concurrency = run(process.execPath, [path.join(repoRoot, "scripts", "r1-concurrency-check.mjs"), dbContainer, project], {
    label: "Concurrent R1 PostgreSQL regression",
    safeFailureDetails: true,
  });
  process.stdout.write(concurrency.output);

  const payrollConcurrency = run(process.execPath, [path.join(repoRoot, "scripts", "payroll-concurrency-check.mjs"), dbContainer, project], {
    label: "Concurrent Payroll settlement PostgreSQL regression",
    safeFailureDetails: true,
  });
  process.stdout.write(payrollConcurrency.output);

  const failureVersion = "99999999999999";
  const probePath = path.join(tempMigrations, failureVersion + "_ci_failure_probe.sql");
  writeFileSync(probePath, "SELECT * FROM ci_intentionally_missing_relation;\n");
  const failedApply = run(supabaseCommand, supabasePrefix.concat(["migration", "up", "--workdir", tempRoot]), { allowFailure: true, label: "Synthetic migration failure" });
  if (failedApply.ok) throw new Error("Synthetic invalid migration unexpectedly succeeded.");
  const notRecorded = run("docker", ["exec", dbContainer, "psql", "-U", "postgres", "-d", "postgres", "-Atc",
    "SELECT count(*) FROM supabase_migrations.schema_migrations WHERE version='" + failureVersion + "'"], { label: "Failure ledger assertion" }).output.trim();
  if (notRecorded !== "0") throw new Error("Failed synthetic migration was incorrectly recorded.");
  writeFileSync(probePath, "SELECT 1;\n");
  cli("migration", "up");
  const repaired = run("docker", ["exec", dbContainer, "psql", "-U", "postgres", "-d", "postgres", "-Atc",
    "SELECT count(*) FROM supabase_migrations.schema_migrations WHERE version='" + failureVersion + "'"], { label: "Forward repair assertion" }).output.trim();
  if (repaired !== "1") throw new Error("Corrected synthetic migration was not recorded exactly once.");
  console.log("SYNTHETIC_FAILURE_FORWARD_REPAIR_PASS");
} catch (error) {
  process.stderr.write((error instanceof Error ? error.message : "Disposable database verification failed.") + "\n");
  process.exitCode = 1;
} finally {
  if (started) {
    try {
      cleanupOwnedResources();
      console.log("DISPOSABLE_DB_CLEANUP_PASS project=" + project);
    } catch (error) {
      process.stderr.write("Owned disposable resource cleanup failed; no unverified resource was removed: " + (error instanceof Error ? error.message : "unknown error") + "\n");
      process.exitCode = 1;
    }
  }
  if (process.exitCode === 0 || process.exitCode === undefined) {
    rmSync(tempRoot, { recursive: true, force: true });
  } else {
    process.stderr.write("DISPOSABLE_EVIDENCE_PRESERVED path=" + tempRoot + " project=" + project + "\n");
  }
}
