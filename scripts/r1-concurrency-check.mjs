import { spawn, spawnSync } from "node:child_process";
import { setTimeout as delay } from "node:timers/promises";

const [container, project] = process.argv.slice(2);
if (!project || !/^su-ifms-r1r2-[a-z0-9-]+$/.test(project) || container !== `supabase_db_${project}`) {
  throw new Error("Usage: node scripts/r1-concurrency-check.mjs <owned-db-container> <disposable-project-id>");
}
const run = (args, input) => {
  const result = spawnSync("docker", args, { input, encoding: "utf8", maxBuffer: 4 * 1024 * 1024 });
  if (result.status !== 0) throw new Error(`Disposable concurrency SQL failed (${result.status}): ${(result.stderr || "").slice(-3000)}`);
  return result.stdout.trim();
};
if (run(["inspect", "--format", '{{index .Config.Labels "com.supabase.cli.project"}}', container]) !== project) {
  throw new Error("Accounting concurrency test database ownership could not be verified.");
}
const sql = (statement, app = "r1-concurrency-control") => run([
  "exec", "-i", container, "psql", "-U", "postgres", "-d", "postgres", "-X", "-q", "-A", "-t", "-v", "ON_ERROR_STOP=1",
  "-c", `SET application_name='${app}'; ${statement}`,
]);
const id = (suffix) => `f6000000-0000-4000-8000-${String(suffix).padStart(12, "0")}`;
const users = { maker: id("000000000001"), approver: id("000000000002") };
const periodA = id("000000000003"), periodB = id("000000000004");
const debit = id("000000000005"), credit = id("000000000006");
const reqA = id("7"), reqB = id("8"), reqC = id("9");
const sameKey = id("11"), diffKeyA = id("12"), diffKeyB = id("13");

function fixtureSql() {
  return `
INSERT INTO public.permissions(module,action,description) VALUES
 ('accounting','create','Synthetic R1 concurrency test'),('accounting','approve','Synthetic R1 concurrency test'),
 ('accounting','view','Synthetic R1 concurrency test'),('accounting','close_period','Synthetic R1 concurrency test'),('accounting','reverse','Synthetic R1 concurrency test')
 ON CONFLICT(module,action) DO NOTHING;
INSERT INTO auth.users(id,aud,role,email,encrypted_password,raw_app_meta_data,raw_user_meta_data,created_at,updated_at) VALUES
 ('${users.maker}','authenticated','authenticated','r1-concurrency-maker@example.invalid','','{}','{}',now(),now()),
 ('${users.approver}','authenticated','authenticated','r1-concurrency-approver@example.invalid','','{}','{}',now(),now());
INSERT INTO public.roles(name,description) VALUES ('r1-concurrency-maker','synthetic'),('r1-concurrency-approver','synthetic');
INSERT INTO public.role_permissions(role_id,permission_id)
 SELECT r.id,p.id FROM public.roles r CROSS JOIN public.permissions p
 WHERE (r.name='r1-concurrency-maker' AND (p.module,p.action) IN (('accounting','view'),('accounting','create'),('accounting','reverse'),('accounting','close_period')))
    OR (r.name='r1-concurrency-approver' AND (p.module,p.action) IN (('accounting','view'),('accounting','approve')));
INSERT INTO public.user_roles(user_id,role_id) SELECT '${users.maker}',id FROM public.roles WHERE name='r1-concurrency-maker';
INSERT INTO public.user_roles(user_id,role_id) SELECT '${users.approver}',id FROM public.roles WHERE name='r1-concurrency-approver';
INSERT INTO public.chart_of_accounts(id,account_code,account_name,account_type,normal_balance,is_postable,is_active) VALUES
 ('${debit}','R1C-DR','Concurrency debit','asset','debit',true,true),('${credit}','R1C-CR','Concurrency credit','revenue','credit',true,true);
INSERT INTO public.accounting_periods(id,period_name,financial_year,period_type,start_date,end_date,status) VALUES
 ('${periodA}','R1 concurrent A','R1C','monthly','2026-01-01','2026-06-30','open'),
 ('${periodB}','R1 concurrent B','R1C','monthly','2026-07-01','2026-12-31','open');
SET ROLE authenticated; SELECT set_config('request.jwt.claim.sub','${users.maker}',false);
SELECT public.create_journal_entry('2026-03-01','concurrency same key',NULL,'${periodA}',
 '[{"account_id":"${debit}","debit":"15.00","credit":"0"},{"account_id":"${credit}","debit":"0","credit":"15.00"}]','${reqA}');
SELECT public.create_journal_entry('2026-03-01','concurrency different key',NULL,'${periodA}',
 '[{"account_id":"${debit}","debit":"20.00","credit":"0"},{"account_id":"${credit}","debit":"0","credit":"20.00"}]','${reqB}');
SELECT public.create_journal_entry('2026-08-01','concurrency period race',NULL,'${periodB}',
 '[{"account_id":"${debit}","debit":"25.00","credit":"0"},{"account_id":"${credit}","debit":"0","credit":"25.00"}]','${reqC}');
UPDATE public.journal_entries SET status='submitted' WHERE created_by='${users.maker}' AND creation_request_id IN ('${reqA}','${reqB}','${reqC}');
RESET ROLE; SET ROLE authenticated; SELECT set_config('request.jwt.claim.sub','${users.approver}',false);
UPDATE public.journal_entries SET status='posted' WHERE created_by='${users.maker}' AND creation_request_id IN ('${reqA}','${reqB}');
RESET ROLE;
DO $fixture_assert$ BEGIN
 IF (SELECT count(*) FROM public.journal_entries WHERE creation_request_id IN ('${reqA}','${reqB}') AND status='posted') <> 2 THEN RAISE EXCEPTION 'concurrency fixtures did not post'; END IF;
END $fixture_assert$;`;
}

