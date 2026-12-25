import { execFileSync } from "node:child_process";
import { readFileSync } from "node:fs";
import path from "node:path";

const secretPatterns = [
  ["private-key material", /-----BEGIN (?:RSA |EC |OPENSSH )?PRIVATE KEY-----/g],
  ["Supabase secret key", /\bsb_secret_[A-Za-z0-9_-]{20,}\b/g],
  ["service-role JWT", /eyJ[A-Za-z0-9_-]+\.eyJ[A-Za-z0-9_-]+\.[A-Za-z0-9_-]+/g],
  ["credential assignment", /(?:SERVICE_ROLE_KEY|SUPABASE_SERVICE_ROLE_KEY|SECRET_ACCESS_KEY)\s*[:=]\s*["']?(?!replace-with|example|placeholder)[A-Za-z0-9_./+=-]{16,}/gi],
];

const ignoredGeneratedPath = (file) => {
  const normalized = file.replaceAll("\\", "/");
  return normalized.split("/").some((part) => ["node_modules", ".next", ".git", "coverage", "dist", "build"].includes(part)) ||
    normalized.startsWith("supabase/.temp/");
};

export function isEnvironmentFile(file) {
  const basename = path.posix.basename(file.replaceAll("\\", "/"));
  return basename === ".env" || basename.startsWith(".env.") || basename === ".env.local";
}

export function scanSecretPatterns(source) {
  const matches = [];
  const lines = source.split(/\r?\n/);
  lines.forEach((line, index) => {
    for (const [kind, pattern] of secretPatterns) {
      pattern.lastIndex = 0;
      if (pattern.test(line)) matches.push({ line: index + 1, kind });
    }
  });
  return matches;
}

function textPath(file) {
  return !ignoredGeneratedPath(file) && !isEnvironmentFile(file) &&
    !/\.(?:png|jpe?g|gif|webp|ico|woff2?|ttf|pdf|zip|gz|map)$/i.test(file);
}

export function scanWorktree({ cwd = process.cwd(), history = false } = {}) {
  const files = execFileSync("git", ["ls-files", "-co", "--exclude-standard", "-z"], { cwd }).toString("utf8").split("\0").filter(Boolean);
  const findings = [];
  let environmentFilesSkipped = 0;

  for (const file of files) {
    if (isEnvironmentFile(file)) {
      environmentFilesSkipped += 1;
      continue;
    }
    if (!textPath(file)) continue;
    let source;
    try { source = readFileSync(path.resolve(cwd, file), "utf8"); }
    catch { continue; }
    for (const match of scanSecretPatterns(source)) findings.push({ file, ...match });
  }

  const historyFindings = [];
  let historyEnvironmentFilesSkipped = 0;
  let commitsScanned = 0;
  if (history) {
    const commits = execFileSync("git", ["log", "--all", "--format=%H", "--no-show-signature"], { cwd, encoding: "utf8", maxBuffer: 16 * 1024 * 1024 }).trim().split(/\r?\n/).filter(Boolean);
    commitsScanned = commits.length;
    const blobs = new Map();
    for (const commit of commits) {
      let tree;
      try { tree = execFileSync("git", ["ls-tree", "-r", "--format=%(objectname)%x09%(path)", commit], { cwd, encoding: "utf8", maxBuffer: 16 * 1024 * 1024 }); }
      catch { continue; }
      for (const row of tree.split(/\r?\n/).filter(Boolean)) {
        const separator = row.indexOf("\t");
        if (separator < 0) continue;
        const blob = row.slice(0, separator);
        const file = row.slice(separator + 1);
        if (isEnvironmentFile(file)) { historyEnvironmentFilesSkipped += 1; continue; }
        if (!textPath(file)) continue;
        if (!blobs.has(blob)) blobs.set(blob, { commit, file });
      }
    }
    for (const [blob, location] of blobs) {
      let source;
      try { source = execFileSync("git", ["cat-file", "blob", blob], { cwd, encoding: "utf8", maxBuffer: 8 * 1024 * 1024 }); }
      catch { continue; }
      for (const match of scanSecretPatterns(source)) historyFindings.push({ ...location, ...match });
    }
  }
  return { filesScanned: files.filter((file) => textPath(file)).length, environmentFilesSkipped, findings, commitsScanned, historyEnvironmentFilesSkipped, historyFindings };
}

export function formatSanitizedFindings(findings, history = false) {
  return findings.map((finding) => `${history ? `${finding.commit}:` : ""}${path.normalize(finding.file)}:${finding.line}: ${finding.kind}`);
}
