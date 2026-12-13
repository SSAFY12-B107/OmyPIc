#!/usr/bin/env bash
set -euo pipefail
out="$RUNNER_TEMP/scans"
mkdir -p "$out"
failed=0
for name in web api; do
  docker save "omypic-$name:ci" -o "$out/$name.tar"
  docker run --rm -v "$out:/scan" -v trivy-cache:/root/.cache/trivy \
    aquasec/trivy:0.77.0 image --scanners vuln --no-progress --timeout 10m \
    --input "/scan/$name.tar" --format json --output "/scan/$name.json"
  report="$out/$name.json"
  jq -e '.Results | length > 0' "$report" >/dev/null
  echo "### $name image" >> "$GITHUB_STEP_SUMMARY"
  jq -r '[.Results[].Vulnerabilities[]?] | group_by(.Severity)[] | "- \(.[0].Severity): \(length)"' "$report" >> "$GITHUB_STEP_SUMMARY"
  jq -r '.Results[].Vulnerabilities[]? | select(.Severity=="HIGH" or .Severity=="CRITICAL") | [.Severity,.PkgName,.VulnerabilityID,.InstalledVersion,.FixedVersion,.PkgPath] | @tsv' "$report"
  if ! jq -e '[.Results[].Vulnerabilities[]? | select((.Severity=="CRITICAL" or .Severity=="HIGH") and (.FixedVersion // "") != "")] | length == 0' "$report"; then
    echo "::error::Fixable HIGH/CRITICAL vulnerabilities in $name"
    failed=1
  fi
done
exit "$failed"