function launch(statement, app) {
  const child = spawn("docker", ["exec", "-i", container, "psql", "-U", "postgres", "-d", "postgres", "-X", "-q", "-At", "-v", "ON_ERROR_STOP=1"], { stdio: ["pipe", "pipe", "pipe"] });
  let stdout = "", stderr = "";
  child.stdout.on("data", (chunk) => { stdout += chunk; });
  child.stderr.on("data", (chunk) => { stderr += chunk; });
  child.stdin.end(`SET application_name='${app}'; ${statement}`);
  const done = new Promise((resolve) => child.on("close", (status) => resolve({ status, stdout: stdout.trim(), stderr: stderr.trim() })));
  return { child, done, app, get stdout() { return stdout; } };
}

async function overlapped(table, rowId, statements) {
  if (!new Set(["journal_entries", "accounting_periods"]).has(table)) throw new Error("Unexpected lock target.");
  const holderApp = `r1-barrier-${Date.now()}`;
  const holder = launch(`BEGIN; SELECT id FROM public.${table} WHERE id='${rowId}' FOR UPDATE; SELECT pg_sleep(8); COMMIT;`, holderApp);
  await delay(250);
  const clients = statements.map((statement, index) => launch(statement, `r1-contender-${index}-${Date.now()}`));
  let waiters = 0;
  for (let i = 0; i < 50; i++) {
    await delay(100);
    waiters = Number(sql(`SELECT count(*) FROM pg_stat_activity WHERE datname='postgres' AND wait_event_type='Lock'`, "r1-concurrency-observer"));
    if (waiters >= statements.length) break;
  }
  if (waiters < statements.length) {
    holder.child.kill("SIGTERM");
    await Promise.all(clients.map((client) => client.done));
    throw new Error(`Expected ${statements.length} concurrent PostgreSQL lock waiters, observed ${waiters}.`);
  }
  const results = await Promise.all(clients.map((client) => client.done));
  const holderResult = await holder.done;
  if (holderResult.status !== 0) throw new Error(`PostgreSQL barrier session failed: ${holderResult.stderr}`);
  return { waiters, results };
}

