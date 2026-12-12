import { scanWorktree, formatSanitizedFindings } from "./secret-scan-lib.mjs";

const history = process.argv.includes("--history");
const result = scanWorktree({ history });
const findings = [
  ...formatSanitizedFindings(result.findings),
  ...formatSanitizedFindings(result.historyFindings, true),
];

if (findings.length) {
  process.stderr.write(`Potential secret patterns found (values withheld):\n${findings.join("\n")}\n`);
  process.exitCode = 1;
} else {
  process.stdout.write(`Secret-pattern scan passed: ${result.filesScanned} current repository files scanned; matched values were not emitted.\n`);
  if (result.environmentFilesSkipped) {
    process.stdout.write(`Skipped ${result.environmentFilesSkipped} environment files without reading them.\n`);
  }
  if (history) {
    process.stdout.write(`History scan covered ${result.commitsScanned} commits and unique non-environment text blobs; ${result.historyEnvironmentFilesSkipped} environment-file revisions were skipped without reading them.\n`);
  }
}
