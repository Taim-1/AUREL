# AUREL engineering changelog

## 2026-11-30 — Production-readiness audit

- Confirmed the latest pre-audit verification run passed Flutter analysis/tests, Worker tests, Python ingestion tests, Firebase token-broker TypeScript validation, and remote catalogue API container build.
- Found that CI formatted 32 Dart files in its ephemeral checkout and uploaded them as an artifact without updating the pull-request branch. Updated the same-repository PR workflow to persist formatting corrections on the PR branch before analysis/tests. The revised workflow run is the validation gate for this change.
- Reconciled the free-cloud architecture documentation with the implemented optional D1-backed Worker endpoints.
- Documented that the D1 schema and read-only API exist, but no D1 ingestion pipeline exists; deploying the migration alone leaves the index empty.
- Updated the Worker manifest to distinguish an unbound D1 database from a configured-but-unverified binding. A configured binding is not evidence that the index is populated or that a global count is verified.
- No APK/AAB build, paid service, billing activation, PR merge, or production deployment was performed.
