# Security Testing Report (2026-03-04)

## Scope
This report covers initial security testing on the repository using SAST, secret scanning, and dependency scanning.

## Tools and commands executed
- `semgrep scan --config p/security-audit --error --json --output security-testing/semgrep-security-audit.json .`
- `gitleaks detect --source . --report-format json --report-path security-testing/gitleaks-report.json`
- `cd common-app-lib && lein check-sec` (failed; see blockers)
- `lein install-no-clean!` (partial mitigation to install local SNAPSHOT dependencies)
- `trivy fs --scanners vuln,secret,misconfig --format json --output security-testing/trivy-fs.json .`

## Blockers and mitigations
1. **Dependency-check execution blocker:** `lein check-sec` failed due unresolved local SNAPSHOT dependencies and then due NVD feed access (HTTP 403) against legacy NVD URL.
   - Mitigation 1: ran `lein install-no-clean!` to build/install local module snapshots.
   - Mitigation 2: switched to Trivy vulnerability scanning to complete dependency-vulnerability objective.

2. **Secret scan performance blocker:** `detect-secrets scan` on this repository was prohibitively slow due repo size/resource files.
   - Mitigation: switched to `gitleaks detect`, which completed successfully.

## Findings

### High/Medium confidence code findings
1. **Potential HTML attribute injection (unquoted template variable)**
   - File: `site-templates/resources/templates/base-tophat.html:8`
   - Evidence: `data-status-api-url={{ status-app-url }}`
   - Risk: If attacker-controlled data reaches `status-app-url`, unquoted attribute context may allow attribute/value breaking and script gadget injection.
   - Recommendation: Quote and strictly validate/whitelist URL values, e.g. `data-status-api-url="{{ status-app-url }}"`.

2. **Potential HTML attribute injection (unquoted template variable)**
   - File: `site-templates/resources/templates/landing-tophat.html:8`
   - Evidence: `data-status-api-url={{ status-app-url }}`
   - Risk/Recommendation: same as above.

3. **Unsafe HTML rendering via `|safe` in docs templates**
   - Files:
     - `access-control-app/resources/templates/access-control-docs-static.html:6`
     - `ingest-app/resources/templates/ingest-docs-static.html:6`
     - `search-app/resources/templates/search-docs-static.html:6`
   - Evidence: `{{ page-content|safe }}`
   - Risk: If any upstream content source can be influenced by untrusted input, XSS is possible.
   - Recommendation: enforce trusted-content pipeline (sanitization/allowlist) before rendering, and document trust boundaries.

4. **Template variable directly in `href` contexts**
   - File examples:
     - `search-app/resources/templates/stac-search-docs.html:6`
     - `search-app/resources/templates/stac-search-docs.html:7`
     - `search-app/resources/templates/stac-search-docs.html:8`
   - Evidence: `<a href="{{ stac-docs-url }}">`, etc.
   - Risk: if URL variables can be user-influenced, `javascript:` or similar URI payloads can lead to XSS/open-redirect style abuse.
   - Recommendation: server-side URL allowlist (scheme+host), canonicalization, and CSP hardening.

### Dependency risk findings (scanner-based)
Trivy identified numerous vulnerable/outdated dependencies across generated `pom.xml` files (314 total vulnerability records). Notable recurring packages include:
- `com.fasterxml.jackson.core:jackson-core` (multiple modules)
- `org.apache.logging.log4j:log4j-core` (multiple modules)
- `commons-io:commons-io` in legacy dependency chains
- `org.bouncycastle:*` in multiple modules

Representative declaration locations tied to dependency baselines:
- Top-level managed dependencies include older library versions in `project.clj` (e.g., `cheshire`, `clj-http`, and others). 
- Service-level dependency sets in module `project.clj` files (e.g., `search-app/project.clj`).

## Secret scanning observations
- Gitleaks reported 12 matches in `dev-system/resources/kms_examples/*`.
- Matches appear UUID-like identifiers in sample/example datasets, not obviously live credentials.
- Recommendation: add allowlist patterns/comments for known-safe fixtures to reduce alert fatigue.

## Next actions
1. Fix template issues (quote attributes, constrain URL variables, and verify trust model for `|safe`).
2. Build dependency remediation plan from Trivy JSON (prioritize HIGH severity and internet-facing services).
3. Update or replace lein dependency-check plugin configuration to modern NVD API strategy (or deprecate in favor of Trivy/OSV pipeline).
4. Add secret-scan baselines/allowlists for sample data directories.

