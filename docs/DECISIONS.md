# AUREL architecture decisions

## Non-negotiable product constraints

1. **Zero billing:** no payment card, paid plan, trial credits, automatic upgrade, or paid fallback. Free-quota exhaustion must degrade the affected cloud feature gracefully.
2. **Rights before playback:** metadata access is not a playback licence. A track becomes playable only when the exact recording/version and the intended in-app playback route are authorized.
3. **No permanent stream-audio storage:** playback may use short transient buffers and bounded artwork/metadata caches. Stream audio is not permanently saved.
4. **Truthful catalogue metrics:** distinguish provider records, release-track appearances, unique recording identities, popularity-backed recordings, and playable recordings. Never report the 100-million target as achieved without auditable identity evidence.
5. **No false feature completion:** CI success does not prove deployment, imported data, playback rights, or real-device acceptance.

## Cloud architecture

- Flutter federates paginated official provider catalogues and uses one in-app player.
- Cloudflare Workers Free hosts lightweight AUREL-owned endpoints and never proxies audio.
- Cloudflare D1 is optional and bounded. Its current schema supports a CC0 MusicBrainz metadata subset and aggregate ListenBrainz popularity, not a 100-million-recording index.
- The D1 migration and read-only Worker endpoints are implemented, but a D1 ingestion pipeline is not. A migration-only deployment creates an empty index.
- Firebase Spark is reserved for authentication and compact personal-library sync. Firebase Cloud Functions and hosted PostgreSQL are excluded from the zero-billing production baseline.

## Verification policy

- CI must format source deterministically and ensure the formatted source is the source being tested and retained in Git.
- Flutter analysis, unit tests, Worker tests, ingestion tests, and API container build are necessary but not sufficient.
- Production deployment requires live endpoint smoke checks. Release requires real Android-device QA.
- Keep the current feature PR unmerged until its complete verification run and review are successful.
