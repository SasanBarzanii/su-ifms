"use client";
import { useCallback, useEffect, useMemo, useRef, useState } from "react";
import { createClient } from "@/src/lib/supabase-client";
import { expenseCorrectionPolicyHelp } from "@/src/lib/expense-correction-copy";

import {policyEffectiveStateCopy, type PolicyEffectiveState} from "@/src/lib/policy-effective-display";

const typedPolicyErrors = {
 EN: { whitespace: "Whitespace-only values are invalid. Leave an unconfigured draft empty.", jsonNull: "Enter a configured JSON value, not JSON null." },
 KU: { whitespace: "بەهای تەنها بۆشایی نادروستە. ڕەشنووسی ڕێکنەخراو بەتاڵ بهێڵەرەوە.", jsonNull: "بەهای JSON ـی ڕێکخراو بنووسە، نەک JSON null." },
 AR: { whitespace: "القيم المؤلفة من مسافات فقط غير صالحة. اترك المسودة غير المضبوطة فارغة.", jsonNull: "أدخل قيمة JSON محددة، وليس JSON null." },
} as const;
type PolicySetting = {
 id:string; setting_key:string; category:string; label:string; description:string|null;
 value_text:string|null; value_type:"text"|"number"|"boolean"|"date"|"json";
 effective_from:string|null; effective_to:string|null; operational_effective_to?:string|null; has_operational_interval?:boolean; version:number; status:"draft"|"active"|"superseded"|"withdrawn";
 effective_status?:PolicyEffectiveState; effective_as_of?:string;
 created_by:string; created_at:string; approved_by:string|null; approved_at:string|null; approval_reference:string|null;
};
const words = {
 EN:{title:"Institutional configuration",subtitle:"Create policy settings as drafts, then activate them through separate approval. Unconfigured values remain blank.",importTitle:"Import policy drafts",importHint:"Import a JSON array of institutional settings. Every imported record is saved as a draft only; a different authorized user must approve it before it becomes active.",importPlaceholder:"Paste the university-approved policy records as JSON…",importFile:"Choose a JSON policy file",importButton:"Import as drafts",importLimit:"Maximum 100 records per import.",key:"Setting key (e.g. tuition.master.rate)",category:"Category",label:"Display name",description:"Description",type:"Value type",value:"Value (leave blank until established)",from:"Effective from",to:"Effective to",reference:"Approval reference",create:"Save draft",approve:"Approve & activate",drafts:"Drafts awaiting approval",active:"Active settings",history:"Version history",none:"No settings have been configured.",blank:"Not configured",saved:"Draft saved.",activated:"Setting activated.",error:"Unable to complete the request.",separate:"The draft creator cannot approve their own change.",studentGrantTemplateTitle:"Student Grants configuration template",studentGrantTemplateHint:"Enter institution-defined option values. Each option uses value and optional English, Kurdish and Arabic labels. Each payment frequency must define requires_period. If true, supply entitlement_periods: a non-overlapping list of start_date and end_date pairs in YYYY-MM-DD, with inclusive dates. Payer compatibility maps administration-mode|funding-source to allowed payer values. Each payer must explicitly set funding_responsibility to university_funds or third_party_funds before it can be used. Set allow_third_party_record_void to true only if officially approved.",studentGrantTemplate:"{\n  \"grant_types\": [],\n  \"funding_sources\": [],\n  \"administration_modes\": [],\n  \"payment_frequencies\": [],\n  \"currencies\": [],\n  \"payer_types\": [],\n  \"payment_channels\": [],\n  \"payer_compatibility\": {}\n}",expenseTemplateTitle:"Expenses configuration template",expenseTemplateHint:"Enter only institution-approved expense categories, currencies, payment methods and supporting-document requirements. Leave unapproved values unset. Configure approval thresholds, reimbursement limits, taxes and fees in the separate expenses.workflow policy; the operational expense workflow enforces those approved controls.",expenseTemplate:"{\n  \"categories\": [],\n  \"currencies\": [],\n  \"payment_methods\": [],\n  \"require_supporting_document\": null\n}",budgetTemplateTitle:"Budget Management configuration template",budgetTemplateHint:"Use only approved budget values. Leave unapproved ranges and checks unset. The Budget Management module applies configured controls and records allocations, transfers, and commitments; a saved draft does not activate any policy.",budgetTemplate:"{\n  \"allocation_dimensions\": [],\n  \"approval_thresholds\": [],\n  \"approval_levels\": [],\n  \"commitment_controls\": [],\n  \"transfer_rules\": [],\n  \"revision_rules\": [],\n  \"spending_limits\": [],\n  \"currency_rules\": []\n}",hrTemplateTitle:"Human Resources configuration template",hrTemplateHint:"Enter institution-approved employment types, statuses, job titles, contract types, organisational unit types, assignment types, assignment reasons, qualification types, training types, leave types and leave measurement units. Leave each array empty until established. Leave leave_entitlement_rules empty until defined. Each rule must contain value, leave_type, measurement_unit and explicit boolean flags allow_manual_adjustments, allow_leave_deduction and allow_negative_balance. These flags control adjustments, usage posting and negative balances. Accrual requires an explicit fixed_per_period method, monthly/quarterly/custom frequency, per-period amount, eligible employment types and statuses, and a partial-period decision. eligibility_basis must explicitly be batch_date, meaning the employee's current recorded employment type/status is used when the batch is generated. Optional minimum_service_calendar_days and maximum_balance remain unset unless approved. When proration is enabled, explicitly set proration_basis to calendar_days; when disabled, set it to not_applicable. Batches are generated manually for a defined period and require independent approval. Carry-forward must explicitly set carry_forward_mode to none, all, capped or percentage and carry_forward_scope to total_balance; set carry_forward_limit for capped or carry_forward_percentage for percentage. Negative balances are carried forward only when allow_negative_balance is true; otherwise batch creation is blocked until the balance is resolved. The explicit none mode expires positive balances at the approved period close. No automatic schedule or values are assumed. Performance reviews require explicitly configured performance_review_types and performance_rating_scales; no criteria, weights, scoring calculations or review cycles are assumed. Leave expiry is separate from carry-forward: keep expiry_method unset or set it to never unless an approved rule enables days_after_credit; that method requires expiry_days and an explicit allocation_method of earliest_expiry, oldest_credit or newest_credit. No allocation method is assumed. Expiry is reviewed manually and needs a separate approver. Legacy opening balances do not expire.",hrTemplate:"{\n  \"employment_types\": [],\n  \"employment_statuses\": [],\n  \"job_titles\": [],\n  \"contract_types\": [],\n  \"contract_statuses\": [],\n  \"organisational_unit_types\": [],\n  \"assignment_types\": [],\n  \"assignment_reasons\": [],\n  \"qualification_types\": [],\n  \"training_types\": [],\n  \"leave_types\": [],\n  \"separation_types\": [],\n  \"separation_reasons\": [],\n  \"performance_review_types\": [],\n  \"performance_rating_scales\": [],\n  \"leave_measurement_units\": [],\n  \"leave_entitlement_rules\": [],\n  \"leave_entitlement_rule_template\": {\n    \"value\": \"\",\n    \"leave_type\": \"\",\n    \"measurement_unit\": \"\",\n    \"allow_manual_adjustments\": null,\n    \"allow_leave_deduction\": null,\n    \"allow_negative_balance\": null,\n    \"accrual_method\": null,\n    \"accrual_frequency\": null,\n    \"accrual_amount_per_period\": null,\n    \"eligible_employment_types\": [],\n    \"eligible_employment_statuses\": [],\n    \"prorate_partial_periods\": null,\n    \"proration_basis\": null,\n    \"eligibility_basis\": null,\n    \"minimum_service_calendar_days\": null,\n    \"maximum_balance\": null,\n    \"carry_forward_mode\": null,\n    \"carry_forward_scope\": null,\n    \"carry_forward_limit\": null,\n    \"carry_forward_percentage\": null,\n    \"expiry_method\": null,\n    \"expiry_days\": null,\n    \"allocation_method\": null\n  }\n}",assetTemplateTitle:"Fixed Assets configuration template",assetTemplateHint:"Enter institution-approved asset categories, currencies, useful lives, residual-value limits and supporting-document requirements. Leave unapproved values unset. Configure capitalization minima, depreciation timing and disposal conventions in the separate assets.lifecycle policy; approved lifecycle controls govern the recorded asset transactions.",assetTemplate:"{\n  \"categories\": [],\n  \"currencies\": [],\n  \"useful_life_months\": [],\n  \"residual_value_max_percent\": null,\n  \"require_supporting_document\": null\n}",tuitionTemplateTitle:"Tuition configuration template",tuitionTemplateHint:"Enter only university-approved currency codes and payment-method identifiers. Each option uses a value and optional label, label_en, label_ku and label_ar. Leave both arrays empty until officially established. Activating this policy requires at least one currency and one payment method; the selected version is applied by fee-schedule effective date and payment date.",tuitionTemplate:"{\n  \"currencies\": [],\n  \"payment_methods\": []\n}",tuitionAdjustmentTemplateTitle:"Tuition adjustment policy template",tuitionAdjustmentTemplateHint:"Configure only university-approved adjustment types and calculation methods. Keep both arrays empty until the University establishes them. Set require_policy_reference explicitly to true or false; null or missing values block activation. Each new request records the exact approved adjustment-policy version and the account's currency-policy version.",tuitionAdjustmentTemplate:"{\n  \"adjustment_types\": [],\n  \"calculation_types\": [],\n  \"require_policy_reference\": null\}",tuitionPaymentCorrectionTemplateTitle:"Tuition payment-correction policy template",tuitionPaymentCorrectionTemplateHint:"Configure only institution-approved request types, refund methods, reason categories and explicit rules. Keep arrays empty and all boolean flags null until established. When enabling a request type, every corresponding option list and rule must be explicitly configured. Refund rules cover partial/multiple refunds, settlement evidence, the explicitly selected balance-effective stage and closed periods; reversal rules require their own explicitly selected effective stage. Keep both effective-stage fields null until institutionally decided. Reversal and receipt-void closed-period rules are separate. No refund eligibility, limits, approval thresholds, timing or accounting treatment is assumed.",tuitionPaymentCorrectionTemplate:"{\n  \"request_types\": [],\n  \"refund_methods\": [],\n  \"refund_reasons\": [],\n  \"reversal_reasons\": [],\n  \"receipt_void_reasons\": [],\n  \"require_policy_reference\": null,\n  \"require_supporting_document\": null,\n  \"require_settlement_evidence\": null,\n  \"refund_effective_stage\": null,\n  \"reversal_effective_stage\": null,\n  \"allow_partial_refunds\": null,\n  \"allow_multiple_refunds\": null,\n  \"allow_refund_after_period_close\": null,\n  \"allow_reversal_after_period_close\": null,\n  \"allow_receipt_void_after_period_close\": null\n}",types:{text:"Text",number:"Number",boolean:"True / false",date:"Date",json:"JSON"}},
 KU:{title:"ڕێکخستنی دامەزراوەیی",subtitle:"ڕێکخستنەکان وەک ڕەشنووس دروست دەکرێن و پاشان بە پەسەندکردنی جیاواز چالاک دەکرێن. بەها نەڕێکخراوەکان بەتاڵ دەمێننەوە.",importTitle:"هاوردنی ڕەشنووسی سیاسەتەکان",importHint:"لیستی JSONی ڕێکخستنە دامەزراوەییەکان هاوردە بکە. هەموو تۆمارە هاوردەکراوەکان تەنها وەک ڕەشنووس پاشەکەوت دەکرێن؛ بەکارهێنەرێکی پەسەندکراوی جیاواز دەبێت پێش چالاکبوونیان پەسەندیان بکات.",importPlaceholder:"تۆمارەکانی سیاسەتی پەسەندکراوی زانکۆ وەک JSON دابنێ…",importFile:"فایلی JSONی سیاسەت هەڵبژێرە",importButton:"هاوردەکردن وەک ڕەشنووس",importLimit:"زۆرترین ١٠٠ تۆمار لە هەر هاوردەکردنێکدا.",key:"کلیلی ڕێکخستن",category:"هاوپۆل",label:"ناوی پیشاندان",description:"وەسف",type:"جۆری بەها",value:"بەها (تا دیاریکردن بەتاڵ بهێڵەرەوە)",from:"کاریگەرە لە",to:"کاریگەرە تا",reference:"ژمارەی بەڵگەی پەسەندکردن",create:"پاشەکەوتی ڕەشنووس",approve:"پەسەندکردن و چالاککردن",drafts:"ڕەشنووسە چاوەڕوانەکان",active:"ڕێکخستنە چالاکەکان",history:"مێژووی وەشان",none:"هێشتا هیچ ڕێکخستنێک دیاری نەکراوە.",blank:"ڕێکنەخراوە",saved:"ڕەشنووس پاشەکەوت کرا.",activated:"ڕێکخستن چالاک کرا.",error:"داواکارییەکە تەواو نەکرا.",separate:"دروستکەری ڕەشنووس ناتوانێت خۆی پەسەندی بکات.",hrTemplateTitle:"قالبی ڕێکخستنی سەرچاوە مرۆییەکان",hrTemplateHint:"جۆر و دۆخی دامەزراندن، پلەی کار، جۆری گرێبەست، جۆری یەکەی ڕێکخراوەیی و جۆری دابەشکردن و هۆکارەکان، جۆری بڕوانامە، ڕاهێنان و مۆڵەت و یەکەی پێوانەی مۆڵەت بە پێی پەسەندی دامەزراوە بنووسە. لیستەکان و یاساکانی مافی مۆڵەت تا دیاریکردنی فەرمی بەتاڵ بهێڵەرەوە. هەر یاسایەک دەبێت value و leave_type و measurement_unit و سێ نرخی ڕاست/هەڵەی allow_manual_adjustments و allow_leave_deduction و allow_negative_balance هەبێت. بۆ زیادبوون، accrual_method و accrual_frequency و accrual_amount_per_period و eligible_employment_types و eligible_employment_statuses و prorate_partial_periods بە ڕوونی دیاری بکە؛ eligibility_basis دەبێت batch_date بێت، واتە جۆر و دۆخی ئێستای تۆمارکراوی کارمەند لە کاتی دروستکردنی کۆمەڵەکە بەکاردێت. minimum_service_calendar_days و maximum_balance تا پەسەندکردن null بهێڵەرەوە. ئەگەر prorate_partial_periods ڕاستە، proration_basis بە calendar_days دیاری بکە؛ ئەگەر هەڵەیە، بە not_applicable دیاری بکە. زیادبوون بۆ ماوەی دیاریکراو بە دەستی دروست دەکرێت و پێویستی بە پەسەندی جیاواز هەیە؛ بۆ گواستنەوە، carry_forward_mode بە none یان all یان capped یان percentage و carry_forward_scope بە total_balance دیاری بکە؛ بۆ capped، carry_forward_limit و بۆ percentage، carry_forward_percentage پڕ بکەرەوە. باڵانسی نەرێنی تەنها کاتێک دەگوازرێتەوە کە allow_negative_balance ڕاست بێت؛ ئەگەر نا، دروستکردنی کۆمەڵە ڕادەگیرێت تا باڵانسەکە چارەسەر بکرێت. دۆخی none بە پەسەندی کۆتایی ماوە باڵانسی ئەرێنی بە ئاشکرا بەسەردەبات. هیچ خشتەیەکی ئۆتۆماتیکی یان بەهایەک بە گریمانە دانانرێت. بۆ هەڵسەنگاندنی کارایی، performance_review_types و performance_rating_scales بە ڕوونی ڕێکبخە؛ هیچ پێوەر، کێش، ژمێریاری نمرە یان خولی هەڵسەنگاندن بە گریمانە دانانرێت. بەسەرچوونی مۆڵەت جیاوازە لە گواستنەوەی باڵانس: expiry_method تا پەسەندی فەرمی بەتاڵ بهێڵەرەوە یان never دابنێ؛ ئەگەر days_after_credit هەڵبژێردرا، expiry_days دیاری بکە. پێداچوونەوەی بەسەرچوون بە دەستی دەکرێت و پێویستی بە پەسەندی کەسێکی جیاواز هەیە. باڵانسی کۆنی دەستپێک بەسەرناچێت. بۆ دیاریکردنی شێوازی دابەشکردنی کۆمەڵەکان، allocation_method بە earliest_expiry یان oldest_credit یان newest_credit دیاری بکە؛ هیچ شێوازێک بە گریمانە دانانرێت.",hrTemplate:"{\n  \"employment_types\": [],\n  \"employment_statuses\": [],\n  \"job_titles\": [],\n  \"contract_types\": [],\n  \"contract_statuses\": [],\n  \"organisational_unit_types\": [],\n  \"assignment_types\": [],\n  \"assignment_reasons\": [],\n  \"qualification_types\": [],\n  \"training_types\": [],\n  \"leave_types\": [],\n  \"separation_types\": [],\n  \"separation_reasons\": [],\n  \"performance_review_types\": [],\n  \"performance_rating_scales\": [],\n  \"leave_measurement_units\": [],\n  \"leave_entitlement_rules\": [],\n  \"leave_entitlement_rule_template\": {\n    \"value\": \"\",\n    \"leave_type\": \"\",\n    \"measurement_unit\": \"\",\n    \"allow_manual_adjustments\": null,\n    \"allow_leave_deduction\": null,\n    \"allow_negative_balance\": null,\n    \"accrual_method\": null,\n    \"accrual_frequency\": null,\n    \"accrual_amount_per_period\": null,\n    \"eligible_employment_types\": [],\n    \"eligible_employment_statuses\": [],\n    \"prorate_partial_periods\": null,\n    \"proration_basis\": null,\n    \"eligibility_basis\": null,\n    \"minimum_service_calendar_days\": null,\n    \"maximum_balance\": null,\n    \"carry_forward_mode\": null,\n    \"carry_forward_scope\": null,\n    \"carry_forward_limit\": null,\n    \"carry_forward_percentage\": null,\n    \"expiry_method\": null,\n    \"expiry_days\": null,\n    \"allocation_method\": null\n  }\n}",studentGrantTemplateTitle:"قالبی ڕێکخستنی بەخشینی خوێندکاران",studentGrantTemplateHint:"بەهاکانی هەڵبژاردەکان لەلایەن دامەزراوەوە دیاری بکە. هەر هەڵبژاردەیەک value و ناوی ئینگلیزی، کوردی و عەرەبیی ئارەزوومەندانەی هەیە. هەر دووبارەبوونەوەیەکی پارەدان دەبێت requires_period دیاری بکات. ئەگەر true بێت، entitlement_periods بە بەروارەکانی start_date و end_date بنووسە، بە شێوەی YYYY-MM-DD، بەبێ تێکەڵبوونی ماوەکان. payer_compatibility جۆری بەڕێوەبردن و سەرچاوەی دارایی بە پارەدەرە ڕێگەپێدراوەکانەوە دەبەستێتەوە. بۆ هەر پارەدەرێک funding_responsibility بە university_funds یان third_party_funds دیاری بکە. allow_third_party_record_void تەنها بە پەسەندی فەرمی true بکە.",studentGrantTemplate:"{\n  \"grant_types\": [],\n  \"funding_sources\": [],\n  \"administration_modes\": [],\n  \"payment_frequencies\": [],\n  \"currencies\": [],\n  \"payer_types\": [],\n  \"payment_channels\": [],\n  \"payer_compatibility\": {}\n}",expenseTemplateTitle:"قالب ڕێکخستنی خەرجییەکان",expenseTemplateHint:"تەنها پۆلەکانی خەرجی، دراوەکان، شێوازەکانی پارەدان و پێویستیی بەڵگەی پشتگیریی پەسەندکراوی دامەزراوە بنووسە. بەها پەسەندنەکراوەکان بەتاڵ بهێڵەوە. سنووری پەسەندکردن و قەرەبووکردنەوە، باج و کرێکان لە سیاسەتی جیاوازی expenses.workflow دیاری بکە؛ ڕەوتی خەرجی ڕێساکانی پەسەندکراو جێبەجێ دەکات.",expenseTemplate:"{\n  \"categories\": [],\n  \"currencies\": [],\n  \"payment_methods\": [],\n  \"require_supporting_document\": null\n}",budgetTemplateTitle:"قالب ڕێکخستنی بەڕێوەبردنی بودجە",budgetTemplateHint:"تەنها بەها پەسەندکراوەکانی بودجە بەکاربهێنە. سنوور و کۆنترۆڵە پەسەندنەکراوەکان بەتاڵ بهێڵەوە. بەشی بەڕێوەبردنی بودجە کۆنترۆڵە ڕێکخراوەکان جێبەجێ دەکات و دابەشکاری، گواستنەوە و پابەندییەکان تۆمار دەکات؛ پاشەکەوتکردنی ڕەشنووس سیاسەت چالاک ناکات.",budgetTemplate:"{\n  \"allocation_dimensions\": [],\n  \"approval_thresholds\": [],\n  \"approval_levels\": [],\n  \"commitment_controls\": [],\n  \"transfer_rules\": [],\n  \"revision_rules\": [],\n  \"spending_limits\": [],\n  \"currency_rules\": []\n}",assetTemplateTitle:"قالبی ڕێکخستنی موڵک و کەلوپەلی جێگیر",assetTemplateHint:"پۆلی سامان، دراوەکان، ماوەی بەکارهێنان، سنووری بەهای ماوە و پێویستیی بەڵگەی پشتگیریی پەسەندکراوی دامەزراوە بنووسە. بەها پەسەندنەکراوەکان بەتاڵ بهێڵەوە. سنووری کەمترین بەهای تۆمارکردنی سامان، کاتی دابەزینی بەها و ڕێساکانی لەبەرچاوخستن لە سیاسەتی جیاوازی assets.lifecycle دیاری بکە؛ ڕێساکانی پەسەندکراو مامەڵە تۆمارکراوەکانی سامان بەڕێوە دەبەن.",assetTemplate:"{\n  \"categories\": [],\n  \"currencies\": [],\n  \"useful_life_months\": [],\n  \"residual_value_max_percent\": null,\n  \"require_supporting_document\": null\n}",tuitionTemplateTitle:"قالب ڕێکخستنی کرێی خوێندن",tuitionTemplateHint:"تەنها کۆدی دراوی پەسەندکراوی زانکۆ و ناسێنەری شێوازی پارەدان بنووسە. هەر هەڵبژاردەیەک value و label یان label_en و label_ku و label_ar ـی ئارەزوومەندانەی هەیە. هەردوو لیستەکە تا دیاریکردنی فەرمی بەتاڵ بهێڵەرەوە. بۆ چالاککردنی سیاسەت لانیکەم یەک دراو و یەک شێوازی پارەدان پێویستە؛ وەشانی کاریگەر بە بەرواری کاریگەر بوونی خشتەی کرێ و بەرواری پارەدان دیاری دەکرێت.",tuitionTemplate:"{\n  \"currencies\": [],\n  \"payment_methods\": []\n}",tuitionAdjustmentTemplateTitle:"قالب سیاسەتی گۆڕانکاری کرێی خوێندن",tuitionAdjustmentTemplateHint:"تەنها جۆرەکانی گۆڕانکاری و شێوازەکانی ژماردنی پەسەندکراوی زانکۆ ڕێکبخە. تا دیاریکردنی فەرمی، هەردوو لیستەکە بەتاڵ بهێڵەرەوە. require_policy_reference بە ڕوونی true یان false دیاری بکە؛ null یان بەهای ونبوو چالاککردن ڕادەگرێت. هەر داواکارییەکی نوێ وەشانی وردی سیاسەتی گۆڕانکاری و سیاسەتی دراوی هەژمارەکە تۆمار دەکات.",tuitionAdjustmentTemplate:"{\n  \"adjustment_types\": [],\n  \"calculation_types\": [],\n  \"require_policy_reference\": null\n}",tuitionPaymentCorrectionTemplateTitle:"قالب سیاسەتی چاکسازی پارەدانی کرێی خوێندن",tuitionPaymentCorrectionTemplateHint:"تەنها جۆری داواکاری، شێوازی گەڕاندنەوە، هاوپۆلی هۆکار و یاساکانی پەسەندکراوی دامەزراوە ڕێکبخە. تا دیاریکردنی فەرمی، لیستەکان بەتاڵ و هەموو نیشاندەرە Boolean ـەکان null بهێڵەرەوە. بۆ هەر جۆرێکی چالاککراو، هەموو لیست و یاساکانی پەیوەندیدار بە ڕوونی دیاری بکە. یاساکانی گەڕاندنەوەی پارە، گەڕاندنەوەی بەشێکی/چەندجارە، بەڵگەی گەیشتنی پارە و ماوەی داخراو دەگرێتەوە؛ یاسای ماوەی داخراو بۆ پاشگەزبوونەوە و هەڵوەشاندنەوەی پسووڵە جیاوازن. بە ڕوونی دیاری بکە گەڕاندنەوە و پاشگەزبوونەوەی پارەدان لە کاتی پەسەندکردن کاریگەر دەبن یان تەنها دوای پشتڕاستکردنەوەی گەیشتنی پارە؛ تا بڕیاری دامەزراوە، ئەم بەهایانە بەتاڵ بهێڵەرەوە. ئەگەر بەڵگەی گەیشتنی پارە پێویست بێت، قۆناغی کاریگەربوون دەبێت پشتڕاستکردنەوەی گەیشتنی پارە بێت. پەسەندکردن بەڵگەی گواستنەوەی پارە نییە. هیچ ماف، سنوور، ئاستی پەسەندکردن، کات یان مامەڵەی ژمێریاری بە گریمانە دانانرێت.",tuitionPaymentCorrectionTemplate:"{\n  \"request_types\": [],\n  \"refund_methods\": [],\n  \"refund_reasons\": [],\n  \"reversal_reasons\": [],\n  \"receipt_void_reasons\": [],\n  \"require_policy_reference\": null,\n  \"require_supporting_document\": null,\n  \"require_settlement_evidence\": null,\n  \"refund_effective_stage\": null,\n  \"reversal_effective_stage\": null,\n  \"allow_partial_refunds\": null,\n  \"allow_multiple_refunds\": null,\n  \"allow_refund_after_period_close\": null,\n  \"allow_reversal_after_period_close\": null,\n  \"allow_receipt_void_after_period_close\": null\n}",types:{text:"دەق",number:"ژمارە",boolean:"بەڵێ / نەخێر",date:"بەروار",json:"JSON"}},
 AR:{title:"الإعدادات المؤسسية",subtitle:"تُنشأ الإعدادات كمسودات ثم تُفعّل بموافقة منفصلة. تبقى القيم غير المحددة فارغة.",importTitle:"استيراد مسودات السياسات",importHint:"استورد مصفوفة JSON من الإعدادات المؤسسية. يُحفظ كل سجل مستورد كمسودة فقط؛ ويجب أن يوافق عليه مستخدم مخوّل آخر قبل تفعيله.",importPlaceholder:"ألصق سجلات السياسات المعتمدة من الجامعة بصيغة JSON…",importFile:"اختر ملف سياسات JSON",importButton:"استيراد كمسودات",importLimit:"بحد أقصى 100 سجل في عملية الاستيراد.",key:"مفتاح الإعداد",category:"الفئة",label:"اسم العرض",description:"الوصف",type:"نوع القيمة",value:"القيمة (اتركها فارغة حتى يتم تحديدها)",from:"ساري من",to:"ساري حتى",reference:"مرجع الموافقة",create:"حفظ المسودة",approve:"موافقة وتفعيل",drafts:"مسودات بانتظار الموافقة",active:"الإعدادات النشطة",history:"سجل الإصدارات",none:"لم يتم إعداد أي قيم بعد.",blank:"غير محدد",saved:"تم حفظ المسودة.",activated:"تم تفعيل الإعداد.",error:"تعذر إكمال الطلب.",separate:"لا يمكن لمنشئ المسودة الموافقة على تغييره.",hrTemplateTitle:"قالب إعدادات الموارد البشرية",hrTemplateHint:"أدخل أنواع وحالات التوظيف والمسميات الوظيفية وأنواع العقود وأنواع الوحدات التنظيمية وأنواع التعيين وأسبابه وأنواع المؤهلات والتدريب والإجازات ووحدات قياسها المعتمدة مؤسسياً. اترك القوائم وقواعد الاستحقاق فارغة حتى يتم اعتمادها. يجب أن تتضمن كل قاعدة value وleave_type وmeasurement_unit وثلاثة أعلام منطقية صريحة: allow_manual_adjustments وallow_leave_deduction وallow_negative_balance. يتطلب الاستحقاق تحديد accrual_method وaccrual_frequency وaccrual_amount_per_period وeligible_employment_types وeligible_employment_statuses وprorate_partial_periods صراحة، ويجب أن تكون eligibility_basis بقيمة batch_date لاستخدام نوع وحالة توظيف الموظف المسجلين عند إنشاء الدفعة. اترك minimum_service_calendar_days وmaximum_balance بقيمة null حتى اعتمادها. عند تفعيل prorate_partial_periods حدد proration_basis بقيمة calendar_days، وعند تعطيله حددها بقيمة not_applicable. تُنشأ الدفعات يدوياً لفترة محددة وتتطلب موافقة مستقلة؛ للترحيل، حدد carry_forward_mode بقيمة none أو all أو capped أو percentage وcarry_forward_scope بقيمة total_balance؛ أدخل carry_forward_limit عند اختيار capped أو carry_forward_percentage عند اختيار percentage. لا تُرحّل الأرصدة السالبة إلا إذا كانت allow_negative_balance=true؛ وإلا يُمنع إنشاء الدفعة حتى تسوية الرصيد. يؤدي الوضع none صراحةً إلى انتهاء الرصيد الموجب عند إغلاق الفترة بموافقة. ولا يُفترض جدول تلقائي أو قيم مسبقة. تتطلب مراجعات الأداء إعداد performance_review_types وperformance_rating_scales صراحةً؛ ولا تُفترض معايير أو أوزان أو حسابات درجات أو دورات مراجعة. انتهاء صلاحية الإجازة منفصل عن ترحيل الرصيد: اترك expiry_method فارغاً أو اختر never ما لم تعتمد قاعدة days_after_credit؛ ويتطلب هذا الخيار تحديد expiry_days. تتم مراجعة الانتهاء يدوياً وتتطلب موافقة مستخدم آخر. لا تنتهي صلاحية الأرصدة الافتتاحية القديمة. حدد allocation_method بقيمة earliest_expiry أو oldest_credit أو newest_credit؛ ولا يُفترض أي أسلوب تلقائياً.",hrTemplate:"{\n  \"employment_types\": [],\n  \"employment_statuses\": [],\n  \"job_titles\": [],\n  \"contract_types\": [],\n  \"contract_statuses\": [],\n  \"organisational_unit_types\": [],\n  \"assignment_types\": [],\n  \"assignment_reasons\": [],\n  \"qualification_types\": [],\n  \"training_types\": [],\n  \"leave_types\": [],\n  \"separation_types\": [],\n  \"separation_reasons\": [],\n  \"performance_review_types\": [],\n  \"performance_rating_scales\": [],\n  \"leave_measurement_units\": [],\n  \"leave_entitlement_rules\": [],\n  \"leave_entitlement_rule_template\": {\n    \"value\": \"\",\n    \"leave_type\": \"\",\n    \"measurement_unit\": \"\",\n    \"allow_manual_adjustments\": null,\n    \"allow_leave_deduction\": null,\n    \"allow_negative_balance\": null,\n    \"accrual_method\": null,\n    \"accrual_frequency\": null,\n    \"accrual_amount_per_period\": null,\n    \"eligible_employment_types\": [],\n    \"eligible_employment_statuses\": [],\n    \"prorate_partial_periods\": null,\n    \"proration_basis\": null,\n    \"eligibility_basis\": null,\n    \"minimum_service_calendar_days\": null,\n    \"maximum_balance\": null,\n    \"carry_forward_mode\": null,\n    \"carry_forward_scope\": null,\n    \"carry_forward_limit\": null,\n    \"carry_forward_percentage\": null,\n    \"expiry_method\": null,\n    \"expiry_days\": null,\n    \"allocation_method\": null\n  }\n}",studentGrantTemplateTitle:"قالب إعدادات منح الطلبة",studentGrantTemplateHint:"أدخل القيم التي تعتمدها المؤسسة. يحتوي كل خيار على value وتسميات اختيارية بالإنجليزية والكردية والعربية. يجب أن يحدد كل تكرار للدفع قيمة requires_period. إذا كانت true، حدّد entitlement_periods باستخدام start_date وend_date بصيغة YYYY-MM-DD، دون تداخل بين الفترات. تربط payer_compatibility بين نمط الإدارة ومصدر التمويل والجهات الدافعة المسموح بها. حدّد funding_responsibility لكل جهة دافعة صراحةً: university_funds أو third_party_funds. اضبط allow_third_party_record_void على true فقط إذا اعتُمد رسمياً.",studentGrantTemplate:"{\n  \"grant_types\": [],\n  \"funding_sources\": [],\n  \"administration_modes\": [],\n  \"payment_frequencies\": [],\n  \"currencies\": [],\n  \"payer_types\": [],\n  \"payment_channels\": [],\n  \"payer_compatibility\": {}\n}",expenseTemplateTitle:"قالب إعدادات المصروفات",expenseTemplateHint:"أدخل فئات المصروفات والعملات وطرق الدفع ومتطلبات المستندات الداعمة المعتمدة مؤسسياً فقط. اترك القيم غير المعتمدة دون تحديد. اضبط حدود الموافقة والاسترداد والضرائب والرسوم في سياسة expenses.workflow المستقلة؛ يطبق سير عمل المصروفات الضوابط المعتمدة.",expenseTemplate:"{\n  \"categories\": [],\n  \"currencies\": [],\n  \"payment_methods\": [],\n  \"require_supporting_document\": null\n}",budgetTemplateTitle:"قالب إعدادات إدارة الموازنة",budgetTemplateHint:"استخدم قيم الموازنة المعتمدة فقط، واترك الحدود والضوابط غير المعتمدة دون تحديد. تطبق وحدة إدارة الموازنة الضوابط المضبوطة وتسجل التخصيصات والتحويلات والالتزامات؛ حفظ المسودة لا يفعّل أي سياسة.",budgetTemplate:"{\n  \"allocation_dimensions\": [],\n  \"approval_thresholds\": [],\n  \"approval_levels\": [],\n  \"commitment_controls\": [],\n  \"transfer_rules\": [],\n  \"revision_rules\": [],\n  \"spending_limits\": [],\n  \"currency_rules\": []\n}",assetTemplateTitle:"قالب إعدادات الأصول الثابتة",assetTemplateHint:"أدخل فئات الأصول والعملات والأعمار الإنتاجية وحدود القيمة المتبقية ومتطلبات المستندات الداعمة المعتمدة مؤسسياً فقط. اترك القيم غير المعتمدة دون تحديد. اضبط الحدود الدنيا للرسملة وتوقيت الإهلاك وقواعد الاستبعاد في سياسة assets.lifecycle المستقلة؛ تحكم الضوابط المعتمدة معاملات الأصول المسجلة.",assetTemplate:"{\n  \"categories\": [],\n  \"currencies\": [],\n  \"useful_life_months\": [],\n  \"residual_value_max_percent\": null,\n  \"require_supporting_document\": null\n}",tuitionTemplateTitle:"قالب إعدادات الرسوم الدراسية",tuitionTemplateHint:"أدخل رموز العملات وطرق الدفع المعتمدة من الجامعة فقط. يحتوي كل خيار على value وتسميات اختيارية label وlabel_en وlabel_ku وlabel_ar. اترك القائمتين فارغتين حتى يتم تحديدهما رسمياً. يتطلب تفعيل السياسة عملة واحدة وطريقة دفع واحدة على الأقل؛ ويُطبق الإصدار الساري حسب تاريخ سريان جدول الرسوم وتاريخ الدفع.",tuitionTemplate:"{\n  \"currencies\": [],\n  \"payment_methods\": []\n}",tuitionAdjustmentTemplateTitle:"قالب سياسة تعديلات الرسوم الدراسية",tuitionAdjustmentTemplateHint:"قم بإعداد أنواع التعديل وطرق الاحتساب المعتمدة من الجامعة فقط. اترك القائمتين فارغتين حتى تحددهما الجامعة رسمياً. يجب تحديد require_policy_reference صراحةً بقيمة true أو false؛ والقيمة null أو المفقودة تمنع التفعيل. يحفظ كل طلب جديد إصدار سياسة التعديل المعتمد بدقة وإصدار سياسة العملة الخاص بحساب الطالب.",tuitionAdjustmentTemplate:"{\n  \"adjustment_types\": [],\n  \"calculation_types\": [],\n  \"require_policy_reference\": null\n}",tuitionPaymentCorrectionTemplateTitle:"قالب سياسة تصحيح دفعات الرسوم الدراسية",tuitionPaymentCorrectionTemplateHint:"أدخل أنواع الطلبات وطرق الاسترداد وفئات الأسباب والقواعد المعتمدة مؤسسياً فقط. اترك القوائم فارغة وجميع القيم المنطقية null حتى اعتمادها. عند تفعيل نوع طلب، يجب تحديد جميع القوائم والقواعد المرتبطة به صراحةً. تشمل قواعد الاسترداد السماح بالاسترداد الجزئي والمتعدد وإثبات التسوية والتعامل مع الفترات المغلقة؛ وتظل قواعد الفترات المغلقة للعكس وإلغاء الإيصال منفصلة. حدد صراحةً ما إذا كان الاسترداد وعكس الدفعة يؤثران في رصيد الطالب عند الموافقة أو بعد تأكيد التسوية فقط. اترك قيم هذه المراحل null حتى تقرر المؤسسة. إذا كان إثبات التسوية مطلوباً، فيجب أن تكون مرحلة التأثير هي تأكيد التسوية. الموافقة لا تثبت تحويل الأموال. لا تُفترض أهلية الاسترداد أو حدوده أو مستويات الموافقة أو توقيته أو معالجته المحاسبية.",tuitionPaymentCorrectionTemplate:"{\n  \"request_types\": [],\n  \"refund_methods\": [],\n  \"refund_reasons\": [],\n  \"reversal_reasons\": [],\n  \"receipt_void_reasons\": [],\n  \"require_policy_reference\": null,\n  \"require_supporting_document\": null,\n  \"require_settlement_evidence\": null,\n  \"refund_effective_stage\": null,\n  \"reversal_effective_stage\": null,\n  \"allow_partial_refunds\": null,\n  \"allow_multiple_refunds\": null,\n  \"allow_refund_after_period_close\": null,\n  \"allow_reversal_after_period_close\": null,\n  \"allow_receipt_void_after_period_close\": null\n}",types:{text:"نص",number:"رقم",boolean:"نعم / لا",date:"تاريخ",json:"JSON"}}
} as const;

