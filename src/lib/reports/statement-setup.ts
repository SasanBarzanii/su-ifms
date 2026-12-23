export const statementNumbers = [2,3,60,62,63] as const;
export type StatementNumber = typeof statementNumbers[number];
export const isStatementNumber=(n:number):n is StatementNumber=>(statementNumbers as readonly number[]).includes(n);
export const statementUsesAsOf=(n:number)=>n===2||n===62||n===63;
export const statementExportLimit=2000;
export const statementSetups = {
 2: {
  title:["Balance Sheet","ترازنامە","قائمة المركز المالي"],
  help:["Enter a certified opening snapshot and map each account used after that date. Opening balances are debit-positive and credit-negative, with trailing decimals entered as text. Include zero opening balances for accounts used later. The opening date itself is excluded from ledger activity.",
    "تۆماری سەرەتایی پەسەندکراو و نەخشەی هەموو هەژمارە بەکارهاتووەکان دوای ئەو ڕۆژە دابنێ. باڵانسی قەرزدار ئەرێنی و قەرزدەر نەرێنییە؛ بڕەکان وەک دەق بنووسە. بۆ هەژماری نوێ باڵانسی سەرەتایی سفر دابنێ. ڕۆژی سەرەتا لە جوڵەی دەفتەر ناژمێردرێت.",
    "أدخل لقطة افتتاحية معتمدة واربط كل حساب مستخدم بعدها. الرصيد المدين موجب والدائن سالب، وتكتب المبالغ كنص. أدرج رصيداً افتتاحياً صفرياً للحسابات المستخدمة لاحقاً. لا تُحتسب حركة يوم الافتتاح ضمن حركة الأستاذ."],
  template:{opening_date:null,opening_basis:null,ledger_currency:null,mappings:[{account_code:null,section:null,line:null,opening_balance:null}],certified_complete:false},
  csvKey:"mappings",
 },
 3: {
  title:["Cash Flow Statement","ڕاپۆرتی جوڵەی نەقدینە","قائمة التدفقات النقدية"],
  help:["Select the direct or indirect method, certified opening and closing cash, and the cash-equivalent account codes. Assign each non-zero net cash journal to activity lines with evidence. A journal can be split; the split and the opening-to-closing movement must reconcile exactly.",
    "شێوازی ڕاستەوخۆ یان ناڕاستەوخۆ، نەقدینەی سەرەتا و کۆتایی پەسەندکراو و کۆدی هەژمارە هاوتاکانی نەقد دیاری بکە. تۆماری نەقدی ناسفر بە پۆلی چالاکی و بەڵگە دابەش بکە. کۆی دابەشکراو و جوڵەی سەرەتا تا کۆتایی دەبێت یەک بگرنەوە.",
    "اختر الطريقة المباشرة أو غير المباشرة والأرصدة النقدية الافتتاحية والختامية المعتمدة ورموز حسابات النقد وما يعادله. صنّف كل قيد صافٍ غير صفري بحسب النشاط مع الدليل. يجوز تجزئة القيد ويجب أن تتطابق التجزئة وحركة الافتتاح إلى الإقفال بدقة."],
  template:{method:null,ledger_currency:null,opening_cash:null,closing_cash:null,cash_accounts:[],operating_activities:[],operating_adjustments:[],movements:[{journal_number:null,activity:null,amount:null,evidence:null}],certified_complete:false},
  csvKey:"movements",
 },
 60: {
  title:["Departmental Financial Performance","ئەدای داراییی بەشەکان","الأداء المالي للأقسام"],
  help:["Choose the University's department type code and attribute every posted revenue/expense line to the relevant named organizational version. Splits must match the posted line exactly. Use credit-minus-debit amounts, including reversals.",
    "کۆدی جۆری بەشی زانکۆ دیاری بکە و هەر هێڵێکی داهات یان خەرجی تۆمارکراو بە وەشانی یەکەکە ببەستەوە. دابەشکردنەکان دەبێت بە تەواوی لەگەڵ هێڵی تۆمارکراو بگونجێن. بڕی قەرزدەر کەم قەرزدار، لەگەڵ پێچەوانەکان، بەکاربهێنە.",
    "اختر رمز نوع القسم المعتمد في الجامعة وانسب كل سطر إيراد أو مصروف مرحّل إلى إصدار الوحدة المعني. يجب أن يطابق التقسيم مبلغ السطر بدقة. استخدم الدائن ناقص المدين بما في ذلك القيود العكسية."],
  template:{ledger_currency:null,department_type:null,attribution:[{journal_number:null,line_number:null,unit_version_id:null,amount:null}],certified_complete:false},
  csvKey:"attribution",
 },
 62: {
  title:["Outstanding Obligations","پابەندییە ماوەکان","الالتزامات القائمة"],
  help:["Import a reconciled open-item list and control totals by currency. Use one stable ID per underlying obligation even when it appears in multiple sources. Document the approved scope; this is a dated snapshot, not a live legal completeness assertion.",
    "لیستی پابەندییە ماوە یەکلاکراوەکان و کۆی کۆنترۆڵ بەپێی دراو هاوردە بکە. هەر پابەندییەک ناسێنەرێکی یەکتا هەبێت تەنانەت ئەگەر لە چەند سەرچاوەدا هەبێت. چوارچێوەی پەسەندکراو بەڵگەدار بکە؛ ئەمە تۆماری بەرواردارە.",
    "استورد قائمة بنود مفتوحة مطابقة وإجماليات رقابية حسب العملة. استخدم معرفاً ثابتاً واحداً لكل التزام ولو ظهر في عدة مصادر. وثّق النطاق المعتمد؛ فهذا كشف مؤرخ وليس إثباتاً آلياً للاكتمال القانوني."],
  template:{scope_reference:null,obligations:[{obligation_id:null,category:null,currency:null,evidence:null,gross:null,settled_or_released:null}],control_totals:[{currency:null,outstanding:null}],certified_complete:false},
  csvKey:"obligations",
 },
 63: {
  title:["Financial Risk Indicators","نیشاندەرەکانی مەترسیی دارایی","مؤشرات المخاطر المالية"],
  help:["Define each approved indicator, its measured value or source observation, the comparison and threshold, its responsible owner and response. Only the configured comparison is applied; the system does not choose a threshold or severity.",
    "هەر نیشاندەر، بەهای پێوانەکراو یان بەڵگەی سەرچاوە، بەراورد و سنوور، بەرپرسیار و وەڵام دیاری بکە. تەنها بەراوردی ڕێکخراو جێبەجێ دەکرێت؛ سیستەم سنوور یان ئاستی مەترسی دیاری ناکات.",
    "حدد المؤشر المعتمد وقيمته المقاسة أو مشاهدته الموثقة والمقارنة والحد والمسؤول والاستجابة. لا تُطبّق إلا المقارنة المهيأة؛ لا يختار النظام الحد أو الشدة."],
  template:{assessment_reference:null,indicators:[{code:null,indicator:null,unit:null,observed:null,comparison:null,threshold:null,owner_reference:null,response:null,evidence:null}],certified_complete:false},
  csvKey:"indicators",
 },
} as const;

