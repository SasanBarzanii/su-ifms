import { tReport } from "@/src/lib/reporting-workspace";

export const workspaceModuleLabels = {
 "Executive Dashboard":["Executive Dashboard","داشبۆردی بەڕێوەبەرایەتی","لوحة المعلومات التنفيذية"],
 "General Ledger":["General Ledger","دەفتەری گشتی","دفتر الأستاذ العام"],
 "Journal Entries":["Journal Entries","تۆمارەکانی ڕۆژنامە","قيود اليومية"],
 "Accounting Periods":["Accounting Periods","ماوەکانی ژمێریاری","الفترات المحاسبية"],
 "Chart of Accounts":["Chart of Accounts","پلانی هەژمارەکان","دليل الحسابات"],
 "Student Finance":["Student Finance","دارایی خوێندکاران","مالية الطلبة"],
 "Tuition & Installments":["Tuition & Installments","کرێی خوێندن و قیستەکان","الرسوم الدراسية والأقساط"],
 "Student Grants & Financial Assistance":["Student Grants & Financial Assistance","بەخشین و یارمەتیی دارایی خوێندکاران","المنح والمساعدات المالية للطلبة"],
 "Human Resources":["Human Resources","سەرچاوە مرۆییەکان","الموارد البشرية"],
 "Attendance & Scheduling":["Attendance & Scheduling","ئامادەبوون و خشتەی کار","الحضور وجدولة العمل"],
 "Payroll":["Payroll","مووچە","الرواتب"],
 "Procurement":["Procurement","کڕین و دابینکردن","المشتريات"],
 "Expenses & Suppliers":["Expenses & Suppliers","خەرجی و دابینکەران","المصروفات والموردون"],
 "Budgets & Assets":["Budgets & Assets","بودجە و سامانەکان","الموازنات والأصول"],
 "Financial Reports":["Financial Reports","ڕاپۆرتە داراییەکان","التقارير المالية"],
 "Audit & Compliance":["Audit & Compliance","وردبینی و پابەندبوون","التدقيق والامتثال"],
 "Settings & Users":["Settings & Users","ڕێکخستن و بەکارهێنەران","الإعدادات والمستخدمون"],
} as const;

const groups={
 OVERVIEW:["Overview","پوختە","نظرة عامة"], FINANCE:["Finance","دارایی","المالية"], UNIVERSITY:["University","زانکۆ","الجامعة"],
 WORKFORCE:["Workforce","هێزی کار","القوى العاملة"], OPERATIONS:["Operations","کارگێڕی","العمليات"],
 REPORTING:["Reporting","ڕاپۆرتکردن","التقارير"], SYSTEM:["System","سیستەم","النظام"],
} as const;

export const shellLabels={
 university:["SORAN UNIVERSITY","زانکۆی سۆران","جامعة سوران"],
 financialManagement:["FINANCIAL MANAGEMENT","بەڕێوەبردنی دارایی","الإدارة المالية"],
 portal:["Financial Management Portal","دەروازەی بەڕێوەبردنی دارایی","بوابة الإدارة المالية"],
 finance:["UNIVERSITY FINANCE","دارایی زانکۆ","مالية الجامعة"],
 development:["DEVELOPMENT PREVIEW","پێشبینینی گەشەپێدان","معاينة التطوير"],
 notLive:["Development Preview · Not for live transactions","پێشبینینی گەشەپێدان · بۆ مامەڵەی ڕاستەقینە نییە","معاينة التطوير · ليست للمعاملات الفعلية"],
 open:["Open navigation","کردنەوەی لیست","فتح القائمة"],close:["Close navigation","داخستنی لیست","إغلاق القائمة"],
 loading:["Loading permissions…","بارکردنی دەسەڵاتەکان…","جارٍ تحميل الصلاحيات…"],
 noModules:["No modules are assigned to this account.","هیچ بەشێک بەو هەژمارە نەدراوە.","لم تُخصص أي وحدات لهذا الحساب."],
 noAccess:["No module access","دەسەڵاتی بەش نییە","لا توجد صلاحية للوحدات"],
 contact:["Contact your system administrator to review your permissions.","بۆ پێداچوونەوە بە دەسەڵاتەکانت، پەیوەندی بە بەڕێوەبەری سیستەمەوە بکە.","اتصل بمسؤول النظام لمراجعة صلاحياتك."],
 exchange:["Exchange-rate administration","بەڕێوەبردنی نرخی ئاڵوگۆڕ","إدارة أسعار الصرف"],
 about:["About SU-IFMS","دەربارەی SU-IFMS","نبذة عن SU-IFMS"],createdBy:["Created by","دروستکراوە لەلایەن","طوّره"],
 slogan:["From Human Building towards Nation Building","لە بنیاتنانی مرۆڤەوە بەرەو بنیاتنانی نەتەوە","من بناء الإنسان إلى بناء الوطن"],
 profileLoading:["Loading profile…","بارکردنی پرۆفایل…","جارٍ تحميل الملف الشخصي…"],
 unavailable:["Profile unavailable","پرۆفایل بەردەست نییە","الملف الشخصي غير متاح"],
 noRole:["No role assigned","هیچ ڕۆڵێک دیاری نەکراوە","لم يُعيّن دور"],
} as const;

export const moduleLabel=(name:string,language:string)=>Object.hasOwn(workspaceModuleLabels,name)?tReport(workspaceModuleLabels[name as keyof typeof workspaceModuleLabels],language):name;
export const groupLabel=(name:string,language:string)=>Object.hasOwn(groups,name)?tReport(groups[name as keyof typeof groups],language):name;
export const workspaceLanguage=(language:string)=>language==="KU"?{lang:"ckb",dir:"rtl"}:language==="AR"?{lang:"ar",dir:"rtl"}:{lang:"en",dir:"ltr"};
