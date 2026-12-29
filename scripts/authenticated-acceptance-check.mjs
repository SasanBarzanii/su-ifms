import assert from "node:assert/strict";
import { createServer } from "node:http";
import { execFileSync, spawn } from "node:child_process";
import { mkdtempSync, readdirSync, readFileSync, writeFileSync, copyFileSync, rmSync } from "node:fs";
import { tmpdir } from "node:os";
import path from "node:path";
import { randomBytes, randomUUID } from "node:crypto";
import { createClient } from "@supabase/supabase-js";
import { createServerClient } from "@supabase/ssr";

// Never accept an externally supplied URL or credentials. Every operation targets
// the unique, disposable Supabase stack created by this GitHub-hosted CI job.
if (process.env.GITHUB_ACTIONS !== "true" || process.env.RUNNER_ENVIRONMENT !== "github-hosted") throw new Error("Dedicated GitHub-hosted runner only.");
const root = mkdtempSync(path.join(tmpdir(), "ifms-isolated-stack-"));
const project = "ifms-stack-" + randomBytes(5).toString("hex");
const container = "supabase_db_" + project;
const appUrl = "http://127.0.0.1:3137";
const baseLast = "20261224070020";
const files = readdirSync("supabase/migrations").filter(file => /^\d{14}_.+\.sql$/.test(file)).sort();
let app, aiFixture;
let started = false;
let appOutput = "";
function run(cmd,args,input) {
 try { return execFileSync(cmd,args,{input,encoding:"utf8",maxBuffer:8*1024*1024,stdio:[input===undefined?"ignore":"pipe","pipe","pipe"]}).trim(); }
 catch (error) {
  const safe = String(error.stderr ?? "").split("\n").filter(line=>/^(ERROR:|psql:|failed to|Error response from daemon)/.test(line)).slice(-4);
  // Retain successful browser stages when a later check fails, without
  // emitting raw request bodies or any credential-bearing diagnostics.
  for (const line of String(error.stdout ?? "").split("\n")) {
    if (/^BROWSER_[A-Z_]+_PASS(?: [a-z_=]+)*$/.test(line)) console.log(line);
  }
  throw new Error(cmd+" "+args[0]+" failed "+(error.status ?? "")+" "+safe.join(" / "));
 }
}
const cli = (...args) => run("supabase",[...args,"--workdir",root]);
function psql(sql) {
 assert.equal(run("docker",["inspect","--format",'{{index .Config.Labels "com.supabase.cli.project"}}',container]),project);
 return run("docker",["exec","-i",container,"psql","-qAt","-U","postgres","-d","postgres","-v","ON_ERROR_STOP=1"],sql);
}
function mkdirMigrations() {
 const dir=path.join(root,"supabase","migrations");
 try { readdirSync(dir); } catch { run("mkdir",["-p",dir]); }
 return dir;
}
try {
 cli("init");
 const config=path.join(root,"supabase","config.toml");
 const toml=readFileSync(config,"utf8");
 assert.match(toml,/^project_id\s*=/m);
 writeFileSync(config,toml.replace(/^project_id\s*=.*/m,'project_id = "'+project+'"'));
 const dir=mkdirMigrations();
 started=true;
 cli("start","--exclude","realtime,storage-api,imgproxy,mailpit,postgres-meta,studio,edge-runtime,logflare,vector,supavisor");
 for(const file of files.filter(file=>file.slice(0,14)<="20261209115959")) copyFileSync(path.join("supabase","migrations",file),path.join(dir,file));
 cli("migration","up","--local");
 const harness=readFileSync("scripts/disposable-database-check.mjs","utf8");
 const sentinel=harness.match(/const sentinel = ("[^\n]+");/);
 assert.ok(sentinel);
 psql(JSON.parse(sentinel[1]));
 for(const file of files.filter(file=>file.slice(0,14)>"20261209115959"&&file.slice(0,14)<=baseLast)) copyFileSync(path.join("supabase","migrations",file),path.join(dir,file));
 cli("migration","up","--local");
 const oldVersions=psql("select version from supabase_migrations.schema_migrations order by version").split("\n");
 assert.equal(oldVersions.at(-1),baseLast);
 assert.equal(oldVersions.length,112);
 const historicalAudit=psql("select to_jsonb(a)::text from public.audit_logs a where id='aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa'");
 assert.ok(historicalAudit.includes("PRESERVATION_SENTINEL"));
 for(const file of files.filter(file=>file.slice(0,14)>baseLast)) copyFileSync(path.join("supabase","migrations",file),path.join(dir,file));
 cli("migration","up","--local");
 assert.deepEqual(psql("select version from supabase_migrations.schema_migrations order by version").split("\n"),files.map(f=>f.slice(0,14)));
 assert.equal(psql("select to_jsonb(a)::text from public.audit_logs a where id='aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa'"),historicalAudit);
 console.log("UPGRADE_PASS old="+oldVersions.length+" final="+files.length+" preserved_historical_audit=true");
 psql("NOTIFY pgrst, 'reload schema'");
 const status=Object.fromEntries(cli("status","-o","env").split("\n").flatMap(line=>{
  const match=line.match(/^([A-Z_]+)="([^"]*)"$/);
  return match?[[match[1],match[2]]]:[];
 }));
 const apiUrl=status.API_URL;
 const publicKey=status.ANON_KEY??status.PUBLISHABLE_KEY;
 const adminKey=status.SERVICE_ROLE_KEY??status.SECRET_KEY;
 assert.ok(apiUrl && ["127.0.0.1","localhost"].includes(new URL(apiUrl).hostname) && publicKey && adminKey);
 const admin=createClient(apiUrl,adminKey,{auth:{persistSession:false,autoRefreshToken:false}});
 const password=randomBytes(28).toString("hex");
 async function actor(label){
  const email=label+"@example.com";
  const result=await admin.auth.admin.createUser({email,password,email_confirm:true});
  if(result.error) throw new Error("Synthetic user setup failed: "+result.error.code);
  const id=result.data.user.id;
  assert.match(id,/^[0-9a-f-]{36}$/);
  return {email,id};
 }
 const maker=await actor("fixture-maker"), reviewer=await actor("fixture-reviewer"), outsider=await actor("fixture-outsider"), tester=await actor("fixture-test-administrator"), aiReader=await actor("fixture-ai-reader"), browserLimited=await actor("fixture-browser-limited");
 psql(`
 INSERT INTO public.roles(name,description) VALUES ('Integration maker','Synthetic runner'),('Integration reviewer','Synthetic runner'),('Integration smoke administrator','Synthetic runner'),('Integration AI reader','Synthetic runner'),('Integration browser limited','Synthetic runner');
 INSERT INTO public.role_permissions(role_id,permission_id)
 SELECT r.id,p.id FROM public.roles r CROSS JOIN public.permissions p
 WHERE (r.name='Integration maker' AND (p.module,p.action) IN (
 ('student_finance','view'),('student_finance','create'),('student_finance','manage_enrollments'),
 ('tuition','view'),('tuition','manage_schedules'),('tuition','approve_schedules'),('tuition','create_accounts'),('tuition','record_payments'),
 ('reports','view'),('reports','view_student_finance'),('reports','export_student_finance'),('attendance','view'),('attendance','manage_modes'),('attendance','approve_modes'),('attendance','record'),('attendance','calculate'),('attendance','confirm_evidence'),('attendance','manage_schedules'),('attendance','manage_assignments'),('hr','view'),('hr','create'),('hr','manage_employment'),('hr','manage_org_structure'),('hr','manage_assignments'),('policy_settings','view'),('policy_settings','manage')))
 OR (r.name='Integration reviewer' AND (p.module,p.action) IN (
 ('student_finance','view'),('tuition','view'),('tuition','approve_schedules'),('tuition','approve_plans'),('reports','view'),('reports','view_student_finance'),('attendance','view'),('attendance','approve_modes'),('attendance','review'),('attendance','approve_schedules'),('attendance','approve_assignments'),('hr','view'),('policy_settings','view'),('policy_settings','approve')))
 OR (r.name='Integration AI reader' AND ((p.module='ai_sib' AND p.action='use') OR (p.action='view' AND p.module IN ('dashboard','accounting','student_finance','tuition','student_grants','hr','attendance','payroll','procurement','expenses','budget','assets','reports','audit','policy_settings'))))
 OR (r.name='Integration browser limited' AND ((p.module='ai_sib' AND p.action='use') OR (p.module IN ('hr','dashboard') AND p.action='view')))
 OR (r.name IN ('Integration maker','Integration reviewer') AND p.module='ai_sib' AND p.action='use')
 OR r.name='Integration smoke administrator';
 INSERT INTO public.user_roles(user_id,role_id) SELECT '${maker.id}',id FROM public.roles WHERE name='Integration maker';
 INSERT INTO public.user_roles(user_id,role_id) SELECT '${reviewer.id}',id FROM public.roles WHERE name='Integration reviewer';
 INSERT INTO public.user_roles(user_id,role_id) SELECT '${tester.id}',id FROM public.roles WHERE name='Integration smoke administrator';
 INSERT INTO public.user_roles(user_id,role_id) SELECT '${aiReader.id}',id FROM public.roles WHERE name='Integration AI reader';
 INSERT INTO public.user_roles(user_id,role_id) SELECT '${browserLimited.id}',id FROM public.roles WHERE name='Integration browser limited';
 UPDATE private.ai_sib_capacity_settings SET profile='university-hosted',user_spacing_seconds=1,user_requests_hour=120,shared_requests_minute=100,shared_requests_day=1000;
 INSERT INTO public.institutional_policy_settings(setting_key,category,label,value_text,value_type,effective_from,version,status,created_by,approved_by,approved_at,approval_reference) VALUES
 ('student_finance.academic_options','Student Finance','Synthetic academic test options','{"study_levels":[{"value":"Bachelor"}],"study_modes":[{"value":"morning"}]}','json','2026-01-01',1,'active','${maker.id}','${reviewer.id}',now(),'SYN-ACADEMIC'),
 ('tuition.options','Student Finance','Synthetic Tuition options','{"currencies":[{"value":"IQD"}],"payment_methods":[{"value":"cash"}]}','json','2026-01-01',1,'active','${maker.id}','${reviewer.id}',now(),'SYN-TUITION');
 `);
 // The isolated server simulates only the inference transport. Real session,
 // authorization, context retrieval, quotas and audit all run in the app/DB.
 const aiModelRequests=[];
 let aiFixtureStatus=200;
 aiFixture=createServer(async(req,res)=>{
   if(req.method!=="POST"||req.url!=="/v1/chat/completions"){res.writeHead(404).end();return;}
   try{
     let raw="";for await(const chunk of req){raw+=chunk;if(raw.length>24000)throw Error("fixture request limit");}
     const payload=JSON.parse(raw);
     aiModelRequests.push(payload);
     if(aiFixtureStatus!==200){res.writeHead(aiFixtureStatus).end();return;}
     const router=payload.messages[0].content.startsWith("You route SU-IFMS questions");
     const result=router?{modules:["hr"],effectiveDate:null,intent:"guidance"}:{answer:"Synthetic local model: review the authorized record.",journal_proposal:null};
     res.writeHead(200,{"content-type":"application/json"}).end(JSON.stringify({choices:[{finish_reason:"stop",message:{content:JSON.stringify(result)}}]}));
   }catch{res.writeHead(400).end();}
 });
 await new Promise((resolve,reject)=>{aiFixture.once("error",reject);aiFixture.listen(0,"127.0.0.1",resolve);});
 const aiEndpoint="http://127.0.0.1:"+aiFixture.address().port+"/v1/chat/completions";
 app=spawn("node",["node_modules/next/dist/bin/next","dev","--hostname","127.0.0.1","--port","3137"],{
  env:{...process.env,NEXT_TELEMETRY_DISABLED:"1",NEXT_PUBLIC_SUPABASE_URL:apiUrl,NEXT_PUBLIC_SUPABASE_PUBLISHABLE_KEY:publicKey,
   // Isolated synthetic fixture model; never any external AI credential.
   AI_SIB_ENABLED:"true",AI_SIB_SYNTHETIC_ONLY:"false",AI_SIB_DEPLOYMENT_CLASS:"live-development",AI_SIB_LIVE_PROCESSING_AUTHORIZED:"true",AI_SIB_ALLOWED_SUPABASE_URL:apiUrl,AI_SIB_ALLOWED_APP_ORIGIN:appUrl,AI_SIB_ALLOWED_USER_IDS:[tester.id,maker.id,reviewer.id,outsider.id,aiReader.id,browserLimited.id].join(","),
   VERCEL_ENV:"",AI_SIB_PROVIDER:"self-hosted",AI_SIB_SELF_HOSTED_CONFIRMED:"true",AI_SIB_SELF_HOSTED_API_KEY:"synthetic-local-fixture",AI_SIB_SELF_HOSTED_ENDPOINT:aiEndpoint,AI_SIB_MODEL:"fixture-model"},
  stdio:["ignore","pipe","pipe"],
 });
 for(const stream of [app.stdout,app.stderr])stream.on("data",chunk=>{appOutput=(appOutput+chunk.toString()).slice(-4000);});
 let ready=false;
 for(let i=0;i<80;i++){
  if(app.exitCode!==null)break;
  try{ if((await fetch(appUrl+"/api/health/live",{signal:AbortSignal.timeout(2500)})).ok){ready=true;break;} }catch{}
  await new Promise(resolve=>setTimeout(resolve,500));
 }
 if(!ready) throw new Error("Isolated Next.js did not start: "+appOutput);
 async function login(user){
  const jar=new Map();
  const auth=createServerClient(apiUrl,publicKey,{cookies:{getAll:()=>Array.from(jar,([name,value])=>({name,value})),
   setAll:(updates)=>{for(const item of updates){ if(item.value)jar.set(item.name,item.value);else jar.delete(item.name);}}}});
  const {data,error}=await auth.auth.signInWithPassword({email:user.email,password});
  if(error)throw new Error("Fixture password login failed: "+error.code);
  assert.equal(data.user.id,user.id);
  assert.ok(jar.size>0);
  return jar;
 }
 async function call(jar,endpoint,expected,body){
  const response=await fetch(appUrl+endpoint,{signal:AbortSignal.timeout(45000),redirect:"manual",method:body?"POST":"GET",
   headers:{cookie:Array.from(jar,([k,v])=>k+"="+encodeURIComponent(v)).join("; "),...(body?{"content-type":"application/json",origin:appUrl}:{})},
   ...(body?{body:JSON.stringify(body)}:{})});
  if(response.status!==expected) throw new Error(endpoint+" returned "+response.status+" expected "+expected+": "+(await response.text()).slice(0,350));
  return response;
 }
 const empty=new Map();
 assert.match((await (await call(empty,"/login",200)).text()),/SU-IFMS/);
 await call(empty,"/api/tuition",401);
 const makerSession=await login(maker), reviewSession=await login(reviewer), outsiderSession=await login(outsider), testerSession=await login(tester);
 assert.equal((await (await call(makerSession,"/api/me",200)).json()).userId,maker.id);
 await call(outsiderSession,"/api/tuition",403);
 console.log("AUTH_PASS login=true authenticated_cookie=true unauthenticated_and_unprivileged_denied=true");
 const json=async(...args)=>(await call(...args)).json();
 // Actual authenticated API acceptance with local synthetic inference only.
 const aiReaderSession=await login(aiReader);
 const aiRequest=(module,question="Explain the authorized module.")=>({question,modules:[module],effectiveDate:"2026-12-20",language:"EN",dataAcknowledgement:true});
 const pause=()=>new Promise(resolve=>setTimeout(resolve,1100));
 const beforeJournals=psql("select count(*) from public.journal_entries");
 const beforePolicies=psql("select count(*) from public.institutional_policy_settings");
 assert.equal((await json(outsiderSession,"/api/ai-sib",200)).enabled,false);
 await call(outsiderSession,"/api/ai-sib",403,aiRequest("hr"));
 await call(makerSession,"/api/ai-sib",403,aiRequest("payroll"));
 assert.equal(aiModelRequests.length,0);
 const allowed=(await json(aiReaderSession,"/api/ai-sib",200)).modules;
 assert.equal(allowed.length,19);
 for(const moduleId of allowed){
   let answer;
   try{answer=await json(aiReaderSession,"/api/ai-sib",200,aiRequest(moduleId));}
   catch(error){console.warn("AI_READ_FIXTURE_FAILED module="+moduleId+" recorded="+psql("select count(*) from private.ai_sib_request_events"));throw error;}
   assert.deepEqual(answer.modules,[moduleId]);assert.equal(answer.actorId,aiReader.id);assert.equal(answer.actionExecuted,false);assert.equal(answer.journalProposal,null);
   await pause();
 }
 assert.equal(aiModelRequests.length,19);
 await call(aiReaderSession,"/api/ai-sib",403,{...aiRequest("journals"),allowJournalProposal:true});
 assert.equal(aiModelRequests.length,19);
 const firstAi=await json(makerSession,"/api/ai-sib",200,{autoRoute:true,question:"Which HR policy applies?",effectiveDate:"2026-12-20",language:"EN",dataAcknowledgement:true,history:[{role:"assistant",text:"Prior synthetic generated evidence"}]});
 assert.deepEqual(firstAi.modules,["hr"]);
 assert.ok(!JSON.stringify(aiModelRequests.slice(-2)).includes("Prior synthetic generated evidence"));
 const authorizedContext=JSON.parse(aiModelRequests.at(-1).messages[1].content).selectedContext.modules;
 assert.deepEqual(authorizedContext.map(c=>c.module),["hr"]);
 assert.equal(firstAi.actionExecuted,false);
 await pause();
 const mixed=await json(makerSession,"/api/ai-sib",200,{autoRoute:true,question:"Who created SU-IFMS, and what is the approved attendance policy for December 23, 2026?",effectiveDate:"2026-12-29",language:"EN",dataAcknowledgement:true});
 assert.equal(mixed.effectiveDate,"2026-12-23");assert.ok(mixed.modules.includes("attendance"));assert.equal(mixed.officialIdentity.name,"Sasan Ismat Barzani");assert.ok(mixed.sources.some(source=>source.module==="attendance"));
 console.log("AI_MIXED_QUESTION_PASS explicit_written_date=true identity_and_operational_context=true");

 // Revoke the relevant grant on an isolated fixture, then verify the next
 // authenticated request is denied without another provider call.
 psql("DELETE FROM public.role_permissions WHERE role_id=(SELECT id FROM public.roles WHERE name='Integration reviewer') AND permission_id=(SELECT id FROM public.permissions WHERE module='ai_sib' AND action='use')");
 const n=aiModelRequests.length;await call(reviewSession,"/api/ai-sib",403,aiRequest("hr"));assert.equal(aiModelRequests.length,n);
 // A service failure is bounded; a later valid request succeeds.
 aiFixtureStatus=503;await pause();await call(makerSession,"/api/ai-sib",503,aiRequest("hr"));aiFixtureStatus=200;
 await pause();const recovered=await json(makerSession,"/api/ai-sib",200,aiRequest("hr"));assert.equal(recovered.actionExecuted,false);
 psql("UPDATE private.ai_sib_capacity_settings SET user_requests_hour=1");
 const beforeLimit=aiModelRequests.length;await call(makerSession,"/api/ai-sib",429,aiRequest("hr"));assert.equal(aiModelRequests.length,beforeLimit);
 psql("UPDATE private.ai_sib_capacity_settings SET user_requests_hour=120");
 assert.equal(psql("select count(*) from public.journal_entries"),beforeJournals);
 assert.equal(psql("select count(*) from public.institutional_policy_settings"),beforePolicies);
 assert.ok(Number(psql("select count(*) from public.audit_logs where module='ai_sib' and action='assistant_request'"))>=22);
 console.log("AI_SECURITY_HTTP_PASS contexts=19 real_role_sessions=true permission_revocation=true local_transport=true no_operational_mutations=true history_minimized=true provider_recovery=true quota=true audit=true");
 // Exercise real authenticated, server-side read entry points from the main portal.
 // This smoke check verifies loading and permission denial, not populated arithmetic.
 const routes = [
  "/api/dashboard/overview", "/api/accounting/general-ledger", "/api/accounting/journal-entries",
  "/api/accounting/periods", "/api/chart-of-accounts", "/api/exchange-rates",
  "/api/student-finance/students", "/api/tuition?year=2026-2027",
  "/api/student-grants", "/api/hr/employees", "/api/attendance/records",
  "/api/attendance/operating-modes", "/api/payroll",
  "/api/procurement/suppliers", "/api/procurement/purchase-orders", "/api/procurement/requisitions",
  "/api/expenses", "/api/budget/workflow?year=2026", "/api/assets", "/api/audit",
  "/api/financial-reports/register?report=4&start_date=2026-12-01&end_date=2026-12-31",
 ];
 for(const endpoint of routes) {
  const result=await call(testerSession,endpoint,200);
  assert.match(result.headers.get("content-type"),/application\/json/);
  await call(outsiderSession,endpoint,403);
 }
 // Settings & Users uses authenticated PostgREST RPCs directly in the browser.
 function browserClient(jar) {
  return createServerClient(apiUrl,publicKey,{cookies:{
   getAll:()=>Array.from(jar,([name,value])=>({name,value})),
   setAll:updates=>{for(const item of updates){if(item.value)jar.set(item.name,item.value);else jar.delete(item.name);}}
  }});
 }
 for (const [name,args] of [
  ["admin_page_users",{p_search:"fixture",p_offset:0,p_limit:25}],
  ["admin_list_roles",{}],["admin_list_permissions",{}],["policy_settings_list",{}]
 ]) {
  const allowed=await browserClient(testerSession).rpc(name,args);
  assert.equal(allowed.error,null,name+" failed");
  const denied=await browserClient(outsiderSession).rpc(name,args);
  assert.ok(denied.error && (denied.error.code==="42501" || (denied.error.code==="P0001" && /permission/i.test(denied.error.message))) && denied.data===null,name+" exposed settings to unprivileged actor");
 }
 await call(testerSession,"/api/audit?scope=administration",200);
 await call(outsiderSession,"/api/audit?scope=administration",403);
 const mode = await json(makerSession,"/api/attendance/operating-modes",201,{
  assignment_scope:"university",operating_mode:"manual",effective_from:"2026-12-01",effective_to:"2026-12-31",
  change_reason:"Synthetic device-free acceptance only"
 });
 await call(makerSession,"/api/attendance/operating-mode-decisions",400,{assignment_id:mode.id,decision:"approved"});
 await call(reviewSession,"/api/attendance/operating-mode-decisions",201,{assignment_id:mode.id,decision:"approved"});
 const modes=await json(makerSession,"/api/attendance/operating-modes",200);
 assert.ok(modes.assignments.some(row=>row.id===mode.id&&row.operating_mode==="manual"&&row.status==="approved"));
 assert.equal(psql("select count(*) from public.attendance_biometric_devices"),"0");
 // Institutional choices were not inferred: explicitly select a different, future
 // biometric mode and keep the prior approved manual period intact.
 const future=await json(makerSession,"/api/attendance/operating-modes",201,{
  assignment_scope:"university",operating_mode:"biometric",effective_from:"2027-01-01",
  change_reason:"Synthetic separate device-mode test only"
 });
 await call(reviewSession,"/api/attendance/operating-mode-decisions",201,{assignment_id:future.id,decision:"approved"});
 assert.equal(psql("select count(*) from public.attendance_operating_mode_assignments"),"2");
 assert.equal(psql("select count(*) from public.attendance_biometric_devices"),"0");
 const employee=randomUUID(), workSchedule=randomUUID(), assignment=randomUUID();
 // Approved synthetic policy values belong only to this disposable fixture.
 psql(`
 BEGIN;
 SET LOCAL ROLE authenticated;
 SELECT set_config('request.jwt.claim.sub','${maker.id}',true);
 SELECT set_config('app.fixture_hr',public.policy_settings_create_draft(
 'hr.options','Human Resources','Synthetic options',NULL,
 '{"employment_types":[{"value":"test-type"}],"employment_statuses":[{"value":"test-active"}],"job_titles":[{"value":"test-title"}],"contract_types":[{"value":"test-contract"}],"contract_statuses":[{"value":"test-active"}],"organisational_unit_types":[{"value":"test-unit"}],"assignment_types":[{"value":"test-assignment"}]}','json','2026-12-01',NULL)::text,true);
 SELECT set_config('app.fixture_attendance',public.policy_settings_create_draft(
 'attendance.options','Attendance','Synthetic options',NULL,
 '{"schedule_types":[{"value":"test-schedule"}],"shift_types":[{"value":"test-shift"}],"attendance_statuses":[{"value":"test-absence","classification":"full_day_absence","session_requirement":"forbidden"}],"holiday_types":[],"weekdays":[],"event_sources":[],"rounding_methods":[],"break_policies":[],"time_zones":[{"value":"Etc/UTC"}],"manual_attendance_allowed":true,"attendance_approval_required":true,"allow_overlapping_schedule_assignments":false}','json','2026-12-01',NULL)::text,true);
 SELECT set_config('app.fixture_rules',public.policy_settings_create_draft(
 'attendance.calculation_rules','Attendance','Synthetic options',NULL,
 '{"lateness":{"enabled":false,"grace_period_minutes":null,"rounding_method":null,"rounding_interval_minutes":null},"early_departure":{"enabled":false,"threshold_minutes":null,"rounding_method":null,"rounding_interval_minutes":null},"absence":{"full_day_condition":"no_valid_sessions","partial_session_condition":"one_or_more_required_shifts_missing","missing_punch_action":"needs_review"},"leave":{"measurement_unit":null,"units_per_day":null,"full_day_match_method":null},"holiday":{"exempt_when_calendar_entry":false}}','json','2026-12-01',NULL)::text,true);
 SELECT set_config('request.jwt.claim.sub','${reviewer.id}',true);
 SELECT public.policy_settings_approve(current_setting('app.fixture_hr')::uuid,'SYNTHETIC-HR');
 SELECT public.policy_settings_approve(current_setting('app.fixture_attendance')::uuid,'SYNTHETIC-ATTENDANCE');
 SELECT public.policy_settings_approve(current_setting('app.fixture_rules')::uuid,'SYNTHETIC-CALCULATION');
 SELECT set_config('request.jwt.claim.sub','${maker.id}',true);
 INSERT INTO public.hr_employees(id,employee_number,full_name,job_title,employment_type,employment_status,appointment_date)
 VALUES ('${employee}','SYN-HTTP-WORKER','Synthetic HTTP Worker','test-title','test-type','test-active','2026-12-01');
 INSERT INTO public.attendance_work_schedules(id,schedule_code,name,schedule_type,time_zone,effective_from,weekly_pattern,policy_setting_id)
 SELECT '${workSchedule}','SYN-HTTP-SCHEDULE','Synthetic schedule','test-schedule','Etc/UTC','2026-12-01',
 jsonb_agg(jsonb_build_object('weekday',d,'shifts',CASE WHEN d<=5 THEN
 '[{"start_time":"08:00","end_time":"16:00","end_day_offset":0,"shift_type":"test-shift","break_minutes":null}]'::jsonb ELSE '[]'::jsonb END) ORDER BY d),
 current_setting('app.fixture_attendance')::uuid FROM generate_series(1,7) d;
 SELECT set_config('request.jwt.claim.sub','${reviewer.id}',true);
 INSERT INTO public.attendance_work_schedule_decisions(schedule_id,decision) VALUES ('${workSchedule}','approved');
 SELECT set_config('request.jwt.claim.sub','${maker.id}',true);
 INSERT INTO public.attendance_schedule_assignments(id,employee_id,schedule_id,effective_from)
 VALUES ('${assignment}','${employee}','${workSchedule}','2026-12-01');
 SELECT set_config('request.jwt.claim.sub','${reviewer.id}',true);
 INSERT INTO public.attendance_schedule_assignment_decisions(assignment_id,decision) VALUES ('${assignment}','approved');
 COMMIT;
 `);
 const attendance={employee_id:employee,attendance_date:"2026-12-22",schedule_assignment_id:assignment,attendance_status:"test-absence",sessions:[]};
 const record=await json(makerSession,"/api/attendance/records",201,attendance);
 const calculation={employee_id:employee,attendance_date:"2026-12-22",source_mode:"manual",sessions:[],biometric_event_ids:[],evidence_complete:true};
 await call(makerSession,"/api/attendance/calculations",409,calculation);
 await call(reviewSession,"/api/attendance/record-decisions",201,{record_id:record.id,decision:"approved"});
 const classified=await json(makerSession,"/api/attendance/calculations",201,calculation);
 assert.equal(classified.result.classification,"full_day_absence");
 assert.equal(classified.result.source_record_id,record.id);
 assert.equal(psql("select count(*) from public.attendance_biometric_devices"),"0");
 console.log("REAL_HTTP_SMOKE_PASS authenticated_load_and_unprivileged_denial="+routes.length+" manual_and_optional_biometric_mode_selection=true manual_absence_record_approval_calculation_without_device=true independent_approval=true");
 let register=await json(makerSession,"/api/tuition?policy_date=2026-12-22",200);
 assert.equal(register.rows.length,0);
 const student={student_number:"SYN-STACK-01",full_name:"Synthetic Integration Student",admission_date:"2026-12-01",academic_year:"2026-2027",faculty_name:"Synthetic Faculty",department_name:"Synthetic Department",study_level:"Bachelor",study_mode:"morning",enrollment_start_date:"2026-12-22",is_current:true};
 const {id:studentId}=await json(makerSession,"/api/student-finance/students",201,student);
 const tuition=(session,code,body)=>json(session,"/api/tuition",code,body);
 await tuition(makerSession,400,{action:"schedule",...student,annual_fee:"123.456",currency:"IQD",effective_from:"2026-12-01",source_reference:"SYN-INVALID-PRECISION"});
 assert.equal(psql("select count(*) from public.tuition_fee_schedules where source_reference='SYN-INVALID-PRECISION'"),"0");
 const {id:schedule}=await tuition(makerSession,200,{action:"schedule",...student,annual_fee:"100",currency:"IQD",effective_from:"2026-12-01",source_reference:"Synthetic integration"});
 await tuition(makerSession,403,{action:"activate_schedule",id:schedule,approval_reference:"SYN-SELF"});
 await tuition(reviewSession,200,{action:"activate_schedule",id:schedule,approval_reference:"SYN-INDEPENDENT"});
 const {id:plan}=await tuition(makerSession,200,{action:"plan",name:"Synthetic plan",academic_year:"2026-2027",source_reference:"Synthetic plan",effective_from:"2026-12-22",lines:[{percentage:"100.0000",due_date:"2026-12-22",label:"Synthetic installment"}]});
 await tuition(reviewSession,200,{action:"activate_plan",id:plan,approval_reference:"SYN-INDEPENDENT"});
 await tuition(makerSession,200,{action:"assess",student_id:studentId,schedule_id:schedule,plan_id:plan});
 register=await json(makerSession,"/api/tuition?year=2026-2027",200);
 assert.equal(register.rows.length,1);
 const installment=register.rows[0].installment_id;
 const payment={action:"payment",installment_id:installment,request_id:randomUUID(),payment_date:"2026-12-22",payment_method:"cash",reference_number:"SYN-INTEGRATION-RETRY",amount:"10.01"};
 await tuition(makerSession,400,{...payment,amount:"10.005"});
 const tomorrow=psql("select (current_date+1)::text");
 await tuition(makerSession,400,{...payment,request_id:randomUUID(),payment_date:tomorrow});
 assert.equal(psql("select count(*) from public.tuition_payments"),"0");
 const [first,second]=await Promise.all([tuition(makerSession,200,payment),tuition(makerSession,200,payment)]);
 assert.equal(first.id,second.id);
 await tuition(makerSession,409,{...payment,amount:"10.02"});
 register=await json(makerSession,"/api/tuition?year=2026-2027",200);
 assert.equal(register.receipts.length,1);
 assert.equal(Number(register.rows[0].paid_amount),10.01);
 assert.equal(Number(register.rows[0].outstanding_amount),89.99);
 const report="/api/financial-reports/tuition?report=19&year=2026-2027";
 const result=await json(reviewSession,report,200);
 assert.equal(Number(result.totals.collected),10.01);
 assert.equal(Number(result.totals.outstanding),89.99);
 await call(reviewSession,report+"&format=pdf&language=KU",403);
 const print=await call(makerSession,report+"&format=pdf&language=KU",200);
 assert.match(print.headers.get("content-type"),/^text\/html/);
 assert.match(await print.text(),/dir="rtl"/);
 console.log("FINANCIAL_HTTP_PASS independent_approval=true exact_amount=true concurrent_payment_retry=true register_and_report_match=true authorized_rtl_print=true");
 // Real authenticated asset-register search through Next, PostgREST and PostgreSQL.
 // Only synthetic assets and policy settings in this disposable stack.
 psql(`INSERT INTO public.institutional_policy_settings(setting_key,category,label,value_text,value_type,effective_from,version,status,created_by,approved_by,approved_at,approval_reference)
 VALUES('assets.options','Assets','Synthetic asset search options',
 '{"categories":[{"value":"IT equipment"}],"currencies":[{"value":"IQD","label":"Iraqi Dinar"}],"useful_life_months":[12],"residual_value_max_percent":10,"require_supporting_document":false,"capitalization_thresholds":[],"depreciation_start_conventions":[]}',
 'json','2026-01-01',1,'active','${maker.id}','${reviewer.id}',now(),'SYN-ASSET-SEARCH');`);
 const assetTags=["LAB_0042","LABX0042","LAB%0042*",'LAB"\\0042',"LAB (Room 2),.:" ];
 for (const [index,asset_tag] of assetTags.entries()) {
  await call(testerSession,"/api/assets",201,{
   asset_tag,asset_name:`Synthetic test equipment ${index+1}`,category:"IT equipment",
   acquisition_date:"2026-01-01",depreciation_start_date:"2026-01-01",acquisition_cost:"100.00",
   residual_value:"0.00",useful_life_months:12,currency_code:"IQD"
  });
 }
 async function findAssets(term,expected) {
  const endpoint="/api/assets?"+new URLSearchParams({q:term,as_of_date:"2026-12-22"});
  const found=await json(testerSession,endpoint,200);
  assert.equal(found.pagination.total,expected.length);
  assert.deepEqual(found.assets.map(row=>row.asset_tag).sort(),[...expected].sort());
 }
 for(const tag of assetTags) await findAssets(tag,[tag]);
 await findAssets("lab",assetTags);
 await findAssets("test equipment 2",["LABX0042"]);
 await findAssets("LABZ0042",[]);
 await call(outsiderSession,"/api/assets?q=LAB_0042",403);
 console.log("ASSET_SEARCH_HTTP_PASS exact_tag=true partial_case_insensitive=true literal_special_characters=true name_search=true permission_denial=true");
 // A real Chromium harness exercises the existing portal on this exact isolated
 // stack. Its network-failure fixtures are local browser intercepts only; no
 // hosted credentials or data are accepted. Failure is never a silent skip.
 if (!process.env.SU_IFMS_BROWSER_PYTHON) throw new Error("Required isolated browser runtime was not prepared.");
 const browserEvidence=run(process.env.SU_IFMS_BROWSER_PYTHON,["scripts/browser-acceptance-check.py"],JSON.stringify({app:appUrl,api:apiUrl,email:tester.email,limitedEmail:browserLimited.email,password}));
 console.log(browserEvidence);
 for(const marker of ["BROWSER_RUNTIME_PASS","BROWSER_LOGIN_PASS","BROWSER_BUDGET_PASS","BROWSER_BUDGET_LOCALIZATION_PASS","BROWSER_STUDENT_PASS","BROWSER_EXCHANGE_PASS","BROWSER_HR_HISTORY_PASS","BROWSER_HR_PICKER_PASS","BROWSER_HR_POLICY_PASS","BROWSER_REQUISITION_PASS","BROWSER_AI_SIB_PASS","BROWSER_AI_RECOVERY_PASS","BROWSER_AI_ACCOUNT_SWITCH_PASS","BROWSER_ACCOUNTING_PRECISION_PARENT_PASS","BROWSER_PAYROLL_RUN_CONTEXT_PASS"]) {
   assert.ok(browserEvidence.split("\n").some(line=>line.startsWith(marker)), "Missing browser evidence: "+marker);
 }
} finally {
 if(app)app.kill("SIGTERM");
 if(aiFixture){aiFixture.closeAllConnections();aiFixture.close();}
 if(started)try{cli("stop","--no-backup");}catch(error){console.warn("Runner cleanup deferred:",error.message);}
 rmSync(root,{recursive:true,force:true});
}