const invoiceMatchingPolicyHelp = {
 EN: "For each approved currency, specify the absolute and percentage variance per supplier line, and the absolute variance for the invoice. All limits apply together. Zero explicitly requires an exact match. Choose whether proof is required; all variances need independent authorization.",
 KU: "بۆ هەر دراوێکی پەسەندکراو، سنووری جیاوازیی ڕەها و ڕێژەیی بۆ هەر هێڵێکی دابینکەر و سنووری ڕەها بۆ کۆی پسوولە دیاری بکە. هەموو سنوورەکان پێکەوە جێبەجێ دەبن. سفر هاوتاکردنی تەواو دەخوازێت. پێویستیی بەڵگە دیاری بکە؛ هەر جیاوازییەک مۆڵەتی سەربەخۆی دەوێت.",
 AR: "لكل عملة معتمدة، حدد الحد المطلق والنسبة المئوية لفرق بند المورد والحد المطلق لفرق الفاتورة. تُطبّق الحدود معاً. الصفر يعني وجوب المطابقة التامة. حدد اشتراط الإثبات؛ تحتاج جميع الفروق إلى تفويض مستقل.",
} as const;

const requisitionPolicyHelp = {
 EN: "Enter the approved categories that require a requisition. Set quantity precision and choose explicitly whether a unit and supporting reference are required.",
 KU: "پۆلە پەسەندکراوەکانی پێویست بە داواکاری دیاری بکە. وردیی بڕ و پێویستی یەکە و بەڵگەی پشتگیری دیاری بکە.",
 AR: "أدخل الفئات المعتمدة التي تتطلب طلب شراء. حدد دقة الكمية وصرح بمتطلبات الوحدة التنظيمية والمرجع الداعم.",
} as const;