## Continued testing (Phase 2)

### Additional tools/results
- Semgrep secrets profile (`p/secrets`): **0 findings**.
- Gitleaks working-tree scan (`--no-git`): **12 findings** (same three KMS example fixture files).
- Trivy misconfiguration-only scan: **16 Dockerfile targets with findings**.
- Targeted unit tests validating existing security controls:
  - SQL injection guardrail tests in metadata-db app passed.
  - Launchpad token validation tests in common-app-lib passed.

### New findings from continued testing

5. **Container hardening: images run as root by default (absence of `USER`)**
   - Representative files:
     - `access-control-app/Dockerfile` (no `USER` directive after image declaration and command setup)
     - `dev-system/Dockerfile` (no `USER` directive)
   - Risk: If an attacker gains code execution, root in container increases blast radius and host escape impact.
   - Recommendation: add dedicated non-root runtime user/group and switch with `USER`.

6. **Container hardening: apt usage patterns in Dockerfiles**
   - `dev-system/Dockerfile:3-6` uses `apt-get update` + install without `--no-install-recommends`.
   - `dev-system/Dockerfile.ecs:3` uses standalone `RUN apt-get update` layer.
   - `dev-system/Dockerfile.ecs:4` uses install without `--no-install-recommends`.
   - `subscription/notify-lambda/Dockerfile:5` uses install without `--no-install-recommends`.
   - Risk: enlarged attack surface, stale package indices in layered images, unnecessary packages.
   - Recommendation: combine update/install/cleanup in one layer, include `--no-install-recommends`, remove apt lists.

### Secret-scan triage refinement
- Repeated gitleaks detections continue to map to UUID-like identifiers in example KMS fixtures, e.g.:
  - `dev-system/resources/kms_examples/dataformat_full:64`
  - `dev-system/resources/kms_examples/projects_full:375`
  - `dev-system/resources/kms_examples/providers_full:378`
- Recommendation: keep scans enabled but add explicit allowlist rules for known fixture patterns/paths to reduce false-positive fatigue while preserving secret-detection signal.

## Continued testing (Phase 3)

### Additional tools/results
- `pip-audit` executed against all discovered Python `requirements.txt` files.
- `hadolint` executed across all repository `Dockerfile*` files.
- `bundler-audit` executed against `system-validation-test/Gemfile.lock`.

### New findings from continued testing

7. **Python dependency vulnerability in local development requirements**
   - File: `job-utilities/local_development/requirements.txt:1`
   - Evidence: `urllib3~=2.5.0`
   - Scanner evidence: `pip-audit` reported `CVE-2025-66418`, `CVE-2025-66471`, `CVE-2026-21441` with fixes at `urllib3` `2.6.x`.
   - Recommendation: bump to a fixed version range (e.g., `urllib3>=2.6.3,<3`).

8. **Ruby dependency advisory in system validation test harness**
   - File: `system-validation-test/Gemfile.lock:47`, `:49`, `:51`, `:53`, `:86`
   - Evidence: `nokogiri 1.18.9` lock entries
   - Scanner evidence: `bundler-audit` reported `GHSA-wx95-c6cv-8532` with recommended fix `>= 1.19.1`.
   - Recommendation: update lockfile to `nokogiri >= 1.19.1` (all platform variants).

9. **Dockerfile hardening and reproducibility issues (hadolint)**
   - Shell-form command usage (signal for command parsing ambiguity and less robust runtime behavior):
     - `access-control-app/Dockerfile:8`
     - `bootstrap-app/Dockerfile:8`
     - `indexer-app/Dockerfile:8`
     - `ingest-app/Dockerfile:8`
     - `metadata-db-app/Dockerfile:8`
     - `mock-echo-app/Dockerfile:8`
     - `search-app/Dockerfile:8`
     - `virtual-product-app/Dockerfile:8`
   - Apt/package hygiene examples:
     - `dev-system/Dockerfile:3-6` (package install not pinned, no apt list cleanup, no `--no-install-recommends`)
     - `dev-system/Dockerfile.ecs:3-4,11` (separate `apt-get update`, unpinned install, no `--no-install-recommends`, `RUN cd` usage)
     - `subscription/notify-lambda/Dockerfile:5` and `subscription/url-endpoint-test-lambda/Dockerfile:5` (un-pinned apt install, no apt list cleanup)
   - Recommendation: convert CMD to JSON exec form where needed, pin package versions where practical, combine apt update/install/cleanup in one layer, and add `--no-install-recommends`.

