import type { AiLanguage,AiModuleId } from "./catalog";

type Control={id:string;applies:readonly AiModuleId[];EN:string;KU:string;AR:string};
/** Verified application workflow boundaries, never institution-specific rates or
 * configurable policy values. These protect operators against model mistakes. */
const controls:readonly Control[]=[
 {id:"schedule-owner",applies:["hr","attendance"],EN:"Individual working schedules and schedule assignments belong in Attendance & Scheduling. HR organizational assignments and employment contracts are separate.",KU:"خشتەی کاری تاکەکەسی و دیاریکردنی خشتە لە بەشی ئامادەبوون و خشتەی کارە. دیاریکردنی شوێنی ڕێکخراوەیی و گرێبەستی کار لە سەرچاوە مرۆییەکان جیاوازن.",AR:"جداول العمل الفردية وتعييناتها تتم في الحضور وجدولة العمل. تعيينات الهيكل التنظيمي وعقود العمل في الموارد البشرية منفصلة."},
 {id:"attendance-evidence",applies:["attendance"],EN:"An incomplete existing attendance record requires review or a controlled correction, not a duplicate daily record. A register count alone does not establish an employee's attendance.",KU:"تۆماری ئامادەبوونی ناتەواو پێویستی بە پێداچوونەوە یان چاککردنەوەی کۆنترۆڵکراو هەیە، نەک تۆمارکردنی دووبارە. ژمارەی تۆمارەکان بەڵگەی ئامادەبوونی کارمەند نییە.",AR:"سجل الحضور القائم غير المكتمل يحتاج إلى مراجعة أو تصحيح منضبط، وليس سجلاً يومياً مكرراً. عدد السجلات وحده لا يثبت حضور موظف."},
 {id:"attendance-handoff",applies:["attendance","payroll"],EN:"Daily attendance approval is not financial-impact approval. Calculate, review and independently approve the financial-impact period, then export and acknowledge its eligible approved version before Payroll consumes it.",KU:"پەسەندکردنی ئامادەبوونی ڕۆژانە پەسەندکردنی کاریگەری دارایی نییە. ماوەی کاریگەری دارایی هەژمار و پێداچوونەوە و سەربەخۆ پەسەند بکە، پاشان وەشانی پەسەندکراوی شیاو بگوازەوە و پشتڕاست بکەوە پێش بەکارهێنان لە مووچە.",AR:"اعتماد الحضور اليومي ليس اعتماد الأثر المالي. احسب فترة الأثر المالي وراجعها واعتمدها بصورة مستقلة، ثم صدّر النسخة المعتمدة المؤهلة وأقرّ استلامها قبل استهلاكها في الرواتب."},
 {id:"payroll-source",applies:["payroll"],EN:"Payroll periods and accounting periods are separate. Missing authorized accounting mappings block finalization. A mapping withheld from the AI is not evidence that it is missing; inspect the authorized configuration. Use the Payroll source-journal integration; do not create a manual journal as a workaround.",KU:"ماوەی مووچە و ماوەی ژمێریاری جیاوازن. نەبوونی پەیوەندییە ژمێریارییە پەسەندکراوەکان تەواوکردن ڕادەگرێت. ئەوەی زانیاری هاوبەش نەکراوە لەگەڵ AI بەڵگەی نەبوونی نییە؛ ڕێکخستنی مۆڵەتپێدراو بپشکنە. تۆمارە ژمێریارییە سەرچاوەییەکانی مووچە بەکاربهێنە، نەک تۆمارێکی دەستی بۆ تێپەڕاندنی کۆنترۆڵ.",AR:"فترات الرواتب والفترات المحاسبية منفصلة. غياب روابط الحسابات المعتمدة يمنع الإنهاء. عدم مشاركة الربط مع الذكاء الاصطناعي لا يعني أنه مفقود؛ تحقق من الإعدادات المصرح بها. استخدم تكامل قيود المصدر للرواتب، ولا تستبدله بقيد يدوي لتجاوز الضوابط."},
 {id:"source-journal",applies:["tuition","grants","expenses","assets"],EN:"Use the operational module's authorized source-journal integration. Corrections preserve original transactions; missing policy or account mapping must be resolved before processing, never bypassed by an unrelated manual journal.",KU:"پەیوەندی تۆماری سەرچاوەی بەشی کارگێڕی بە مۆڵەت بەکاربهێنە. چاککردنەوە مامەڵەی سەرەکی دەپارێزێت؛ نەبوونی سیاسەت یان پەیوەندی هەژمار پێش بەڕێوەبردن دەبێت چارەسەر بکرێت.",AR:"استخدم تكامل قيد المصدر المصرح به للوحدة التشغيلية. تحافظ التصحيحات على المعاملات الأصلية؛ يجب حل غياب السياسة أو ربط الحسابات قبل المعالجة دون قيد يدوي بديل."},
 {id:"journal-review",applies:["journals","ledger"],EN:"A proposed journal is not saved, submitted, approved or posted. A human checks source evidence, exact amounts, eligible accounts and an open period; the creator cannot independently approve the entry.",KU:"تۆماری پێشنیارکراو پاشەکەوت، نێردراو، پەسەند یان پۆست نەکراوە. مرۆڤ بەڵگە، بڕ، هەژمار و ماوەی کراوە دەپشکنێت؛ دروستکەر ناتوانێت تۆمارەکە سەربەخۆ پەسەند بکات.",AR:"القيد المقترح غير محفوظ أو مقدم أو معتمد أو مرحّل. يتحقق الموظف من الأدلة والمبالغ والحسابات والفترة المفتوحة؛ ولا يجوز للمنشئ اعتماد قيده بصورة مستقلة."},
 {id:"procurement-match",applies:["procurement"],EN:"Match accepted receipt lines, order lines and invoice lines using the approved tolerance. Do not infer accepted quantities from the order's amount or status.",KU:"هێڵە وەرگیراوەکان، فەرمانی کڕین و پسوولە لەگەڵ سنووری پەسەندکراو بەراورد بکە. لە بڕ یان دۆخی فەرمانەکەوە بڕی وەرگیراو مەخەمڵێنە.",AR:"طابق بنود الاستلام المقبولة وأمر الشراء والفاتورة وفق التفاوت المعتمد. لا تستنتج الكميات المقبولة من مبلغ أمر الشراء أو حالته."},
 {id:"policy-integrity",applies:["settings","budget"],EN:"Only an authorized approved policy version valid on the relevant date controls institutional decisions. Draft, expired or missing configurations must not be substituted with assumed rules.",KU:"تەنها وەشانی سیاسەتی پەسەندکراو و دروست لە بەرواری پەیوەندیدار بڕیارەکان کۆنترۆڵ دەکات. سیاسەتی ڕەشنووس، بەسەرچوو یان نەبوو بە یاسای خەمڵێنراو جێگیر مەکە.",AR:"لا تحكم القرارات المؤسسية إلا نسخة سياسة مصرح بها ومعتمدة وسارية في التاريخ المعني. لا تستبدل المسودات أو السياسات المنتهية أو الناقصة بقواعد مفترضة."}
];
export function workflowControls(modules:readonly AiModuleId[],language:AiLanguage):string[]{
 return controls.filter(c=>c.applies.some(m=>modules.includes(m))).map(c=>c[language]);
}