const assetLifecycleHelp = {
 EN: "Set a capitalization minimum per currency. Configure straight_line, entered_month, acquisition_month or following_month, cumulative_2, historical_cost and include or exclude for the disposal month. Choose the evidence requirement. Disposal mappings also require gain_loss_account_id.",
 KU: "سنووری تۆمارکردنی سامان بۆ هەر دراوێک دیاری بکە. straight_line، یەکێک لە entered_month، acquisition_month یان following_month، cumulative_2، historical_cost و include یان exclude بۆ مانگی دەرهێنان ڕێک بخە. پێداویستی بەڵگە دیاری بکە. بەستنەوەی هەژماری دەرهێنان gain_loss_account_id پێویستە.",
 AR: "حدد حد الرسملة لكل عملة. اضبط straight_line، وأحد entered_month أو acquisition_month أو following_month، وcumulative_2 وhistorical_cost، وinclude أو exclude لشهر الاستبعاد. حدد متطلب المستند. يتطلب ربط الاستبعاد gain_loss_account_id أيضاً.",
} as const;

const expenseWorkflowHelp = {
 EN: "Choose cash or accrual recognition, exact or round_2, and received or order_optional invoice matching. For each currency set high_approval_from, reimbursement_max, tax_percent and fixed_fee. Only the first two fields accept an explicit null. Set all evidence and payment flags.",
 KU: "بنەمای cash یان accrual، وردیی exact یان round_2 و هاوتاکردنی پسوولە بە received یان order_optional هەڵبژێرە. بۆ هەر دراوێک high_approval_from، reimbursement_max، tax_percent و fixed_fee دیاری بکە. تەنها دوو خانەی یەکەم null وەردەگرن. ڕێساکانی بەڵگە و پارەدان دیاری بکە.",
 AR: "اختر أساس cash أو accrual، والدقة exact أو round_2، ومطابقة الفواتير received أو order_optional. اضبط high_approval_from وreimbursement_max وtax_percent وfixed_fee لكل عملة. يمكن استخدام null صراحة في الحقلين الأولين فقط. اضبط شروط الأدلة والدفع.",
} as const;

