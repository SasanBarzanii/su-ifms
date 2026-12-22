import { spawn, spawnSync } from "node:child_process";
import { setTimeout as delay } from "node:timers/promises";

const [container, project] = process.argv.slice(2);
if (!/^su-ifms-r1r2-[a-z0-9-]+$/.test(project ?? "") || container !== `supabase_db_${project}`) {
  throw new Error("Payroll concurrency checks require the owned disposable database.");
}
const run = (args, input) => {
  const result = spawnSync("docker", args, { input, encoding: "utf8", maxBuffer: 4 * 1024 * 1024 });
  if (result.status !== 0) throw new Error((result.stderr || "Docker command failed.").slice(-2500));
  return result.stdout.trim();
};
if (run(["inspect", "--format", '{{index .Config.Labels "com.supabase.cli.project"}}', container]) !== project) {
  throw new Error("Payroll test database ownership could not be verified.");
}
const args = ["exec", "-i", container, "psql", "-U", "postgres", "-d", "postgres", "-X", "-qAt", "-v", "ON_ERROR_STOP=1"];
const sql = (query) => run(args, query);
const id = (n) => "be200000-0000-4000-8000-" + String(n).padStart(12, "0");
const [preparer, approver, confirmer, org, orgType, period, sameRun, otherRun, sameKey, firstKey, secondKey] =
  Array.from({length: 11}, (_, i) => id(i + 1));