export function parseStatementCsv(input:string,headers:readonly string[]):Record<string,string>[] {
 const rows:string[][]=[];let row:string[]=[],cell="",quoted=false,closed=false;
 for(let i=0;i<input.length;i++){
  const c=input[i];
  if(quoted){
   if(c==='"'){if(input[i+1]==='"'){cell+='"';i++;}else{quoted=false;closed=true;}}
   else cell+=c;
  }else if(c==='"'&&!cell&&!closed){quoted=true;}
  else if(c===","||c==="\n"||c==="\r"){
   row.push(cell);cell="";closed=false;
   if(c!==","){if(c==="\r"&&input[i+1]==="\n")i++;rows.push(row);row=[];}
  }else if(closed||c==='"'){throw new Error("statement_invalid_csv");}
  else cell+=c;
 }
 if(quoted)throw new Error("statement_invalid_csv");
 if(cell||row.length||closed){row.push(cell);rows.push(row);}
 const nonblank=rows.filter(r=>r.length!==1||r[0].trim());
 const names=nonblank.shift()?.map(s=>s.trim().replace(/^\uFEFF/,""))??[];
 if(names.length!==headers.length||new Set(names).size!==headers.length||!headers.every(h=>names.includes(h))||nonblank.length>15000)
  throw new Error("statement_invalid_csv");
 return nonblank.map(values=>{
  if(values.length!==names.length)throw new Error("statement_invalid_csv");
  return Object.fromEntries(names.map((name,i)=>[name,values[i].trim()]));
 });
}