const procurementOptionsText = {
 EN: {title:"Procurement configuration template",hint:"Enter only institution-approved options and supplier requirements. Option arrays use value and optional label. Configure approval thresholds, taxes and receipt controls in the separate procurement.workflow policy; the approved procurement workflow enforces those controls."},
 KU: {title:"قالبی ڕێکخستنی کڕین",hint:"تەنها هەڵبژاردە و پێویستییەکانی دابینکەری پەسەندکراوی دامەزراوە بنووسە. لیستەکان value و label ـی ئارەزوومەندانە بەکاردێنن. سنووری پەسەندکردن، باج و ڕێساکانی وەرگرتن لە سیاسەتی جیاوازی procurement.workflow دیاری بکە؛ ڕەوتی پەسەندکراوی کڕین ئەو ڕێسایانە جێبەجێ دەکات."},
 AR: {title:"قالب إعدادات المشتريات",hint:"أدخل الخيارات ومتطلبات المورد المعتمدة مؤسسياً فقط. تحتوي قوائم الخيارات على value وlabel اختياري. اضبط حدود الموافقة والضرائب وضوابط الاستلام في سياسة procurement.workflow المستقلة؛ يطبق سير المشتريات المعتمد تلك الضوابط."},
} as const;

const controlPolicyHelp = {
 EN: { procurement: "Set each currency's tax_percent and high_approval_from. Use null for the regular approval level. Choose quantity scale, exact or round_2, and explicit receipt controls." },
 KU: { procurement: "بۆ هەر دراوێک tax_percent و high_approval_from دیاری بکە. null بۆ ئاستی ئاساییە. ژمارەی خانە دەهەمییەکانی بڕ، exact یان round_2 و ڕێساکانی وەرگرتن هەڵبژێرە." },
 AR: { procurement: "حدد tax_percent وhigh_approval_from لكل عملة. استخدم null لمستوى الاعتماد المعتاد. اختر دقة الكمية وexact أو round_2 وحدد ضوابط الاستلام." },
} as const;

