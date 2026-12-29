type Language = "EN" | "KU" | "AR";

const messages = {
  deviceSubmitted:["Device submitted for independent approval.","ئامێرەکە بۆ پەسەندکردنی سەربەخۆ نێردرا.","تم تقديم الجهاز للاعتماد المستقل."],
  deviceApproved:["Device approved.","ئامێرەکە پەسەند کرا.","تم اعتماد الجهاز."],
  deviceRejected:["Device rejected.","ئامێرەکە ڕەت کرایەوە.","تم رفض الجهاز."],
  mappingSubmitted:["Mapping submitted for independent approval.","بەستنەوەکە بۆ پەسەندکردنی سەربەخۆ نێردرا.","تم تقديم الربط للاعتماد المستقل."],
  mappingApproved:["Mapping approved.","بەستنەوەکە پەسەند کرا.","تم اعتماد الربط."],
  mappingRejected:["Mapping rejected.","بەستنەوەکە ڕەت کرایەوە.","تم رفض الربط."],
  batchImported:["Batch imported. Events await review; acceptance does not automatically create attendance records.","کۆمەڵەکە هاوردە کرا. ڕووداوەکان چاوەڕوانی پێداچوونەوەن؛ پەسەندکردن بە خۆکار تۆماری ئامادەبوون دروست ناکات.","تم استيراد الدفعة. الأحداث بانتظار المراجعة، وقبولها لا ينشئ سجلات حضور تلقائيًا."],
  eventAccepted:["Event accepted for attendance processing.","ڕووداوەکە بۆ پرۆسەکردنی ئامادەبوون پەسەند کرا.","تم قبول الحدث لمعالجة الحضور."],
  eventRejected:["Event rejected.","ڕووداوەکە ڕەت کرایەوە.","تم رفض الحدث."],
} as const;

export type BiometricNotice=keyof typeof messages;

export function biometricNotice(language:Language,message:BiometricNotice){
  return messages[message][language==="KU"?1:language==="AR"?2:0];
}
