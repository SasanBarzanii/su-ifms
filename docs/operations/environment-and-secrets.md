# Environment and secret safety

## Environments evidenced

The repository contains a local Supabase configuration and an application
configured through `NEXT_PUBLIC_SUPABASE_URL` and
`NEXT_PUBLIC_SUPABASE_PUBLISHABLE_KEY`. A hosted staging or production
environment is not established by repository evidence. The values are not
printed here. `.env.example` contains placeholders only; `.env.local` must not
be read, logged or committed.

## Rules

* `NEXT_PUBLIC_*` values are bundled for browser use. They must be publishable
  values and never service-role, database-password or other privileged values.
* Production Supabase URLs must use HTTPS. HTTP is accepted only for loopback in
  non-production execution by the shared configuration validator.
* The shared validator rejects URL credentials/query/hash components and
  modern secret keys, privileged JWT claims, and unknown key formats. A
  production build runs this check before browser compilation. This is a
  guardrail, not a complete secret scanner or proof of secret absence.
* Keep `.env*` ignored; `.env.example` is the sole explicit tracked exception.
  The repository scanner reports file, line and pattern kind only, never a
  matched value. It skips all `.env*` files without opening them, generated
  paths and common binary extensions. Its optional history mode scans unique
  text blobs reachable from local Git refs, but does not prove provider
  settings, ignored-file contents, every binary format or remote-only history
  are clean. CI fetches repository history before invoking this mode.
* If a real credential is suspected in source or history, stop publication,
  preserve evidence safely, and use an approved incident process. Do not paste
  the value into an issue, report, terminal or chat.

Environment inventory, provider, operators, storage, credential lifecycle,
rotation authority, and approval are **UNRESOLVED — institutional confirmation
required**.
