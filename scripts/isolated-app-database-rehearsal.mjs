import assert from "node:assert/strict";
import { execFileSync, spawn } from "node:child_process";
import { mkdtempSync, readdirSync, readFileSync, writeFileSync, copyFileSync, rmSync } from "node:fs";
import { tmpdir } from "node:os";
import path from "node:path";
import { randomBytes, randomUUID } from "node:crypto";
import { createClient } from "@supabase/supabase-js";
import { createServerClient } from "@supabase/ssr";

if (!process.env.GITHUB_ACTIONS || process.env.GITHUB_REF !== "refs/heads/qa/financial-integrity-stack") throw new Error("Dedicated GitHub runner only.");
const root = mkdtempSync(path.join(tmpdir(), "ifms-isolated-stack-"));
const project = "ifms-stack-" + randomBytes(5).toString("hex");
const container = "supabase_db_" + project;
const appUrl = "http://127.0.0.1:3137";
const baseLast = "20261223113000";
const files = readdirSync("supabase/migrations").filter(file => /^\d{14}_.+\.sql$/.test(file)).sort();
let app;
let started = false;
let appOutput = "";
function run(cmd,args,input) {
 try { return execFileSync(cmd,args,{input,encoding:"utf8",maxBuffer:8*1024*1024,stdio:[input===undefined?"ignore":"pipe","pipe","pipe"]}).trim(); }
 catch (error) {
  const safe = String(error.stderr ?? "").split("\n").filter(line=>/^(ERROR:|psql:|failed to|Error response from daemon)/.test(line)).slice(-4);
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
 assert.equal(oldVersions.length,94);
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
 const maker=await actor("fixture-maker"), reviewer=await actor("fixture-reviewer"), outsider=await actor("fixture-outsider");
 psql(`
 INSERT INTO public.roles(name,description) VALUES ('Integration maker','Synthetic runner'),('Integration reviewer','Synthetic runner');
 INSERT INTO public.role_permissions(role_id,permission_id)
 SELECT r.id,p.id FROM public.roles r CROSS JOIN public.permissions p
 WHERE (r.name='Integration maker' AND (p.module,p.action) IN (
 ('student_finance','view'),('student_finance','create'),('student_finance','manage_enrollments'),
 ('tuition','view'),('tuition','manage_schedules'),('tuition','approve_schedules'),('tuition','create_accounts'),('tuition','record_payments'),
 ('reports','view'),('reports','view_student_finance'),('reports','export_student_finance')))
 OR (r.name='Integration reviewer' AND (p.module,p.action) IN (
 ('student_finance','view'),('tuition','view'),('tuition','approve_schedules'),('tuition','approve_plans'),('reports','view'),('reports','view_student_finance')));
 INSERT INTO public.user_roles(user_id,role_id) SELECT '${maker.id}',id FROM public.roles WHERE name='Integration maker';
 INSERT INTO public.user_roles(user_id,role_id) SELECT '${reviewer.id}',id FROM public.roles WHERE name='Integration reviewer';
 INSERT INTO public.institutional_policy_settings(setting_key,category,label,value_text,value_type,effective_from,version,status,created_by,approved_by,approved_at,approval_reference) VALUES
 ('student_finance.academic_options','Student Finance','Synthetic academic test options','{"study_levels":[{"value":"Bachelor"}],"study_modes":[{"value":"morning"}]}','json','2026-01-01',1,'active','${maker.id}','${reviewer.id}',now(),'SYN-ACADEMIC'),
 ('tuition.options','Student Finance','Synthetic Tuition options','{"currencies":[{"value":"IQD"}],"payment_methods":[{"value":"cash"}]}','json','2026-01-01',1,'active','${maker.id}','${reviewer.id}',now(),'SYN-TUITION');
 `);
 app=spawn("node",["node_modules/next/dist/bin/next","dev","--hostname","127.0.0.1","--port","3137"],{
  env:{...process.env,NEXT_TELEMETRY_DISABLED:"1",NEXT_PUBLIC_SUPABASE_URL:apiUrl,NEXT_PUBLIC_SUPABASE_PUBLISHABLE_KEY:publicKey},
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
   headers:{cookie:Array.from(jar,([k,v])=>k+"="+encodeURIComponent(v)).join("; "),...(body?{"content-type":"application/json"}:{})},
   ...(body?{body:JSON.stringify(body)}:{})});
  if(response.status!==expected) throw new Error(endpoint+" returned "+response.status+" expected "+expected+": "+(await response.text()).slice(0,350));
  return response;
 }
 const empty=new Map();
 assert.match((await (await call(empty,"/login",200)).text()),/SU-IFMS/);
 await call(empty,"/api/tuition",401);
 const makerSession=await login(maker), reviewSession=await login(reviewer), outsiderSession=await login(outsider);
 assert.equal((await (await call(makerSession,"/api/me",200)).json()).userId,maker.id);
 await call(outsiderSession,"/api/tuition",403);
 console.log("AUTH_PASS login=true authenticated_cookie=true unauthenticated_and_unprivileged_denied=true");
 const json=async(...args)=>(await call(...args)).json();
 let register=await json(makerSession,"/api/tuition?policy_date=2026-12-22",200);
 assert.equal(register.rows.length,0);
 const student={student_number:"SYN-STACK-01",full_name:"Synthetic Integration Student",admission_date:"2026-12-01",academic_year:"2026-2027",faculty_name:"Synthetic Faculty",department_name:"Synthetic Department",study_level:"Bachelor",study_mode:"morning",enrollment_start_date:"2026-12-22",is_current:true};
 const {id:studentId}=await json(makerSession,"/api/student-finance/students",201,student);
 const tuition=(session,code,body)=>json(session,"/api/tuition",code,body);
 const {id:schedule}=await tuition(makerSession,200,{action:"schedule",...student,annual_fee:"100",currency:"IQD",effective_from:"2026-12-01",source_reference:"Synthetic integration"});
 await tuition(makerSession,403,{action:"activate_schedule",id:schedule,approval_reference:"SYN-SELF"});
 await tuition(reviewSession,200,{action:"activate_schedule",id:schedule,approval_reference:"SYN-INDEPENDENT"});
 const {id:plan}=await tuition(makerSession,200,{action:"plan",name:"Synthetic plan",academic_year:"2026-2027",source_reference:"Synthetic plan",effective_from:"2026-12-22",lines:[{percentage:100,due_date:"2026-12-22",label:"Synthetic installment"}]});
 await tuition(reviewSession,200,{action:"activate_plan",id:plan,approval_reference:"SYN-INDEPENDENT"});
 await tuition(makerSession,200,{action:"assess",student_id:studentId,schedule_id:schedule,plan_id:plan});
 register=await json(makerSession,"/api/tuition?year=2026-2027",200);
 assert.equal(register.rows.length,1);
 const installment=register.rows[0].installment_id;
 const payment={action:"payment",installment_id:installment,request_id:randomUUID(),payment_date:"2026-12-22",payment_method:"cash",reference_number:"SYN-INTEGRATION-RETRY",amount:"10.01"};
 await tuition(makerSession,400,{...payment,amount:"10.005"});
 const [first,second]=await Promise.all([tuition(makerSession,200,payment),tuition(makerSession,200,payment)]);
 assert.equal(first.id,second.id);
 await tuition(makerSession,409,{...payment,amount:"10.02"});
 register=await json(makerSession,"/api/tuition?year=2026-2027",200);
 assert.equal(register.receipts.length,1);
 assert.equal(Number(register.rows[0].paid_amount),10.01);
 assert.equal(Number(register.rows[0].outstanding_amount),89.99);
 const report="/api/financial-reports/tuition?report=19&year=2026-2027";
 const result=await json(reviewerSession,report,200);
 assert.equal(Number(result.totals.collected),10.01);
 assert.equal(Number(result.totals.outstanding),89.99);
 await call(reviewSession,report+"&format=pdf&language=KU",403);
 const print=await call(makerSession,report+"&format=pdf&language=KU",200);
 assert.match(print.headers.get("content-type"),/^text\/html/);
 assert.match(await print.text(),/dir="rtl"/);
 console.log("FINANCIAL_HTTP_PASS independent_approval=true exact_amount=true concurrent_payment_retry=true register_and_report_match=true authorized_rtl_print=true");
} finally {
 if(app)app.kill("SIGTERM");
 if(started)try{cli("stop","--no-backup");}catch(error){console.warn("Runner cleanup deferred:",error.message);}
 rmSync(root,{recursive:true,force:true});
}