/** Detect the specific unsafe workflow contradictions exposed by live tests.
 * This is defense in depth, not a claim that all generated advice is correct. */
export function contradictsWorkflow(answer:string,modules:readonly AiModuleId[]):boolean{
 const text=answer.replace(/[*_]/g,"").replace(/\s+/g," ");
 const positive=(pattern:RegExp)=>{
   for(const match of text.matchAll(new RegExp(pattern.source,pattern.flags+"g"))){
    const around=text.slice(Math.max(0,(match.index??0)-35),(match.index??0)+match[0].length);
    if(!/(?:\b(?:do not|must not|should not|cannot|never|avoid|not)\b|لا |ليس |عدم |نابێت|مەکە)/iu.test(around))return true;
   }
   return false;
 };
 if(modules.includes("hr")||modules.includes("attendance")){
  if(positive(/(?:update|create|modify|change|record|assign).{0,65}(?:working |employee.s )?schedule.{0,55}\b(?:in|within|via) (?:the )?(?:HR|Human Resources) module/i))return true;
  if(positive(/(?:تحديث|تعديل|إنشاء|تعيين).{0,60}جدول.{0,45}(?:في|ضمن) (?:وحدة|قسم) الموارد البشرية/i))return true;
  if(positive(/(?:خشتەی کار|خشتەی کاری).{0,50}(?:لە|ناو) بەشی سەرچاوە مرۆییەکان.{0,45}(?:دروست|بگۆڕ|نوێ)/i))return true;
 }
 if(modules.includes("attendance")||modules.includes("payroll")){
  if(positive(/(?:attendance approval|approval of (?:the )?(?:daily )?attendance|approval updates|approved attendance record).{0,75}(?:automatically |now )?(?:generates|creates|triggers|updates|sends).{0,60}(?:financial.impact|handoff)/i))return true;
  if(positive(/(?:daily attendance )?approval (?:automatically )?(?:updates|creates|generates|triggers).{0,45}(?:financial.impact period|financial.impact handoff)/i))return true;
  if(positive(/(?:0|zero) records.{0,85}(?:a |the )?(?:new )?(?:daily attendance |attendance )?record (?:must|should|needs to) (?:be )?(?:added|created|entered)/i))return true;
  if(positive(/(?:0|zero|no) records.{0,85}(?:must|need to|should).{0,35}(?:add|create|enter) (?:a |the )?(?:new |manual )?(?:attendance|record|entry)/i))return true;
  if(positive(/اعتماد الحضور.{0,65}(?:ينشئ|يرسل|يولّد|يولد) تلقائياً.{0,60}(?:الأثر المالي|التسليم)/i))return true;
 }
 if(positive(/(?:withheld|not shared with (?:the )?AI).{0,75}(?:so|therefore|means|thus).{0,55}(?:missing|absent|unconfigured|will block|cannot finali[sz]e)/i))return true;
 if(modules.includes("payroll")){
  if(positive(/(?:instead|workaround|bypass).{0,55}(?:manual |manually )(?:journal|posting)/i))return true;
  if(positive(/(?:manual |manually )(?:journal|posting).{0,60}(?:workaround|bypass)/i))return true;
 }
 return false;
}