const authCall = (key, original, period, reason) => `SET ROLE authenticated; SELECT set_config('request.jwt.claim.sub','${users.maker}',false); SELECT public.create_journal_reversal('${original}','2026-04-01','${period}','${reason}','${key}');`;
const originalId = (requestId) => sql(`SELECT id FROM public.journal_entries WHERE creation_request_id='${requestId}'`, "r1-concurrency-lookup");
run(["exec", "-i", container, "psql", "-U", "postgres", "-d", "postgres", "-v", "ON_ERROR_STOP=1"], fixtureSql());
  const a = originalId(reqA), b = originalId(reqB);
  const same = await overlapped("journal_entries", a, [authCall(sameKey, a, periodA, "same-key concurrent correction"), authCall(sameKey, a, periodA, "same-key concurrent correction")]);
  if (same.results.some((r) => r.status !== 0)) throw new Error(`Same-key requests failed: ${JSON.stringify(same.results)}`);
  const sameIds = same.results.map((r) => JSON.parse(r.stdout.split("\n").at(-1)).journal_entry_id);
  if (sameIds[0] !== sameIds[1] || same.waiters < 2) throw new Error("Same-key requests did not replay one journal under observed lock contention.");
  const retry = JSON.parse(sql(`SET ROLE authenticated; SELECT set_config('request.jwt.claim.sub','${users.maker}',false); SELECT public.create_journal_reversal('${a}','2026-04-01','${periodA}','same-key concurrent correction','${sameKey}');`, "r1-concurrency-retry").split("\n").at(-1));
  if (retry.journal_entry_id !== sameIds[0] || retry.replayed !== true) throw new Error("Same-key retry did not return the committed correction journal.");
  const sameState = sql(`SELECT count(*)||'|'||min(status) FROM public.journal_entries WHERE reversal_of_id='${a}'`, "r1-concurrency-assert");
  if (sameState !== "1|draft") throw new Error(`Same-key reversal cardinality/status invalid: ${sameState}`);
  if (sql("SELECT count(*) FROM pg_stat_activity WHERE application_name LIKE 'r1-contender-%'", "r1-concurrency-cleanup") !== "0") throw new Error("Same-key PostgreSQL sessions did not close after success.");

  const different = await overlapped("journal_entries", b, [authCall(diffKeyA, b, periodA, "different-key correction A"), authCall(diffKeyB, b, periodA, "different-key correction B")]);
  const successes = different.results.filter((r) => r.status === 0);
  const failures = different.results.filter((r) => r.status !== 0);
  if (successes.length !== 1 || failures.length !== 1 || different.waiters < 2) throw new Error(`Different-key race did not yield one success/one safe rejection: ${JSON.stringify(different.results)}`);
  if (!/already has a full reversal/i.test(failures[0].stderr)) throw new Error(`Different-key rejection was not the expected duplicate-reversal denial: ${failures[0].stderr}`);
  if (sql("SELECT count(*) FROM pg_stat_activity WHERE application_name LIKE 'r1-contender-%'", "r1-concurrency-cleanup") !== "0") throw new Error("Different-key PostgreSQL sessions did not close after rejection.");
  const differentState = sql(`SELECT count(*)||'|'||min(status) FROM public.journal_entries WHERE reversal_of_id='${b}'`, "r1-concurrency-assert");
  if (differentState.split("|")[0] !== "1") throw new Error(`Different-key reversal cardinality invalid: ${differentState}`);

  const race = await overlapped("accounting_periods", periodB, [
    `SET ROLE authenticated; SELECT set_config('request.jwt.claim.sub','${users.approver}',false); UPDATE public.journal_entries SET status='posted' WHERE id=(SELECT id FROM public.journal_entries WHERE creation_request_id='${reqC}');`,
    `SET ROLE authenticated; SELECT set_config('request.jwt.claim.sub','${users.maker}',false); SELECT public.transition_accounting_period('${periodB}','closed',NULL);`,
  ]);
  const final = sql(`SELECT (SELECT status FROM public.journal_entries WHERE creation_request_id='${reqC}')||'|'||(SELECT status FROM public.accounting_periods WHERE id='${periodB}')`, "r1-concurrency-assert");
  if (race.waiters < 2 || !["posted|closed", "posted|open"].includes(final)) {
    throw new Error(`Period-close/post race produced an invalid final state (${final}); outcomes=${JSON.stringify(race.results)}`);
  }
  if (race.results[0].status !== 0 || (final === "posted|open" && !/pending journals prevent period closure/i.test(race.results[1].stderr)) || (final === "posted|closed" && race.results[1].status !== 0)) {
    throw new Error(`Period/post operations did not resolve through the expected guarded outcomes: ${JSON.stringify(race.results)}`);
  }
  const audits = sql(`SELECT count(*) FROM public.audit_logs WHERE table_name='journal_entries' AND record_id IN (SELECT id FROM public.journal_entries WHERE reversal_of_id IN ('${a}','${b}'))`, "r1-concurrency-audit");
  if (Number(audits) < 2) throw new Error(`Concurrent reversal audit records missing: ${audits}`);
console.log(`R1_CONCURRENCY_PASS same_key_waiters=${same.waiters} different_key_waiters=${different.waiters} close_post_waiters=${race.waiters} same_id=${sameIds[0]} unique_reversal_state=${differentState} period_journal_state=${final} reversal_audit_events=${audits}`);