### Cross-check notes
- Python requirements scans were otherwise clean for:
  - `job-utilities/test/requirements.txt`
  - `job-utilities/job_router/requirements.txt`
  - `subscription/notify-lambda/requirements.txt`
  - `subscription/url-endpoint-test-lambda/requirements.txt`

## Continued testing (Phase 4)

### Additional checks/results
- Ran focused static log-safety query for sensitive-data exposure patterns across core service sources.
- Primary objective: identify raw credential/token material being written to logs.

### New findings from continued testing

10. **Sensitive token value is logged in cleartext in dev-system startup path**
   - File: `dev-system/src/cmr/dev_system/system.clj:49`
   - Evidence: `(info "Using system token" token)`
   - Risk: log persistence of bearer/system token increases secret exposure risk (developers, CI logs, shared log stores).
   - Recommendation:
     - remove raw token argument from log statement, or
     - replace with masked/scrubbed representation (e.g., fixed prefix/suffix only), and
     - keep only contextual metadata in logs (source/path used, not credential content).

### Verification notes
- Other reviewed token-oriented operational logs in sampled services primarily log token **type** or scrubbed values rather than full token bodies (for example launchpad token validation uses scrub-token logic).

## Continued testing (Phase 5)

### Additional checks/results
- Reinstalled Leiningen and re-ran additional security-related unit tests in `common-app-lib`.
- Attempted a metadata-db migration security test but dependency resolution remained blocked by missing local SNAPSHOT artifacts.
- Ran `osv-scanner` recursively as an additional advisory source for manifests/lockfiles.

### New findings/observations from continued testing

11. **Advisory noise risk from unpinned requirement manifests (OSV scanner behavior)**
   - OSV scanner reported multiple high-severity `urllib3`/`requests` advisories with package version shown as `0.0.0` for unpinned requirements entries.
   - Relevant files with unpinned entries:
     - `job-utilities/job_router/requirements.txt:2` (`urllib3` unpinned)
     - `job-utilities/test/requirements.txt:2` (`urllib3` unpinned)
     - `subscription/notify-lambda/requirements.txt:1` (`requests` unpinned)
   - Context: `subscription/notify-lambda/requirements.txt:3` already pins `urllib3>=2.6.0` to mitigate known vulnerability pressure.
   - Recommendation:
     - pin direct dependency versions in these requirement files,
     - prefer lockfile-based scanning where possible,
     - treat `0.0.0` advisory rows as triage-required rather than immediately exploitable without resolved version context.

### Validation notes
- Additional `common-app-lib` security-adjacent tests passed:
  - `cmr.common-app.test.api.request-logger`
  - `cmr.common-app.test.api.request-context-user-augmenter`
- Additional `metadata-db-app` test attempt (`cmr.metadata-db.test.migrations.055-remove-provider-services-tables`) was blocked by missing local SNAPSHOT dependencies (environment constraint).

## Continued testing (Phase 6)

### Tooling blocker fix implemented
To address local test execution blockers caused by unresolved in-repo SNAPSHOT artifacts, added:
- `security-testing/scripts/setup-lein-snapshots.sh`

Script behavior:
- ensures Leiningen is installed (installs to `/usr/bin/lein` if missing),
- installs a curated ordered set of in-repo modules to local `~/.m2` via `lein install`,
- prepares dependency graph needed by security-relevant tests in `common-app-lib` and `metadata-db-app`.

### Blocker status update
- **Fixed:** missing-local-SNAPSHOT blocker for targeted unit tests.
  - After running setup script, the previously blocked test succeeded:
    - `metadata-db-app` `cmr.metadata-db.test.migrations.055-remove-provider-services-tables`
- **Validated:** additional security-adjacent tests continue to pass:
  - `cmr.common-app.test.api.request-logger`
  - `cmr.common-app.test.api.request-context-user-augmenter`

### Follow-up recommendation
- Add this script (or equivalent module preinstall step) to security-test runbooks/CI preflight for local executions that target module-level tests depending on SNAPSHOT inter-module artifacts.
