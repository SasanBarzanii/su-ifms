# AI-S.I.B — synthetic development pilot

AI-S.I.B (Artificial Intelligence Sasan Ismat Barzani) is an optional, real-model assistant. It is disabled by default. The established protected board preview and its data are not changed by installing this candidate.

## Capability and limitations

- Guidance covers all 19 individual functional areas. The assistant offers only the signed-in user's permitted modules, reads selected effective approved institutional policy versions and limited RLS-filtered register counts, status breakdowns, bounded authorized Budget/Requisition register summaries and narrow exact synthetic DEMO-reference register evidence when the user supplies a reference at request time, and reports source metadata, missing data and uncertainty.
- The dedicated AI-S.I.B conversation module automatically selects up to three relevant authorized contexts for each question. The small free GPT-OSS 20B router selects modules; the GPT-OSS 120B model answers. If routing is temporarily unavailable, a permission-filtered local context retrieval fallback is used, never a paid inference fallback. Users do not select a model or module. There is no fixed answer script and no unrestricted database retrieval. The pilot does not access private personal records, individual pay, real student details, raw transaction evidence, or arbitrary SQL. Some policy types, notably organizational payroll policies, are not retrieved in this version; the assistant directs staff to the authoritative module.
- The model may propose an exact, balanced manual journal draft only when explicitly requested by the user in natural language and when authorized accounting options are complete. It cannot substitute a journal for a source-module transaction. Server validation resolves real accounts, an open period, and ledger currency; policy/option fingerprints are checked again before the normal human-reviewed draft-save path. It has no write, approve, post, settlement, policy-change, role-change, or general execution tools. It never saves a transaction by itself.
- AI text is advisory, not institutional approval or evidence. Verified application workflow controls are separately displayed and specific observed contradictions are suppressed; this safeguard cannot guarantee that every model-generated statement is correct. No university values are hardcoded. A new approved policy version is read at question time. Simple questions about the system and founder use the official existing brand identity. Clear creator-identity questions skip operational context reads and the routing-model call; general questions can resolve to no module context. The chat remains in memory and is not stored in the database. Original transactions and human approval independence remain unchanged.

## Cost and rollout

No charged AI service is authorized. The recommended free-only development configuration uses GroqCloud with openai/gpt-oss-120b. A free-plan account owner must confirm the plan and supply the key in a server-side preview secret through the hosting interface, never into chat, source or a public variable. Hosted quotas can change; free usage is **not** unlimited and continuous availability is not guaranteed. There is no automatic paid fallback and no repeated model retries.

The database reserves attempts atomically and audits only actor, module, date and time (no questions or model answers). The initial conservative technical pilot limits are a request each ten seconds and twenty per hour for each account, plus three per minute and eighty per rolling day shared by the pilot. Provider quotas may be lower; 429 and service failures are explained to users. These are adjustable technical service safeguards, not university financial policy. Only a database operator can change the private capacity settings after verifying provider or server limits; there are independent per-user and shared limits. AI and ordinary clients cannot edit them. The UI displays the configured maximums, not a promise that the external provider has enough tokens remaining. Ordinary system functions remain available when the AI cannot respond.

Preview variables (server only unless explicitly marked existing public Supabase URL):
- AI_SIB_ENABLED=true
- AI_SIB_SYNTHETIC_ONLY=true
- AI_SIB_DEPLOYMENT_CLASS=synthetic-development (host-neutral; required on every deployment)
- AI_SIB_ALLOWED_SUPABASE_URL = exact designated development Supabase URL (must match NEXT_PUBLIC_SUPABASE_URL)
- AI_SIB_ALLOWED_USER_IDS = explicit comma-separated synthetic actor UUID allowlist
- AI_SIB_PROVIDER=groq-free
- AI_SIB_MODEL=openai/gpt-oss-120b
- AI_SIB_FREE_PLAN_CONFIRMED=true (only after account owner confirms)
- GROQ_API_KEY = owner-entered protected secret

Do not set these variables globally or in production. The current version rejects production deployments. Only authorized synthetic users granted ai_sib.use and their existing module rights may access the pilot. No secret or new permission is automatically granted by deployment. Revoking permission or disabling the feature stops access. Do not use real university data: before any real-data rollout require university-approved provider/privacy terms, retention and residency controls, dependable capacity, authenticated authorization and limited data retrieval, workflow-specific validation and operational ownership. The prompt screen is a defense-in-depth screen, not comprehensive DLP.

## University-hosted alternative

Cloud remains the primary pilot. An optional authenticated, university-controlled OpenAI-compatible inference gateway can be provisioned on suitable university hardware. It uses the same assistant and permission/policy architecture, without a paid per-request model provider. It requires a real server, secure network path from SU-IFMS, TLS and capacity/latency verification; it is not provisioned by this repository and is not claimed live. Set AI_SIB_PROVIDER=self-hosted, AI_SIB_SELF_HOSTED_CONFIRMED=true, AI_SIB_SELF_HOSTED_ENDPOINT to the operator-owned HTTPS /v1/chat/completions endpoint (loopback HTTP is supported only for an app and service on the same local host), AI_SIB_SELF_HOSTED_API_KEY as a protected secret, and AI_SIB_MODEL to the verified deployed model. The database operator must choose the university-hosted capacity profile and install appropriate per-user and shared limits. No automatic switching between hosting modes, no OpenAI paid API fallback. All synthetic-only and development restrictions still apply.

## Verification

The new regression suites cover default-off configuration, authorization, live policy version changes, exact journal proposals, independent attempt budgets, private request records and no model rerouting on a quota failure. Model transport and route unit tests use synthetic mocked responses; they do not prove live inference. Run all required repository checks and native disposable database CI, and retain the protected presentation release separately. A live Groq test requires an actual free key, a correctly scoped isolated preview and separate authorized synthetic users. Do not claim completion of that step until observed.

## Live synthetic rehearsal, 29 December 2026

The real free Groq connection was exercised in a separate protected development preview. The model answered a creator question, selected HR/Attendance/Payroll and Procurement context without a user selecting modules, and retrieved the exact approved fictional purchase order DEMO-PO-DEC-2 (6,500,000.00 IQD). The invoice variance values quoted in the response matched the effective fictional policy. A natural-language request generated an unsaved balanced 1,000 IQD bank-to-cash proposal and opened the ordinary journal draft form; no draft, approval or posting was saved. Arabic and Sorani responses were exercised; official creator details, title and motto are anchored to the existing localized product identity to prevent invented spellings. Verified workflow controls are presented independently because generative answers, especially policy interpretations and language quality, remain imperfect.

The protected presentation release preceding AI-S.I-B is not modified. The current development database contains only synthetic demo data. Do not use this external-model pilot for real payroll, personal or financial data or claim that every answer or automated workflow is verified. The university's decision about real-data processing and infrastructure, and its actual server capacity, remain separate.