export const statementError = {
 statement_completeness_required:["Certify completeness and supply the requested inputs.","تەواوی داتا پشتڕاست بکەرەوە و زانیاریی پێویست دابین بکە.","أقرّ اكتمال البيانات وقدّم المدخلات المطلوبة."],
 statement_invalid_rows:["Check the file structure and that the row count is within the limit.","پێکهاتەی فایل و سنووری ژمارەی هێڵەکان بپشکنە.","تحقق من بنية الملف ومن أن عدد الصفوف ضمن الحد."],
 statement_invalid_decimal:["Enter exact amounts as text, using a decimal point and no group separators.","بڕی ورد وەک دەق بنووسە؛ خاڵی دەهەمی بەکاربهێنە و جیاکەرەوە دانەنێ.","أدخل المبالغ الدقيقة كنص بنقطة عشرية ودون فواصل آلاف."],
 statement_invalid_account_mapping:["Use valid, unique posting accounts and compatible statement sections.","هەژماری تۆمارکاریی دروست و یەکتا لە بەشی گونجاودا بەکاربهێنە.","استخدم حسابات ترحيل صالحة وفريدة وأقسام قوائم متوافقة."],
 statement_opening_unbalanced:["Imported opening debits and credits do not balance.","قەرزدار و قەرزدەری سەرەتایی هاوردەکراو یەکسان نین.","الأرصدة الافتتاحية المدينة والدائنة المستوردة غير متوازنة."],
 statement_unmapped_posted_accounts:["Map all accounts with posted activity after the opening date.","هەموو هەژمارە چالاکەکانی دوای ڕۆژی سەرەتا ببەستەوە.","اربط جميع الحسابات ذات الحركة المرحلة بعد تاريخ الافتتاح."],
 statement_ledger_unbalanced:["The posted ledger movements do not balance. Reconcile the ledger first.","جوڵە تۆمارکراوەکانی دەفتەر هاوسەنگ نین؛ سەرەتا دەفتەر یەکلا بکەرەوە.","حركات الأستاذ المرحلة غير متوازنة. سوِّ الأستاذ أولاً."],
 statement_cash_method_required:["Choose direct or indirect. No method is assumed.","شێوازی ڕاستەوخۆ یان ناڕاستەوخۆ هەڵبژێرە؛ هیچ شێوازێک مەزەندە نەکراوە.","اختر الطريقة المباشرة أو غير المباشرة. لا تُفترض أي طريقة."],
 statement_cash_classification_mismatch:["Classify the net cash activity of every journal and reconcile its split amounts.","جوڵەی نەقدینەی هەر تۆمار پۆلێن بکە و بڕە دابەشەکان یەکلا بکەرەوە.","صنّف صافي النقد لكل قيد وطابق مبالغ تجزئته."],
 statement_cash_indirect_not_reconciled:["The posted result plus the evidenced adjustments must equal classified operating cash.","ئەنجامی تۆمارکراو لەگەڵ ڕێکخستنە بەڵگەدارەکان دەبێت لەگەڵ نەقدینەی کارپێکردن یەکسان بێت.","يجب أن تساوي النتيجة المرحلة مضافاً إليها التسويات الموثقة النقد التشغيلي المصنف."],
 statement_cash_not_reconciled:["Opening cash plus posted net cash does not equal closing cash.","نەقدینەی سەرەتا لەگەڵ جوڵەی تۆمارکراو یەکسان نییە بە نەقدینەی کۆتایی.","النقد الافتتاحي مضافاً إليه صافي النقد المرحّل لا يساوي النقد الختامي."],
 statement_department_attribution_mismatch:["Check unit versions and allocate all posted revenue and expense lines exactly once in total.","وەشانی یەکەکان بپشکنە و هەموو هێڵەکانی داهات و خەرجی بە وردی دابەش بکە.","تحقق من إصدارات الوحدات وطابق إجمالي توزيع كل سطر إيراد ومصروف مرحّل مرة واحدة."],
 statement_obligations_not_reconciled:["Remove duplicate obligations and reconcile outstanding totals by currency.","پابەندیی دووبارە بسڕەوە و کۆی ماوەکان بەپێی دراو یەکلا بکەرەوە.","أزل الالتزامات المكررة وطابق إجمالي البنود المفتوحة حسب العملة."],
 statement_invalid_indicator:["Use unique indicator codes and a supported comparison.","کۆدی یەکتای نیشاندەر و بەراوردی ڕێگەپێدراو بەکاربهێنە.","استخدم رموز مؤشرات فريدة ومقارنة مدعومة."],
 statement_independent_reviewer_required:["A different authorized reviewer must decide this draft.","پشکنەرێکی دیکەی ڕێگەپێدراو دەبێت بڕیار بدات.","يجب أن يبتّ مراجع مخوّل آخر في هذه المسودة."],
 statement_stale_version:["A newer revision has already been approved.","وەشانی نوێتر پەسەند کراوە.","سبق اعتماد إصدار أحدث."],
 statement_changed_since_draft:["The underlying figures changed. Compare the source and prepare a new draft.","ژمارەکانی سەرچاوە گۆڕاون؛ سەرچاوە بپشکنە و ڕەشنووسێکی نوێ دروست بکە.","تغيرت الأرقام الأساسية. راجع المصدر وأعد مسودة جديدة."],
 statement_invalid_csv:["Use the blank CSV template and keep its column names.","قاڵبی بەتاڵی CSV بەکاربهێنە و ناوی ستوونەکان مەگۆڕە.","استخدم قالب CSV الفارغ واحتفظ بأسماء الأعمدة."],
 statement_ledger_currency_missing:["Configure the authoritative ledger currency before using this official statement.","پێش بەکارهێنانی ئەم بەیاننامە فەرمییە، دراوی پەسەندکراوی دەفتەری گشتی دیاری بکە.","اضبط عملة دفتر الأستاذ المعتمدة قبل استخدام هذه القائمة المالية الرسمية."],
 statement_ledger_currency_mismatch:["Use the approved ledger currency. This statement does not convert currencies.","دراوی پەسەندکراوی دەفتەری گشتی بەکاربهێنە. ئەم بەیاننامەیە دراو ناگۆڕێت.","استخدم عملة دفتر الأستاذ المعتمدة. هذه القائمة لا تحوّل العملات."],
 statement_invalid_currency:["Enter the approved three-letter currency code.","کۆدی سێ پیتی دراوی پەسەندکراو بنووسە.","أدخل رمز العملة المعتمد المكوّن من ثلاثة أحرف."],
 statement_invalid_date:["Use a valid calendar date.","بەروارێکی دروست بەکاربهێنە.","استخدم تاريخاً تقويمياً صالحاً."],
 statement_invalid_period:["Use a period of up to 366 days, or one date for a snapshot.","ماوەیەک تا ٣٦٦ ڕۆژ یان یەک بەروار بۆ تۆماری بەرواردار بەکاربهێنە.","استخدم فترة لا تتجاوز 366 يوماً، أو تاريخاً واحداً للكشف المؤرخ."],
 statement_invalid_opening_date:["The opening snapshot cannot be after the report date.","تۆماری سەرەتایی نابێت دوای بەرواری ڕاپۆرت بێت.","لا يجوز أن تتجاوز اللقطة الافتتاحية تاريخ التقرير."],
 statement_opening_basis_required:["Confirm the opening basis is an external closing snapshot, not another ledger posting.","پشتڕاست بکەرەوە کە بنەمای سەرەتا تۆماری کۆتاییی دەرەکییە، نەک تۆمارێکی تری دەفتەر.","أكد أن أساس الافتتاح لقطة إقفال خارجية، وليس قيداً آخر في الأستاذ."],
 statement_future_period:["The report date cannot be in the future.","بەرواری ڕاپۆرت نابێت لە داهاتوودا بێت.","لا يجوز أن يكون تاريخ التقرير مستقبلياً."],
 statement_invalid_text:["Enter the missing label, reference or classification within its length limit.","ناو، سەرچاوە یان پۆلێنی ونبوو دەربارەی سنووری درێژی بنووسە.","أدخل التسمية أو المرجع أو التصنيف الناقص ضمن حد الطول."],
 statement_output_limit:["Use a smaller scope or more consolidated statement lines.","چوارچێوەیەکی بچووکتر یان هێڵی زیاتر کورتکراوە بەکاربهێنە.","استخدم نطاقاً أصغر أو سطوراً أكثر تجميعاً."],
} as const;