const budgetPolicyHelp = {
 EN: "Set the fiscal start month and account or account_unit scope. Configure each currency with high_approval_from (null explicitly uses the regular approval level). Set Procurement and Expenses to required or disabled. Set each spending, transfer and carry-forward flag explicitly.",
 KU: "مانگی دەستپێکی ساڵی دارایی و مەودای account یان account_unit دیاری بکە. بۆ هەر دراوێک high_approval_from دابنێ؛ null ئاستی ئاسایی پەسەندکردن بەکاردەهێنێت. بۆ کڕین و خەرجی required یان disabled هەڵبژێرە و هەموو ڕێساکانی خەرجکردن و گواستنەوە دیاری بکە.",
 AR: "اختر شهر بدء السنة المالية والنطاق account أو account_unit. اضبط high_approval_from لكل عملة؛ تعني null استخدام مستوى الاعتماد المعتاد. اضبط المشتريات والمصروفات على required أو disabled وحدد قواعد الإنفاق والمناقلة والترحيل صراحة.",
} as const;

const accountingMappingEvents: Record<string,string> = {
 "tuition.accounting_mappings": "tuition_receipt, tuition_refund, tuition_reversal, tuition_assessment, tuition_adjustment_increase, tuition_adjustment_reduction, tuition_adjustment_expiry",
 "student_grants.accounting_mappings": "grant_disbursement",
 "expenses.accounting_mappings": "expense_recognition, expense_payment",
 "assets.accounting_mappings": "asset_acquisition, asset_depreciation, asset_disposal",
};

const accountingMappingText = {
 EN: {
  title: "Source journal account mappings",
  hint: "Enter the approved ledger currency, event, source currency and debit and credit account IDs. Choose source_date or open_period_date and select cash or accrual for Tuition. You may add dimension for a category or payment method. If the source currency differs from the configured ledger currency, select an approved exchange_rate_id for that exact source-to-ledger currency pair and choose exact or round_2. No inverse rate is inferred.",
  insert: "Insert blank template",
 },
 KU: {
  title: "بەستنەوەی هەژمارەکانی تۆماری سەرچاوە",
  hint: "دراوی پەسەندکراوی دەفتەر، ڕووداو، دراوی سەرچاوە و ناسنامەی هەژمارە قەرزدار و قەرزدەرەکان بنووسە. source_date یان open_period_date هەڵبژێرە و بۆ کرێی خوێندن cash یان accrual دیاری بکە. دەتوانیت dimension بۆ پۆل یان شێوازی پارەدان بەکاربهێنیت. ئەگەر دراوی سەرچاوە لە دراوی ڕێکخراوی دەفتەر جیاواز بێت، exchange_rate_id ـی پەسەندکراوی هەمان جووتی دراو لە سەرچاوەوە بۆ دەفتەر و exact یان round_2 هەڵبژێرە. نرخی پێچەوانە بە گریمانە دروست ناکرێت.",
  insert: "دانانی قاڵبی بەتاڵ",
 },
 AR: {
  title: "ربط حسابات قيود المصادر",
  hint: "أدخل عملة الأستاذ المعتمدة والحدث وعملة المصدر ومعرّفي الحساب المدين والدائن. اختر source_date أو open_period_date وحدد cash أو accrual للرسوم الدراسية. يمكن إضافة dimension للفئة أو طريقة الدفع. إذا اختلفت عملة المصدر عن عملة الأستاذ المضبوطة، اختر exchange_rate_id معتمداً لزوج العملة المحدد من المصدر إلى الأستاذ وقاعدة تقريب exact أو round_2. لا يُستنتج سعر عكسي.",
  insert: "إدراج قالب فارغ",
 },
} as const;

const payrollMappingText = {
 EN: {
  title: "Payroll budget and journal mappings",
  hint: "Set the ledger currency and the posting-date rule (source_date or open_period_date). Add one mapping per organization and currency. Set budget_control explicitly to required or disabled. Map each approved component code to its kind and active accounts. For foreign amounts, enter an approved rate and exact or round_2.",
 },
 KU: {
  title: "بەستنەوەی بودجە و تۆمارە ژمێریارییەکانی مووچە",
  hint: "دراوی دەفتەر و ڕێسای ڕێکەوتی تۆمارکردن (source_date یان open_period_date) دیاری بکە. بۆ هەر یەکە و دراو بەستنەوەیەک زیاد بکە. budget_control بە ڕوونی required یان disabled دابنێ. کۆدی هەر پێکهاتەیەکی پەسەندکراو بە جۆر و هەژمارە چالاکەکانی ببەستەوە. بۆ دراوی بیانی، نرخی ئاڵوگۆڕی پەسەندکراو و exact یان round_2 دیاری بکە.",
 },
 AR: {
  title: "ربط الموازنة والقيود المحاسبية للرواتب",
  hint: "حدد عملة الأستاذ وقاعدة تاريخ التسجيل (source_date أو open_period_date). أضف ربطاً لكل وحدة تنظيمية وعملة. عيّن budget_control صراحة إلى required أو disabled. اربط كل رمز مكوّن معتمد بنوعه والحسابات النشطة. للعملات الأجنبية، أدخل سعر صرف معتمداً واختر exact أو round_2.",
 },
} as const;

const feedback = {
 EN: {
  needsValue: "Enter a value and effective start date before approval.", invalidKey: "Enter a valid setting key, category, and display name.", invalidType: "Choose a supported value type.", invalidDecimal: "Enter a valid decimal number.", invalidBoolean: "Enter true or false for a yes/no setting.",
  loading: "Loading university policies…", denied: "You do not have access to these policies.", invalidJson: "The file or pasted text is not valid JSON.", invalidArray: "Use a JSON array of policy records.", invalidCount: "Import between 1 and 100 policy records.", invalidRecords: "Use the required JSON fields and formats for each policy record.", invalidDates: "Enter dates in YYYY-MM-DD format, with the end date on or after the start date.", approvalReference: "Enter a valid approval reference (up to 300 characters).", draftGone: "This draft is no longer available for approval. Refresh the policy list.", noFile: "No file selected.",
  imported: (count: number) => "Policy drafts imported: " + count + ". A different authorized user must approve them.",
  staleDraft: "A newer version was already approved. Create a new draft if you still need this change.", declared: "Approved dates", operational: "Operational dates", noOperationalDates: "No operational coverage", openEnded: "No end date",
  status: { draft: "Draft", active: "Active", superseded: "Superseded", withdrawn: "Withdrawn" },
 },
 KU: {
  needsValue: "پێش پەسەندکردن، بەها و بەرواری دەستپێکی جێبەجێکردن بنووسە.", invalidKey: "کلیل، پۆل و ناوی پیشاندانی دروست بۆ ڕێکخستنەکە بنووسە.", invalidType: "جۆرێکی پشتگیریکراوی بەها هەڵبژێرە.", invalidDecimal: "ژمارەیەکی دەهەمیی دروست بنووسە.", invalidBoolean: "بۆ بەهای بەڵێ/نەخێر، true یان false بنووسە.",
  loading: "سیاسەتەکانی زانکۆ بار دەکرێن…", denied: "مۆڵەتی دەستگەیشتنت بەم سیاسەتانە نییە.", invalidJson: "پەڕگەکە یان دەقە لکێنراوەکە JSONی دروست نییە.", invalidArray: "لیستێکی JSON لە تۆمارەکانی سیاسەت بەکاربهێنە.", invalidCount: "لە ١ تا ١٠٠ تۆماری سیاسەت هاوردە بکە.", invalidRecords: "خانە و شێوازە پێویستەکانی JSON بۆ هەر تۆمارێکی سیاسەت بەکاربهێنە.", invalidDates: "بەروارەکان بە شێوازی YYYY-MM-DD بنووسە؛ بەرواری کۆتایی دەبێت لە بەرواری دەستپێک یان دوای ئەوە بێت.", approvalReference: "سەرچاوەیەکی دروست بۆ پەسەندکردن بنووسە (تا ٣٠٠ پیت).", draftGone: "ئەم ڕەشنووسە ئیتر بۆ پەسەندکردن بەردەست نییە. لیستی سیاسەتەکان نوێ بکەوە.", noFile: "هیچ پەڕگەیەک هەڵنەبژێردراوە.",
  imported: (count: number) => "ژمارەی ڕەشنووسە هاوردەکراوەکان: " + new Intl.NumberFormat("ckb-IQ").format(count) + ". بەکارهێنەرێکی تری مۆڵەتپێدراو دەبێت پەسەندیان بکات.",
  staleDraft: "وەشانێکی نوێتر پەسەند کراوە. ئەگەر هێشتا ئەم گۆڕانکارییەت دەوێت، ڕەشنووسێکی نوێ دروست بکە.", declared: "بەروارە پەسەندکراوەکان", operational: "بەروارەکانی جێبەجێکردن", noOperationalDates: "ماوەی جێبەجێکردنی نییە", openEnded: "بێ بەرواری کۆتایی",
  status: { draft: "ڕەشنووس", active: "چالاک", superseded: "جێگرتنەوەی بۆ کراوە", withdrawn: "کشێنراوەتەوە" },
 },
 AR: {
  needsValue: "أدخل القيمة وتاريخ بدء السريان قبل الموافقة.", invalidKey: "أدخل مفتاحًا وفئة واسم عرض صالحًا للإعداد.", invalidType: "اختر نوع قيمة مدعومًا.", invalidDecimal: "أدخل رقمًا عشريًا صالحًا.", invalidBoolean: "أدخل true أو false لإعداد نعم/لا.",
  loading: "جارٍ تحميل سياسات الجامعة…", denied: "ليس لديك صلاحية الوصول إلى هذه السياسات.", invalidJson: "الملف أو النص الملصق ليس بصيغة JSON صالحة.", invalidArray: "استخدم مصفوفة JSON تحتوي على سجلات السياسات.", invalidCount: "استورد ما بين سجل واحد و١٠٠ سجل من السياسات.", invalidRecords: "استخدم الحقول والتنسيقات المطلوبة بصيغة JSON لكل سجل سياسة.", invalidDates: "أدخل التواريخ بصيغة YYYY-MM-DD، واجعل تاريخ الانتهاء في تاريخ البدء أو بعده.", approvalReference: "أدخل مرجع موافقة صالحًا (حتى ٣٠٠ حرف).", draftGone: "هذه المسودة لم تعد متاحة للموافقة. حدّث قائمة السياسات.", noFile: "لم يتم اختيار ملف.",
  imported: (count: number) => "عدد مسودات السياسات المستوردة: " + new Intl.NumberFormat("ar-IQ").format(count) + ". يجب أن يوافق عليها مستخدم مخوّل آخر.",
  staleDraft: "سبق اعتماد نسخة أحدث. أنشئ مسودة جديدة إذا كنت لا تزال بحاجة إلى هذا التغيير.", declared: "التواريخ المعتمدة", operational: "تواريخ التطبيق الفعلي", noOperationalDates: "لا توجد فترة تطبيق", openEnded: "بلا تاريخ انتهاء",
  status: { draft: "مسودة", active: "نشطة", superseded: "استُبدلت", withdrawn: "مسحوبة" },
 },
} as const;

