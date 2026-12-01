# Superseded: legacy streaming-only storage policy

**This document is retained only for historical context. It is not an active product or engineering policy.**

The former streaming-only rule set is superseded by:

- `docs/architecture/DOWNLOAD_FIRST_CATALOG_POLICY.md`
- `docs/architecture/MUSIC_CATALOG.md`
- `docs/architecture/SMART_CATALOG_POLICY.md`

The current AUREL rule is the opposite of the old streaming-only rule:

1. A recording may play only when the exact same full audio file has an eligible in-app download path.
2. The stream URL and download URL must identify the same file and pass provider-host checks.
3. Only the currently allowlisted providers and accepted item-level licence declarations can enter the playable/downloadable pool.
4. The user may stream an eligible recording before pressing Download, but AUREL must always offer that same file for download.
5. The user-selected file is saved only in AUREL private app storage after file validation. The app does not bulk-download the catalogue or upload audio to cloud services.
6. A local path or legacy `isDownloaded` flag is not rights evidence; saved items must retain their provider and licence provenance.

Do not use the historical provider rankings, Listening History-only Downloads design, or the statement that permanent offline audio saving is disabled. Read the current Download-First Catalog Policy before changing providers, playback, storage, or UI.
