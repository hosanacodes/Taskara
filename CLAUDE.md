# CLAUDE.md

## Project
Taskara is a local-first Android task app.
- Flutter app in `app/`; FastAPI + PostgreSQL backend in `backend/`.
- SQLite (Drift) is the device source of truth. The sync service mirrors it to the API.

## Docs index
Read only what a task needs. If a listed file does not exist yet, say so; do not guess its contents.
- `docs/architecture.md`
- `docs/srs.md`
- `docs/file-structure.md`
- `docs/progress.md`
- `docs/prompting-guide.md`
- `docs/decisions.md`

## Design handoff
- The redesign source of truth is `Designs/taskara-design-handoff/docs/ui-spec.md`.
- Under the same `Designs/taskara-design-handoff/` folder: renders in `docs/design/screens/`,
  mockups in `docs/design/mockups/`, and `docs/design/logo-mark.svg` beside them.
- The `Designs/` folder is gitignored and local only.

## Rules
- Never commit, merge or add co-author lines unless told.
- Never install libraries or change architecture without approval.
- Never touch files outside scope.
- Never call production from local dev.
- Stop and report when code contradicts the docs.

## Flutter
- Riverpod 3 patterns only.
- Layering is UI -> provider -> repository -> DAO. Do not skip layers.
- Never hand-edit `*.g.dart`; run `D:\SDKs\flutter-3.41.3\bin\dart.bat run build_runner build`
  in `app/`.
- Run all flutter commands with `D:\SDKs\flutter-3.41.3\bin\flutter.bat`. Revert any file
  another SDK rewrites.
- Colours and spacing come from `app/lib/theme` only.

## Backend
- Configuration goes through `backend/app/core/config.py`.
- Responses go through Pydantic schemas.
- Schema changes need an Alembic migration.

## Local dev
- Development uses a remote dev PostgreSQL database, set through `DATABASE_URL` in
  `backend/.env` (gitignored). Docker is no longer needed.
- Never print, log or commit the connection string.
- Backend, from `backend/`: `uvicorn app.main:app --reload --host 0.0.0.0`
- The Android emulator reaches the host at `10.0.2.2`.

## Known issues
Existing rule breaks as of 2026-11-30. Do not copy them or fix them unless asked.
They alone are not a reason to stop.
- Layering, in `app/lib/`:
  - `screens/task/task_detail_screen.dart` calls `subtasksDao` directly.
  - `screens/task/task_form_screen.dart` calls the task repository directly.
  - `services/sync_service.dart` and `services/rollover_service.dart` call DAOs directly.
- Theme: many screens, widgets and the router use literal colours (`Color(0x...)`, `Colors.`)
  and literal spacing numbers.
- Responses: both routes in `backend/app/routers/sync.py` and the `/` route in
  `backend/app/main.py` return plain dicts with no response model.
