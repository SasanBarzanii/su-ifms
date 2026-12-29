import { isAuthServiceUnavailable } from "@/src/lib/auth-service-availability";

export type LoginFailure = "invalid" | "connection" | "rejected";

// Do not disclose whether a particular account exists, is disabled, or is
// awaiting confirmation. Credential and account-state denials share one message.
const credentialDenials = new Set([
  "invalid_credentials", "user_not_found", "user_banned", "email_not_confirmed",
  "phone_not_confirmed", "user_sso_managed", "email_address_not_authorized",
]);

// Prefer the SDK's stable error code/name/status; never display its raw message.
export function classifyLoginFailure(error: unknown): LoginFailure {
  if (isAuthServiceUnavailable(error)) return "connection";
  if (!error || typeof error !== "object") return "rejected";
  const { code, name, status } = error as { code?: unknown; name?: unknown; status?: unknown };
  // Some Auth hooks and timeouts may use an explicit code even without an HTTP status.
  if (code === "unexpected_failure" || code === "request_timeout" || code === "hook_timeout" || code === "hook_timeout_after_retry" || code === "over_request_rate_limit") return "connection";
  if (typeof code === "string" && credentialDenials.has(code)) return "invalid";
  if (name === "AuthInvalidCredentialsError" && status === 400) return "invalid";
  return "rejected";
}

export const loginFailureCopy = {
  EN: {
    invalid: "Invalid email or password. Please try again or contact your university administrator if you still cannot sign in.",
    connection: "The sign-in service is temporarily unavailable. Check your connection and try again in a moment.",
    rejected: "Unable to sign in. Please try again or contact your university administrator if the problem continues.",
  },
  KU: {
    invalid: "ئیمەیڵ یان وشەی نهێنی هەڵەیە. تکایە دووبارە هەوڵ بدەرەوە، ئەگەر هێشتا نەتتوانی بچیتە ژوورەوە پەیوەندی بە بەڕێوەبەری زانکۆوە بکە.",
    connection: "خزمەتگوزاری چوونەژوورەوە بۆ ماوەیەکی کورت بەردەست نییە. تکایە پەیوەندیی ئینتەرنێتەکەت بپشکنە و دوای کەمێک دووبارە هەوڵ بدەرەوە.",
    rejected: "نەتوانرا بچیتە ژوورەوە. تکایە دووبارە هەوڵ بدەرەوە، ئەگەر کێشەکە بەردەوام بوو پەیوەندی بە بەڕێوەبەری زانکۆوە بکە.",
  },
  AR: {
    invalid: "البريد الإلكتروني أو كلمة المرور غير صحيحة. حاول مرة أخرى أو تواصل مع مسؤول النظام في الجامعة إذا تعذّر تسجيل الدخول.",
    connection: "خدمة تسجيل الدخول غير متاحة مؤقتًا. تحقق من اتصالك وحاول مرة أخرى بعد قليل.",
    rejected: "تعذّر تسجيل الدخول. حاول مرة أخرى أو تواصل مع مسؤول النظام في الجامعة إذا استمرت المشكلة.",
  },
} as const;


// The password endpoint returning success is not sufficient: the browser's
// cookie-backed server request must verify the same account before navigation.
export async function verifyLoginSession(userId: string): Promise<LoginFailure | null> {
  // A recently changed browser account can take a short interval to deliver
  // the matching cookie to the server. Retry only this read, never the sign-in
  // submission, and never accept an identity other than the requested user.
  let last:LoginFailure="rejected";
  for(let attempt=0;attempt<3;attempt++){
    try{
      const response=await fetch("/api/me",{cache:"no-store"});
      if(response.status===401||response.status===403)last="rejected";
      else if(!response.ok)last="connection";
      else{
        const payload:unknown=await response.json();
        if(payload&&typeof payload==="object"&&"userId" in payload&&payload.userId===userId&&
          "permissions" in payload&&Array.isArray(payload.permissions)&&payload.permissions.every(permission=>typeof permission==="string"))return null;
        last="rejected";
      }
    }catch{last="connection";}
    if(attempt<2)await new Promise(resolve=>setTimeout(resolve,200*(attempt+1)));
  }
  return last;
}
