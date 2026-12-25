// Next typegen loads the production configuration even though it never builds
// or calls the backend. Use disposable public-format placeholders for typegen.
import { createRequire } from "node:module";
import { spawnSync } from "node:child_process";

const require = createRequire(import.meta.url);
const env = {
  ...process.env,
  NEXT_PUBLIC_SUPABASE_URL: "https://example.invalid",
  NEXT_PUBLIC_SUPABASE_PUBLISHABLE_KEY: "sb_publishable_synthetic-typegen-placeholder",
};
for (const [file, args] of [
  ["next/dist/bin/next", ["typegen"]],
  ["typescript/bin/tsc", ["--noEmit"]],
]) {
  const result = spawnSync(process.execPath, [require.resolve(file), ...args], { env, stdio: "inherit" });
  if (result.error) throw result.error;
  if (result.status !== 0) process.exit(result.status ?? 1);
}
