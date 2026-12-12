const configuredTarget = process.env.LOCAL_PERF_URL;
if (!configuredTarget) {
  process.stderr.write("Set LOCAL_PERF_URL to an explicit local disposable application's /api/health/live URL.\n");
  process.exit(2);
}
let targetUrl;
try {
  targetUrl = new URL(configuredTarget);
} catch {
  process.stderr.write("LOCAL_PERF_URL must be a valid loopback URL.\n");
  process.exit(2);
}
if (
  targetUrl.protocol !== "http:" ||
  !["127.0.0.1", "localhost", "[::1]"].includes(targetUrl.hostname) ||
  targetUrl.pathname !== "/api/health/live" ||
  targetUrl.username || targetUrl.password || targetUrl.search || targetUrl.hash
) {
  process.stderr.write("LOCAL_PERF_URL must target only http://localhost, 127.0.0.1 or [::1] at /api/health/live, without credentials or extra URL data.\n");
  process.exit(2);
}
const target = targetUrl.toString();
const samples = [];
for (let index = 0; index < 10; index += 1) {
  const started = performance.now();
  const response = await fetch(target, { signal: AbortSignal.timeout(5_000), cache: "no-store" });
  await response.arrayBuffer();
  samples.push(performance.now() - started);
  if (!response.ok) {
    process.stderr.write(`Local liveness probe ${index + 1} returned HTTP ${response.status}.\n`);
    process.exit(1);
  }
}
const sorted = [...samples].sort((a, b) => a - b);
process.stdout.write(JSON.stringify({
  target: "loopback liveness only",
  samples: samples.length,
  minMs: Number(sorted[0].toFixed(2)),
  medianMs: Number(sorted[Math.floor(sorted.length / 2)].toFixed(2)),
  maxMs: Number(sorted.at(-1).toFixed(2)),
  acceptanceThreshold: null,
}) + "\n");
