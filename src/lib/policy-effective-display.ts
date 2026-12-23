const effectiveStatus = {
 draft: ["Draft only","تەنها ڕەشنووس","مسودة فقط"],
 withdrawn: ["Withdrawn","کشێندراوەتەوە","مسحوبة"],
 current: ["Effective now","ئێستا نافزە","سارية الآن"],
 scheduled: ["Future effective date","بەرواری جێبەجێبوونی داهاتوو","تاريخ سريان مستقبلي"],
 expired: ["Expired","بەسەرچوو","منتهية"],
 replaced: ["Replaced","جێگەی گیراوەتەوە","مستبدلة"],
 invalid: ["Invalid configuration","ڕێکخستنی نادروست","إعداد غير صالح"],
 not_effective: ["Not effective","نافز نییە","غير سارية"],
} as const;
export type PolicyEffectiveState = keyof typeof effectiveStatus;
export function policyEffectiveStateCopy(state: PolicyEffectiveState|undefined,language:string) {
 const words=effectiveStatus[state??"not_effective"]??effectiveStatus.not_effective;
 return words[language==="KU"?1:language==="AR"?2:0];
}
