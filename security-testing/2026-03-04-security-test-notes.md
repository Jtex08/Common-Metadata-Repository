# Security Testing Notes (2026-03-04)

## Scope
- Repository: Common-Metadata-Repository
- Goal: Begin comprehensive security testing with installable tools and produce findings with code references.

## Activity Log

- Installed tools: semgrep 1.154.0, detect-secrets 1.5.0, gitleaks v8, trivy 0.69.3, leiningen 2.12.0.
- Ran semgrep (`p/security-audit`) against repository; captured 16 findings.
- Attempted detect-secrets full scan; process was prohibitively slow due very large repo/resources and heavy multiprocessing behavior. Switched to gitleaks for equivalent secret scanning goal.
- Ran gitleaks over git history; 12 findings detected, all in sample KMS example data and matching UUID-like values.
- Attempted module dependency-check (`lein check-sec` in common-app-lib).
  - Initial failure root cause: local snapshot dependencies unavailable.
  - Mitigation: ran `lein install-no-clean!` to install local snapshot artifacts.
  - Secondary failure root cause: dependency-check plugin attempted legacy NVD feed URL and received HTTP 403.
  - Alternative adopted: ran Trivy filesystem vuln/secret/misconfig scan successfully.
- Trivy scan produced dependency vulnerability inventory and misconfiguration findings.

## Phase 2 Activity Log (continued)
- Ran Semgrep secrets rule pack (`p/secrets`): 0 findings.
- Ran Gitleaks in `--no-git` mode for working tree only: 12 findings, same sample KMS example files as previous run.
- Ran Trivy misconfiguration-only scan to isolate container hardening findings.
- Executed targeted security-relevant unit tests:
  - `metadata-db-app` SQL helper and granule table SQL injection rejection tests passed.
  - `common-app-lib` launchpad token validation tests passed.

## Phase 3 Activity Log (continued)
- Installed `pip-audit` and scanned all Python requirements files found in repo.
  - Found vulnerabilities only in `job-utilities/local_development/requirements.txt` (`urllib3~=2.5.0`).
- Installed `hadolint` and linted all Dockerfiles.
  - Repeated warnings across service Dockerfiles for shell-form `CMD`, unpinned package installs, apt cleanup, and no `--no-install-recommends` usage.
- Installed `bundler-audit` and scanned `system-validation-test/Gemfile.lock`.
  - Found `nokogiri 1.18.9` advisory (`GHSA-wx95-c6cv-8532`) with fix `>= 1.19.1`.

## Phase 4 Activity Log (continued)
- Performed targeted static review for potential sensitive-data logging patterns (`token`, `authorization`, `password`, `secret`) in operational source trees.
- Confirmed one high-signal issue in `dev-system` where full system token value is logged (`info "Using system token" token`).
- Cross-checked nearby token-related logs in ingest/search/common-app for token-type logging and token scrubbing behavior.

## Phase 5 Activity Log (continued)
- Reinstalled `lein` (environment reset removed prior installation) and attempted broader security-relevant unit test execution.
- Successfully ran `common-app-lib` tests for request logging and request-context augmentation.
- Attempted additional `metadata-db-app` migration security test run but blocked by unresolved local SNAPSHOT dependencies in this environment.
- Installed and ran `osv-scanner` recursively across repository manifests/lockfiles to cross-check dependency advisories.
  - Observed high noise from unpinned requirement entries reported as version `0.0.0`; treated as scanner limitation/noise for unpinned manifests.

## Phase 6 Activity Log (continued)
- Implemented `security-testing/scripts/setup-lein-snapshots.sh` to automate installation of local SNAPSHOT modules required for test dependency resolution.
- Reproduced previously blocked `metadata-db-app` migration security test; confirmed initial failure mode was unresolved local SNAPSHOT artifacts.
- Ran the new setup script and re-ran blocked tests.
  - `metadata-db-app` migration test now passes.
  - `common-app-lib` request logging/request-context tests pass with local SNAPSHOT graph installed.