export default function InstitutionalPolicySettingsPanel({permissions,language="EN"}:{permissions:string[];language?:string}) {
 const t=words[language as keyof typeof words]??words.EN;
 const f=feedback[language as keyof typeof feedback]??feedback.EN;
 const mappingText=accountingMappingText[language as keyof typeof accountingMappingText]??accountingMappingText.EN;
 const payrollText=payrollMappingText[language as keyof typeof payrollMappingText]??payrollMappingText.EN;
 const canView=permissions.some(x=>["policy_settings.view","policy_settings.manage","policy_settings.approve"].includes(x));
 const canManage=permissions.includes("policy_settings.manage");
 const canApprove=permissions.includes("policy_settings.approve");
 const [rows,setRows]=useState<PolicySetting[]>([]);
 const [listFailed,setListFailed]=useState("");
 const listGeneration=useRef(0);
 const currentRows=useRef<PolicySetting[]|null>(null);

 const mutationLock=useRef(false);
 const importRevision=useRef(0);
 const importPendingRef=useRef(false);
 const [importPending,setImportPending]=useState(false);
 const retryLabel=language==="KU"?"نوێکردنەوە":language==="AR"?"تحديث":"Refresh";
 const listFailure=language==="KU"?"نەتوانرا لیستی سیاسەتەکان بار بکرێت. نوێی بکەرەوە پێش پەسەندکردن.":language==="AR"?"تعذر تحميل قائمة السياسات. حدّثها قبل الاعتماد.":"Unable to load the policy register. Refresh before approving.";
 const readingFile=language==="KU"?"فایلی سیاسەت دەخوێندرێتەوە…":language==="AR"?"جارٍ قراءة ملف السياسات…":"Reading policy file…";
 const [loading,setLoading]=useState(true),[busy,setBusy]=useState(false),[error,setError]=useState(""),[message,setMessage]=useState("");
 const [settingKey,setSettingKey]=useState(""),[category,setCategory]=useState(""),[label,setLabel]=useState(""),[description,setDescription]=useState(""),[valueType,setValueType]=useState<PolicySetting["value_type"]>("text"),[value,setValue]=useState(""),[from,setFrom]=useState(""),[to,setTo]=useState("");
 const [references,setReferences]=useState<Record<string,string>>({});
 const [importText,setImportText]=useState("");
 const [fileName,setFileName]=useState("");
 const supabase=useMemo(()=>createClient(),[]);
 const invalidateList=useCallback(()=>{listGeneration.current++;currentRows.current=null;},[]);
 const load=useCallback(async()=>{
  const generation=++listGeneration.current;
  currentRows.current=null;
  setRows([]);setReferences({});setLoading(true);setListFailed("");
  try{
   const {data,error:rpcError}=await supabase.rpc("policy_settings_list");
   if(generation!==listGeneration.current)return;
   if(rpcError||!Array.isArray(data)){setListFailed(rpcError?.code==="42501"?f.denied:listFailure);return;}
   const next=data as PolicySetting[];
   currentRows.current=next;
   setRows(next);
  }catch{if(generation===listGeneration.current)setListFailed(listFailure);}
  finally{if(generation===listGeneration.current)setLoading(false);}
 },[supabase,f.denied,listFailure]);
 useEffect(()=>{
  if(!canView)return;
  const timer=window.setTimeout(()=>{void load();},0);
  return ()=>{window.clearTimeout(timer);invalidateList();};
 },[canView,load,invalidateList]);
 useEffect(()=>()=>{importRevision.current++;importPendingRef.current=false;},[]);

 function policyError(error:{code?:string;message:string}){
  const typed=typedPolicyErrors[language as keyof typeof typedPolicyErrors]??typedPolicyErrors.EN;
  if(error.message.includes("Whitespace-only policy values"))return typed.whitespace;
  if(error.message.includes("not JSON null"))return typed.jsonNull;
  if(error.message.includes("Enter a valid JSON value"))return f.invalidJson;

  if(error.message.includes("draft creator cannot approve"))return t.separate;
  if(error.message.includes("A newer version was already approved"))return f.staleDraft;
  if(error.code==="42501"||error.message.includes("do not have permission"))return f.denied;
  if(error.message.includes("valid approval reference"))return f.approvalReference;
  if(/existing draft|already been processed|draft was not found|not a draft/i.test(error.message))return f.draftGone;
  if(error.message.includes("Enter a value and effective start date"))return f.needsValue;
  if(error.message.includes("valid setting key"))return f.invalidKey;
  if(error.message.includes("Unsupported setting value type"))return f.invalidType;
  if(error.message.includes("valid decimal number"))return f.invalidDecimal;
  if(error.message.includes("Boolean values must be"))return f.invalidBoolean;
  if(error.code==="22P02"&&error.message.includes("json"))return f.invalidJson;
  if(error.code==="22007"||error.code==="22008"||/end date|effective (?:end|date)|YYYY-MM-DD/i.test(error.message))return f.invalidDates;
  return t.error;
 }

 async function createDraft(event:React.FormEvent<HTMLFormElement>){
  event.preventDefault();
  if(!canManage||mutationLock.current)return;
  mutationLock.current=true;setBusy(true);setError("");setMessage("");
  try{
   const {error:rpcError}=await supabase.rpc("policy_settings_create_draft",{p_setting_key:settingKey.trim(),p_category:category.trim(),p_label:label.trim(),p_description:description.trim()||null,p_value_text:value===""?null:value,p_value_type:valueType,p_effective_from:from||null,p_effective_to:to||null});
   if(rpcError){setError(policyError(rpcError));return;}
   setSettingKey("");setCategory("");setLabel("");setDescription("");setValue("");setFrom("");setTo("");setMessage(t.saved);await load();
  }catch{setError(t.error);}finally{mutationLock.current=false;setBusy(false);}
 }

 async function importDrafts(){
  if(!canManage||mutationLock.current||importPendingRef.current)return;
  setError("");setMessage("");
  let parsed:unknown;
  try{parsed=JSON.parse(importText);}catch{setError(f.invalidJson);return;}
  if(!Array.isArray(parsed)){setError(f.invalidArray);return;}
  if(parsed.length<1||parsed.length>100){setError(f.invalidCount);return;}
  mutationLock.current=true;setBusy(true);
  try{
   const {data,error:rpcError}=await supabase.rpc("policy_settings_import_drafts",{p_items:parsed});
   if(rpcError){
    setError(/imported (?:policy )?record|imported .*must be|policy record must/i.test(rpcError.message)?f.invalidRecords:policyError(rpcError));
    return;
   }
   setImportText("");setFileName("");setMessage(f.imported(Array.isArray(data)?data.length:0));await load();
  }catch{setError(t.error);}finally{mutationLock.current=false;setBusy(false);}
 }

 async function approve(id:string){
  if(!canApprove||mutationLock.current||currentRows.current!==rows||!currentRows.current?.some(row=>row.id===id&&row.status==="draft")||!(references[id]??"").trim())return;
  mutationLock.current=true;setBusy(true);setError("");setMessage("");
  try{
   const {error:rpcError}=await supabase.rpc("policy_settings_approve",{p_setting_id:id,p_approval_reference:references[id]??""});
   if(rpcError){setError(policyError(rpcError));return;}
   setMessage(t.activated);await load();
  }catch{setError(t.error);}finally{mutationLock.current=false;setBusy(false);}
 }
 if(!canView)return <section className="rounded-xl border bg-white p-5 text-sm text-slate-600">{f.denied}</section>;
 const drafts=rows.filter(x=>x.status==="draft"),active=rows.filter(x=>x.effective_status==="current");
 const currentHeading=language==="KU"?"سیاسەتە نافزەکانی ئێستا":language==="AR"?"السياسات السارية الآن":"Policies effective now";
 const asOf=rows.find(row=>row.effective_as_of)?.effective_as_of;
 return <section className="space-y-5">
  <header><h4 className="text-lg font-bold text-[#10294b]">{t.title}</h4><p className="mt-1 text-sm text-slate-500">{t.subtitle}</p></header>
  {message&&<p role="status" className="rounded-lg border border-emerald-200 bg-emerald-50 p-3 text-sm text-emerald-800">{message}</p>}
  {error&&<p role="alert" className="rounded-lg border border-red-200 bg-red-50 p-3 text-sm text-red-700">{error}</p>}
  {canManage&&<section aria-labelledby="policy-import-title" className="space-y-3 rounded-xl border border-[#d6b45a]/60 bg-white p-4 sm:p-5">
   <div><h5 id="policy-import-title" className="font-semibold text-[#10294b]">{t.importTitle}</h5><p className="mt-1 text-sm text-slate-600">{t.importHint}</p></div>
   <div className="flex flex-wrap items-center gap-3">
    <input id="policy-import-file" type="file" accept=".json,application/json" aria-label={t.importFile} disabled={busy} onChange={async e=>{
     const file=e.currentTarget.files?.[0];
     e.currentTarget.value="";
     if(file){
      if(mutationLock.current)return;
      const revision=++importRevision.current;
      importPendingRef.current=true;setImportPending(true);setImportText("");setFileName("");
      setError("");setMessage("");
      try{
       const contents=await file.text();
       if(revision===importRevision.current){setImportText(contents);setFileName(file.name);}
      }catch{if(revision===importRevision.current)setError(t.error);}
      finally{if(revision===importRevision.current){importPendingRef.current=false;setImportPending(false);}}
     }
    }} className="peer sr-only"/>
    <label htmlFor="policy-import-file" className="inline-flex min-h-11 cursor-pointer items-center rounded-lg border border-slate-300 px-3 text-sm font-semibold text-[#10294b] hover:bg-slate-50 peer-focus-visible:outline-2 peer-focus-visible:outline-offset-2 peer-focus-visible:outline-[#10294b] peer-disabled:cursor-default peer-disabled:opacity-50">{t.importFile}</label>
    <span aria-live="polite" className="break-all text-sm text-slate-600">{fileName?<bdi>{fileName}</bdi>:f.noFile}</span>
   </div>
   <textarea dir="ltr" aria-label={t.importPlaceholder} value={importText} onChange={e=>{importRevision.current++;importPendingRef.current=false;setImportPending(false);setImportText(e.target.value);setFileName("");}} placeholder={t.importPlaceholder} disabled={busy} rows={5} className="w-full rounded-lg border p-3 font-mono text-xs placeholder:[unicode-bidi:plaintext]"/>
   {importPending&&<p role="status" className="text-xs text-slate-500">{readingFile}</p>}
   <div className="flex flex-wrap items-center gap-3"><button type="button" disabled={busy||importPending||!importText.trim()} onClick={()=>void importDrafts()} className="min-h-11 rounded-lg bg-[#10294b] px-4 py-2 text-sm font-semibold text-white disabled:opacity-50">{t.importButton}</button><span className="text-xs text-slate-500">{t.importLimit}</span></div>
  </section>}
  {canManage&&<form onSubmit={createDraft} className="space-y-3 rounded-xl border bg-white p-5">
   <h5 className="font-semibold text-[#10294b]">{t.create}</h5>
   <div className="grid gap-3 md:grid-cols-2">
    <input required pattern="[a-z][a-z0-9_.-]{1,159}" value={settingKey} onChange={e=>setSettingKey(e.target.value)} placeholder={t.key} className="rounded-lg border p-2 text-sm"/>
    <input required maxLength={100} value={category} onChange={e=>setCategory(e.target.value)} placeholder={t.category} className="rounded-lg border p-2 text-sm"/>
    <input required maxLength={200} value={label} onChange={e=>setLabel(e.target.value)} placeholder={t.label} className="rounded-lg border p-2 text-sm"/>
    <select value={valueType} onChange={e=>setValueType(e.target.value as PolicySetting["value_type"])} className="rounded-lg border p-2 text-sm">{(["text","number","boolean","date","json"] as const).map(x=><option key={x} value={x}>{t.types[x]}</option>)}</select>
    <textarea value={description} onChange={e=>setDescription(e.target.value)} placeholder={t.description} className="rounded-lg border p-2 text-sm md:col-span-2" rows={2}/>
    <textarea value={value} onChange={e=>setValue(e.target.value)} placeholder={t.value} className="rounded-lg border p-2 text-sm md:col-span-2" rows={2}/>
    {settingKey.trim()==="budget.options"&&valueType==="json"&&<div className="md:col-span-2 rounded-lg border border-slate-200 bg-slate-50 p-3">
      <p className="text-sm font-semibold text-[#10294b]">{t.budgetTemplateTitle}</p>
      <p className="mt-1 text-xs text-slate-600">{budgetPolicyHelp[language as keyof typeof budgetPolicyHelp] ?? budgetPolicyHelp.EN}</p>
      <pre className="mt-2 overflow-x-auto rounded bg-white p-3 text-xs text-slate-700" dir="ltr">{JSON.stringify({
        fiscal_start_month:null, allocation_scope:null, currencies:{},
        procurement_control:null, expense_control:null, enforce_spending_limit:null,
        allow_transfers:null, allow_cross_unit_transfers:null, allow_carry_forward:null,
      }, null, 2)}</pre>
    </div>}
    {settingKey.trim()==="hr.options"&&valueType==="json"&&<div className="md:col-span-2 rounded-lg border border-slate-200 bg-slate-50 p-3"><p className="text-sm font-semibold text-[#10294b]">{t.hrTemplateTitle}</p><p className="mt-1 text-xs text-slate-600">{t.hrTemplateHint}</p><pre className="mt-2 overflow-x-auto rounded bg-white p-3 text-xs text-slate-700">{t.hrTemplate}</pre></div>}
    {settingKey.trim()==="assets.lifecycle"&&valueType==="json"&&<div className="md:col-span-2 rounded-lg border border-slate-200 bg-slate-50 p-3">
      <p className="text-sm text-slate-700">{assetLifecycleHelp[language as keyof typeof assetLifecycleHelp] ?? assetLifecycleHelp.EN}</p>
      <pre className="mt-2 overflow-x-auto rounded bg-white p-3 text-xs text-slate-700" dir="ltr">{JSON.stringify({
        capitalization_minimums: {}, method: null, start_convention: null, disposal_month: null, rounding: null,
        depreciation_fx: null, require_evidence: null,
      }, null, 2)}</pre>
    </div>}
    {settingKey.trim()==="assets.options"&&valueType==="json"&&<div className="md:col-span-2 rounded-lg border border-slate-200 bg-slate-50 p-3"><p className="text-sm font-semibold text-[#10294b]">{t.assetTemplateTitle}</p><p className="mt-1 text-xs text-slate-600">{t.assetTemplateHint}</p><pre className="mt-2 overflow-x-auto rounded bg-white p-3 text-xs text-slate-700">{t.assetTemplate}</pre></div>}
    {settingKey.trim()==="tuition.options"&&valueType==="json"&&<div className="md:col-span-2 rounded-lg border border-slate-200 bg-slate-50 p-3"><p className="text-sm font-semibold text-[#10294b]">{t.tuitionTemplateTitle}</p><p className="mt-1 text-xs text-slate-600">{t.tuitionTemplateHint}</p><pre className="mt-2 overflow-x-auto rounded bg-white p-3 text-xs text-slate-700">{t.tuitionTemplate}</pre></div>}
    {settingKey.trim()==="tuition.adjustments"&&valueType==="json"&&<div className="md:col-span-2 rounded-lg border border-slate-200 bg-slate-50 p-3"><p className="text-sm font-semibold text-[#10294b]">{t.tuitionAdjustmentTemplateTitle}</p><p className="mt-1 text-xs text-slate-600">{t.tuitionAdjustmentTemplateHint}</p><pre className="mt-2 overflow-x-auto rounded bg-white p-3 text-xs text-slate-700">{t.tuitionAdjustmentTemplate}</pre></div>}
    {settingKey.trim()==="tuition.payment_corrections"&&valueType==="json"&&<div className="md:col-span-2 rounded-lg border border-slate-200 bg-slate-50 p-3"><p className="text-sm font-semibold text-[#10294b]">{t.tuitionPaymentCorrectionTemplateTitle}</p><p className="mt-1 text-xs text-slate-600">{t.tuitionPaymentCorrectionTemplateHint}</p><pre className="mt-2 overflow-x-auto rounded bg-white p-3 text-xs text-slate-700">{t.tuitionPaymentCorrectionTemplate}</pre></div>}
    {settingKey.trim()==="payroll.accounting_mappings"&&valueType==="json"&&<div className="md:col-span-2 rounded-lg border border-slate-200 bg-slate-50 p-3">
      <p className="text-sm font-semibold text-[#10294b]">{payrollText.title}</p>
      <p className="mt-1 text-xs text-slate-600">{payrollText.hint}</p>
      <button type="button" className="mt-2 rounded border px-3 py-1 text-sm" onClick={() => setValue(JSON.stringify({
        ledger_currency:null, posting_date_rule:null, mappings:[{
          organizational_unit_id:null, currency:null, net_payable_account_id:null, cash_account_id:null,
          budget_control:null, exchange_rate_id:null, rounding:null,
          components:{"":{ kind:null, expense_account_id:null, liability_account_id:null }},
        }],
      }, null, 2))}>{mappingText.insert}</button>
    </div>}
    {accountingMappingEvents[settingKey.trim()] && valueType==="json" && <div className="md:col-span-2 rounded-lg border border-slate-200 bg-slate-50 p-3">
      <p className="text-sm font-semibold text-[#10294b]">{mappingText.title}</p>
      <p className="mt-1 text-xs text-slate-600">{mappingText.hint}</p>
      <p className="mt-1 text-xs text-slate-600"><bdi>{accountingMappingEvents[settingKey.trim()]}</bdi></p>
      {settingKey.trim()==="student_grants.accounting_mappings"&&<p className="mt-1 text-xs text-slate-600">{language==="KU"?"بۆ گەڕاندنەوەی پارەی بەخشین، ناسێنەری هەژماری نەختینەی پەسەندکراو (recovery_cash_account_id) دابنێ.":language==="AR"?"لاسترداد مدفوعات المنح، حدد معرّف حساب النقد المعتمد (recovery_cash_account_id).":"For grant recoveries, set recovery_cash_account_id to the approved account receiving the funds."}</p>}
      <button type="button" className="mt-2 rounded border px-3 py-1 text-sm" onClick={() => setValue(JSON.stringify({
        ledger_currency: null, posting_date_rule: null,
        ...(settingKey.trim()==="tuition.accounting_mappings"?{recognition_basis:null}:{}),
        ...(settingKey.trim()==="student_grants.accounting_mappings"?{recovery_cash_account_id:null}:{}),
        mappings: [{ event: null, currency: null, debit_account_id: null, credit_account_id: null }],
      }, null, 2))}>{mappingText.insert}</button>
    </div>}
    {settingKey.trim()==="student_finance.academic_options"&&valueType==="json"&&<div className="md:col-span-2 rounded-lg border border-slate-200 bg-slate-50 p-3">
     <p className="text-sm font-semibold text-[#10294b]">{language==="KU"?"هەڵبژاردە ئەکادیمییەکانی خوێندکاران":language==="AR"?"الخيارات الأكاديمية للطلبة":"Student academic options"}</p>
     <p className="mt-1 text-xs text-slate-600">{language==="KU"?"تەنها ئاست و شێوازە پەسەندکراوەکانی خوێندن زیاد بکە. هەر هەڵبژاردەیەک ناسێنەرێکی جێگیر (value) و ناوی ئیختیاری بە ئینگلیزی، کوردی و عەرەبی هەیە. پێش پەسەندکردن هەردوو لیستەکە تەواو بکە.":language==="AR"?"أضف مستويات وأنماط الدراسة المعتمدة فقط. لكل خيار معرّف ثابت (value) وتسميات اختيارية بالإنجليزية والكردية والعربية. أكمل القائمتين قبل الاعتماد.":"Enter only approved study levels and modes. Each option has a stable value and optional label_en, label_ku and label_ar. Complete both lists before approval."}</p>
     <pre className="mt-2 overflow-x-auto rounded bg-white p-3 text-xs text-slate-700">{JSON.stringify({study_levels:[],study_modes:[]},null,2)}</pre>
    </div>}
    {settingKey.trim()==="student_grants.options"&&valueType==="json"&&<div className="md:col-span-2 rounded-lg border border-slate-200 bg-slate-50 p-3"><p className="text-sm font-semibold text-[#10294b]">{t.studentGrantTemplateTitle}</p><p className="mt-1 text-xs text-slate-600">{t.studentGrantTemplateHint}</p><pre className="mt-2 overflow-x-auto rounded bg-white p-3 text-xs text-slate-700">{t.studentGrantTemplate}</pre></div>}
    {settingKey.trim()==="procurement.requisitions"&&valueType==="json"&&<div className="md:col-span-2 rounded-lg border border-slate-200 bg-slate-50 p-3">
      <p className="text-sm text-slate-700">{requisitionPolicyHelp[language as keyof typeof requisitionPolicyHelp] ?? requisitionPolicyHelp.EN}</p>
      <pre className="mt-2 overflow-x-auto rounded bg-white p-3 text-xs text-slate-700" dir="ltr">{JSON.stringify({
        required_categories: [], quantity_scale: null, require_unit: null, require_evidence: null,
      }, null, 2)}</pre>
    </div>}
    {settingKey.trim()==="reports.other_income"&&valueType==="json"&&<div className="md:col-span-2 rounded-lg border border-slate-200 bg-slate-50 p-3">
      <p className="text-sm font-semibold">{language==="KU"?"نەخشەی هەژمارەکانی داهاتی تر":language==="AR"?"ربط حسابات الإيرادات الأخرى":"Other-income account mapping"}</p>
      <p className="text-xs">{language==="KU"?"تەنها ناسنامەی هەژمارە پەسەندکراوەکانی داهات زیاد بکە.":language==="AR"?"أضف فقط معرفات حسابات الإيراد المعتمدة.":"Enter only the approved, postable revenue account IDs, then request independent activation."}</p>
      <button type="button" onClick={()=>setValue('{ "account_ids": [] }')} className="mt-2 rounded border px-2 py-1 text-xs">
        {language==="KU"?"قاڵبی بەتاڵ زیاد بکە":language==="AR"?"إدراج قالب فارغ":"Insert blank template"}
      </button>
    </div>}
    {settingKey.trim()==="procurement.invoice_matching"&&valueType==="json"&&<div className="md:col-span-2 rounded-lg border border-slate-200 bg-slate-50 p-3">
     <p className="text-sm text-slate-700">{invoiceMatchingPolicyHelp[language as keyof typeof invoiceMatchingPolicyHelp]??invoiceMatchingPolicyHelp.EN}</p>
     <pre dir="ltr" className="mt-2 overflow-x-auto rounded bg-white p-3 text-xs">{JSON.stringify({currencies:{"":{max_line_variance_amount:null,max_line_variance_percent:null,max_invoice_variance_amount:null,require_variance_evidence:null}}},null,2)}</pre>
    </div>}
    {settingKey.trim()==="procurement.workflow"&&valueType==="json"&&<div className="md:col-span-2 rounded-lg border border-slate-200 bg-slate-50 p-3">
      <p className="text-sm text-slate-700">{controlPolicyHelp[language as keyof typeof controlPolicyHelp]?.procurement ?? controlPolicyHelp.EN.procurement}</p>
      <pre className="mt-2 overflow-x-auto rounded bg-white p-3 text-xs text-slate-700" dir="ltr">{JSON.stringify({
        currencies: {}, quantity_scale: null, rounding: null, allow_partial_receipts: null,
        require_receipt_evidence: null, independent_receiver: null,
      }, null, 2)}</pre>
    </div>}    {settingKey.trim()==="procurement.options"&&valueType==="json"&&<div className="md:col-span-2 rounded-lg border border-slate-200 bg-slate-50 p-3"><p className="text-sm font-semibold text-[#10294b]">{procurementOptionsText[language as keyof typeof procurementOptionsText]?.title??procurementOptionsText.EN.title}</p><p className="mt-1 text-xs text-slate-600">{procurementOptionsText[language as keyof typeof procurementOptionsText]?.hint??procurementOptionsText.EN.hint}</p><pre className="mt-2 overflow-x-auto rounded bg-white p-3 text-xs text-slate-700">{`{\n  "procurement_methods": [],\n  "purchasing_categories": [],\n  "currencies": [],\n  "payment_terms": [],\n  "supplier_requirements": {\n    "require_email": null,\n    "require_phone": null,\n    "require_address": null,\n    "require_tax_id": null\n  }\n}`}</pre></div>}
    {settingKey.trim()==="expenses.workflow"&&valueType==="json"&&<div className="md:col-span-2 rounded-lg border border-slate-200 bg-slate-50 p-3">
      <p className="text-sm text-slate-700">{expenseWorkflowHelp[language as keyof typeof expenseWorkflowHelp] ?? expenseWorkflowHelp.EN}</p>
      <pre className="mt-2 overflow-x-auto rounded bg-white p-3 text-xs text-slate-700" dir="ltr">{JSON.stringify({
        currencies: {}, recognition: null, rounding: null, invoice_match: null, allow_partial_payments: null,
        allow_prior_payment_date: null, require_supporting_document: null, require_reimbursement_evidence: null,
      }, null, 2)}</pre>
    </div>}
    {settingKey.trim()==="expenses.corrections"&&valueType==="json"&&<div className="md:col-span-2 rounded-lg border border-slate-200 bg-slate-50 p-3">
      <p className="text-sm text-slate-700">{expenseCorrectionPolicyHelp[language as keyof typeof expenseCorrectionPolicyHelp] ?? expenseCorrectionPolicyHelp.EN}</p>
      <pre className="mt-2 overflow-x-auto rounded bg-white p-3 text-xs text-slate-700" dir="ltr">{JSON.stringify({
        allow_recovery: null, allow_reissue: null, allow_partial: null, recovery_budget_mode: null,
        partial_journal_rounding: null, journal_date_rule: null,
      }, null, 2)}</pre>
    </div>}
    {settingKey.trim()==="expenses.options"&&valueType==="json"&&<div className="md:col-span-2 rounded-lg border border-slate-200 bg-slate-50 p-3"><p className="text-sm font-semibold text-[#10294b]">{t.expenseTemplateTitle}</p><p className="mt-1 text-xs text-slate-600">{t.expenseTemplateHint}</p><pre className="mt-2 overflow-x-auto rounded bg-white p-3 text-xs text-slate-700">{t.expenseTemplate}</pre></div>}
    <label className="text-xs text-slate-600">{t.from}<input type="date" value={from} onChange={e=>setFrom(e.target.value)} className="mt-1 block w-full rounded-lg border p-2 text-sm"/></label>
    <label className="text-xs text-slate-600">{t.to}<input type="date" value={to} onChange={e=>setTo(e.target.value)} className="mt-1 block w-full rounded-lg border p-2 text-sm"/></label>
   </div>
   <button disabled={busy} className="rounded-lg bg-[#10294b] px-4 py-2 text-sm font-semibold text-white disabled:opacity-50">{t.create}</button>
  </form>}
  <div className="flex justify-end"><button type="button" disabled={busy||loading} onClick={()=>void load()} className="rounded-lg border px-3 py-2 text-sm disabled:opacity-50">{retryLabel}</button></div>
  {loading?<p role="status" className="rounded-xl border bg-white p-5 text-sm text-slate-500">{f.loading}</p>:listFailed?<p role="alert" className="rounded border border-red-200 bg-red-50 p-3 text-sm text-red-800">{listFailed}</p>:<>
   <div className="rounded-xl border bg-white p-5"><h5 className="mb-3 font-semibold text-[#10294b]">{t.drafts}</h5>
    {drafts.length===0?<p className="text-sm text-slate-500">{t.none}</p>:<div className="space-y-3">{drafts.map(row=><article key={row.id} className="rounded-lg border p-4">
     <div className="flex flex-wrap items-start justify-between gap-2"><div><p className="font-semibold">{row.label} <span className="text-xs text-slate-500">v{row.version}</span></p><p className="text-xs text-slate-500">{row.setting_key} · {row.category}</p></div><span className="rounded-full bg-amber-50 px-2 py-1 text-xs text-amber-800">{f.status.draft}</span></div>
     <p className="mt-2 text-sm">{row.value_text??t.blank}</p><p className="mt-1 text-xs text-slate-500">{row.effective_from??"—"} – {row.effective_to??"—"}</p>
     {canApprove&&<div className="mt-3 flex flex-wrap gap-2"><input value={references[row.id]??""} onChange={e=>setReferences(v=>({...v,[row.id]:e.target.value}))} placeholder={t.reference} className="min-w-0 flex-1 rounded-lg border p-2 text-sm"/><button type="button" disabled={busy||!(references[row.id]??"").trim()} onClick={()=>void approve(row.id)} className="rounded-lg bg-[#10294b] px-3 py-2 text-sm font-semibold text-white disabled:opacity-50">{t.approve}</button></div>}
    </article>)}</div>}
   </div>
   <div className="rounded-xl border bg-white p-5"><h5 className="mb-3 font-semibold text-[#10294b]">{currentHeading}{asOf&&<> · <bdi>{asOf}</bdi></>}</h5>
    {active.length===0?<p className="text-sm text-slate-500">{t.none}</p>:<div className="overflow-x-auto"><table className="w-full min-w-[680px] text-sm"><thead className="bg-slate-50 text-start text-xs text-slate-500"><tr><th className="p-2">{t.label}</th><th className="p-2">{t.value}</th><th className="p-2">{t.from}</th><th className="p-2">{t.to}</th><th className="p-2">{t.reference}</th></tr></thead><tbody className="divide-y">{active.map(row=><tr key={row.id}><td className="p-2">{row.label}<span className="block text-xs text-slate-500">{row.setting_key} · v{row.version}</span></td><td className="p-2">{row.value_text}</td><td className="p-2">{row.effective_from}</td><td className="p-2">{row.operational_effective_to??"—"}</td><td className="p-2">{row.approval_reference}</td></tr>)}</tbody></table></div>}
   </div>
   <div className="rounded-xl border bg-white p-5"><h5 className="mb-3 font-semibold text-[#10294b]">{t.history}</h5><div className="space-y-2">{rows.map(row=><div key={row.id} className="flex flex-wrap justify-between gap-2 border-b py-2 text-sm"><span>{row.setting_key} · v{row.version} · {policyEffectiveStateCopy(row.effective_status,language)}</span><div className="text-slate-500"><p>{f.status[row.status]} · <bdi>{row.created_at.slice(0,10)}</bdi></p>{row.approved_at&&row.has_operational_interval!==undefined&&<p className="mt-1 text-xs">{f.declared}: <bdi>{row.effective_from??"—"}</bdi> – <bdi>{row.effective_to??f.openEnded}</bdi><br/>{f.operational}: {row.has_operational_interval?<><bdi>{row.effective_from??"—"}</bdi> – <bdi>{row.operational_effective_to??f.openEnded}</bdi></>:f.noOperationalDates}</p>}</div></div>)}</div></div>
  </>}
 </section>;
}
