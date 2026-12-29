# AI-S.I.B — synthetic development pilot

AI-S.I.B (Artificial Intelligence Sasan Ismat Barzani) is an optional, real-model assistant. It is disabled by default. The established protected board preview and its data are not changed by installing this candidate.

## Capability and limitations

- Guidance covers all 19 individual functional areas. The assistant offers only the signed-in user's permitted modules, reads selected effective approved institutional policy versions and limited RLS-filtered register counts at request time, and reports source metadata, missing data and uncertainty.
- Up to three authorized modules can be consulted together. There is no fixed answer script and no unrestricted database retrieval. The pilot does not access private personal records, individual pay, real student details, raw transaction evidence, or arbitrary SQL. Some policy types, notably organizational payroll policies, are not retrieved in this version; the assistant directs staff to the authoritative module.
- The model may propose an exact, balanced journal draft only when authorized accounting options are complete. Server validation resolves real accounts, an open period, and ledger currency; policy/option fingerprints are checked again before the normal human-reviewed draft-save path. It has no write, approve, post, settlement, policy-change, role-change, or general execution tools. It never saves a transaction by itself.
- AI text is advisory, not institutional approval or evidence. No university values are hardcoded. A new approved policy version is read at question time. Original transactions and human approval independence remain unchanged.

## Cost and rollout

No charged AI service is authorized. The recommended free-only development configuration uses GroqCloud with openai/gpt-oss-120b. A free-plan account owner must confirm the plan and supply the key in a server-side preview secret through the hosting interface, never into chat, source or a public variable. Hosted quotas can change; free usage is **not** unlimited and continuous availability is not guaranteed. There is no automatic paid fallback and no repeated model retries.

The database reserves attempts atomically and audits only actor, module, date and time (no questions or model answers). The initial conservative technical pilot limits are a request each ten seconds and ten per hour for each account, plus three per minute and thirty per rolling day shared by the pilot. Provider quotas may be lower; 429 and service failures are explained to users. These are service safeguards, not university financial policy. Ordinary system functions remain available when the AI cannot respond.

Preview variables (server only unless explicitly marked existing public Supabase URL):
- AI_SIB_ENABLED=true
- AI_SIB_SYNTHETIC_ONLY=true
- AI_SIB_ALLOWED_SUPABASE_URL = exact designated development Supabase URL (must match NEXT_PUBLIC_SUPABASE_URL)
- AI_SIB_ALLOWED_USER_IDS = explicit comma-separated synthetic actor UUID allowlist
- AI_SIB_PROVIDER=groq-free
- AI_SIB_MODEL=openai/gpt-oss-120b
- AI_SIB_FREE_PLAN_CONFIRMED=true (only after account owner confirms)
- GROQ_API_KEY = owner-entered protected secret

Do not set these variables globally or in production. The current version rejects production deployments. Only authorized synthetic users granted ai_sib.use and their existing module rights may access the pilot. No secret or new permission is automatically granted by deployment. Revoking permission or disabling the feature stops access. Do not use real university data: before any real-data rollout require university-approved provider/privacy terms, retention and residency controls, dependable capacity, authenticated authorization and limited data retrieval, workflow-specific validation and operational ownership. The prompt screen is a defense-in-depth screen, not comprehensive DLP.

## Verification

The new regression suites cover default-off configuration, authorization, live policy version changes, exact journal proposals, independent attempt budgets, private request records and no model rerouting on a quota failure. Model transport and route unit tests use synthetic mocked responses; they do not prove live inference. Run all required repository checks and native disposable database CI, and retain the protected presentation release separately. A live Groq test requires an actual free key, a correctly scoped isolated preview and separate authorized synthetic users. Do not claim completion of that step until observed.