function fixture() {
  return `
BEGIN;
INSERT INTO auth.users(id,aud,role,email)
VALUES ('${preparer}','authenticated','authenticated','payroll-race-prepare@example.invalid'),
       ('${approver}','authenticated','authenticated','payroll-race-authorize@example.invalid'),
       ('${confirmer}','authenticated','authenticated','payroll-race-confirm@example.invalid');
INSERT INTO public.roles(name,description) VALUES ('synthetic-payroll-race','Synthetic concurrency checks');
INSERT INTO public.role_permissions(role_id,permission_id)
 SELECT r.id,p.id FROM public.roles r CROSS JOIN public.permissions p
 WHERE r.name='synthetic-payroll-race' AND p.module='payroll' AND p.action IN ('settle','view');
INSERT INTO public.user_roles(user_id,role_id)
 SELECT '${confirmer}',id FROM public.roles WHERE name='synthetic-payroll-race';
INSERT INTO public.organizational_unit_types(id,type_code,display_name)
 VALUES ('${orgType}','synthetic-payroll-race','Synthetic payroll test');
INSERT INTO public.organizational_units(id) VALUES ('${org}');
INSERT INTO public.organizational_unit_versions(organizational_unit_id,organizational_unit_type_id,unit_code,unit_name)
 VALUES ('${org}','${orgType}','SYN-PAY-RACE','Synthetic payroll race');
INSERT INTO private.payroll_scope_grants(org_unit_id,user_id,status,created_by,approved_by,approved_at)
 VALUES ('${org}','${confirmer}','approved','${preparer}','${approver}',now());
INSERT INTO public.payroll_periods(id,org_unit_id,name,starts_on,ends_on,created_by)
 VALUES ('${period}','${org}','Synthetic concurrency test',CURRENT_DATE-1,CURRENT_DATE,'${preparer}');
-- Seed authorized payments for zero-net fixture runs. The finance regression
-- separately verifies posting and budget effects for positive-net runs.
INSERT INTO public.payroll_runs(id,org_unit_id,period_id,currency_code,kind,status,created_by,prepared_by,submitted_by,approved_by,finalized_at)
 VALUES ('${sameRun}','${org}','${period}','IQD','supplementary','payment_authorized','${preparer}','${preparer}','${preparer}','${approver}',now()),
        ('${otherRun}','${org}','${period}','IQD','supplementary','payment_authorized','${preparer}','${preparer}','${preparer}','${approver}',now());
INSERT INTO public.payroll_payments(run_id,preparation_reference,prepared_by,authorized_by,authorized_at)
 VALUES ('${sameRun}','synthetic-payroll-race-a','${preparer}','${approver}',now()),
        ('${otherRun}','synthetic-payroll-race-b','${preparer}','${approver}',now());
COMMIT;`;
}
const command = (key, run, ref) => `
 SET ROLE authenticated;
 SELECT set_config('request.jwt.claim.sub','${confirmer}',false);
 SELECT public.payroll_workflow('${org}','confirm_settlement',
   jsonb_build_object('request_id','${key}','run_id','${run}','reference','${ref}'));
`;
function launch(query, app) {
  const child = spawn("docker", args, {stdio:["pipe","pipe","pipe"]});
  let stdout = "", stderr = "";
  child.stdout.on("data", chunk => { stdout += chunk; });
  child.stderr.on("data", chunk => { stderr += chunk; });
  child.stdin.on("error", () => {});
  child.stdin.end(`SET application_name='${app}'; SET statement_timeout='15s'; ${query}`);
  return new Promise(resolve => {
    child.on("error", error => resolve({status:-1,stdout,stderr:String(error)}));
    child.on("close", status => resolve({status,stdout:stdout.trim(),stderr:stderr.trim()}));
  });
}
async function overlap(run, queries, label) {
  const tag = "su-payroll-race-" + label;
  const barrier = launch(`BEGIN; SELECT id FROM public.payroll_runs WHERE id='${run}' FOR UPDATE; SELECT pg_sleep(7); COMMIT;`, tag+"-barrier");
  let ready = false;
  for (let i=0; i<30; i++) {
    if (sql(`SELECT count(*) FROM pg_stat_activity WHERE application_name='${tag}-barrier' AND wait_event='PgSleep';`) === "1") {
      ready = true; break;
    }
    await delay(100);
  }
  if (!ready) {
    await barrier;
    throw new Error("The Payroll test did not acquire its transaction barrier.");
  }
  const competitors = queries.map((query, index) => launch(query, tag+"-client"+index));
  let waiters = 0;
  for (let i=0; i<35; i++) {
    waiters = Number(sql(`SELECT count(*) FROM pg_stat_activity WHERE application_name LIKE '${tag}-client%' AND wait_event_type='Lock';`));
    if (waiters === 2) break;
    await delay(100);
  }
  const [results, held] = await Promise.all([Promise.all(competitors),barrier]);
  if (held.status !== 0 || waiters !== 2) throw new Error("The Payroll contenders did not overlap under a real row lock.");
  return results;
}
sql(fixture());
const first = command(sameKey,sameRun,"synthetic-payroll-race-settle-a");
const same = await overlap(sameRun,[first,first],"same");
if (same.some(result => result.status !== 0)) throw new Error(`Safe Payroll retry failed: ${JSON.stringify(same)}`);
const responses = same.map(result => JSON.parse(result.stdout.split("\n").at(-1)));
if (responses.some(result => result.id !== sameRun || result.status !== "settled")) throw new Error("Identical settlement retries diverged.");
const different = await overlap(otherRun,[
  command(firstKey,otherRun,"synthetic-payroll-race-settle-b"),
  command(secondKey,otherRun,"synthetic-payroll-race-settle-c"),
],"different");
const failures = different.filter(result => result.status !== 0);
if (failures.length !== 1 || !/payroll_transition_invalid/.test(failures[0].stderr)) {
  throw new Error(`Duplicate settlement was not rejected as expected: ${JSON.stringify(different)}`);
}
const confirmed = sql(`
 SELECT count(*) FROM public.payroll_payments p JOIN public.payroll_runs r ON r.id=p.run_id
 WHERE r.id IN ('${sameRun}','${otherRun}') AND r.status='settled' AND p.settled_by='${confirmer}' AND p.settlement_reference IS NOT NULL;
`);
const logged = sql(`
 SELECT count(*) FROM private.payroll_command_log WHERE org_unit_id='${org}' AND action='confirm_settlement';
`);
if (confirmed !== "2" || logged !== "2") throw new Error("Concurrent Payroll settlements were not recorded exactly once per run.");
console.log("PAYROLL_CONCURRENCY_PASS observed competing PostgreSQL sessions and exactly one settlement per run");
