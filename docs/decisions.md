# Decisions - 2026-11-30

# Decisions - 2026-12-03

## Build and tooling
- The project builds with Flutter 3.41.3 only. Newer SDKs break the
  Gradle 8.14 pin and rewrite lock and config files.
- Figtree is bundled as static font files; google_fonts is not used
  for it.
- The dev database is a remote Postgres set in backend/.env. Docker
  Postgres is no longer used.

## Dashboard
- A task due at 00:00 is an all-day task and becomes overdue only when
  its day ends. Overdue tasks are not repeated in Today; Needs
  attention and Recurring can still list them. Undated pending tasks
  stay in Today. Upcoming is the next 3 calendar days.
- Cards show at most 3 rows. Text scale is clamped to 0.9 to 1.2.
- The Overdue arrow opens the overdue list; the Today arrow opens the
  Calendar day view. Hero chips open the overdue, needs attention and
  recurring lists; Upcoming opens the Calendar week.
- The Overdue artwork shows the two most overdue tasks, with the
  longest bar for the most overdue.
- The bottom nav uses a lighter blur with a page-colour underlay, and
  the background, shadows and card chrome are cached, for frame rate.
  Frosted cards inside scroll views do not blur.
- Completing a task turns the circle green with a bounce, strikes the
  title through, then folds the row away. The UI spec lists
  tap-to-complete as not designed; the green fill, bounce and
  strike-through were added at Eword's request.

## Sync
- Times are sent in UTC. Each sync item is saved on its own, so one
  failure does not undo the others.
- A guest's tasks and categories move into the account at sign-in or
  sign-up. The sync queue and pull marker are per account.
- Tags do not sync yet.

## Recurring tasks
- Only the patterns the form offers are supported. The next task is
  created when the current one is completed; missed occurrences are
  skipped.
- Editing a task changes that task only; changing the repeat settings
  affects future tasks. Deleting the open task stops the series.
  Deleting an already completed one does not.
- "This one or all" choices and relative-day monthly patterns wait for
  the task form redesign.

## Auth
- users.name stores the display name. The API accepts registration
  without it, but the create account form requires it. It is returned
  at every sign-in and from GET /auth/me. A Google name is saved once
  and never overwritten.
- The splash has no tagline. The login photos are the handoff's city
  images. Create account has no confirm-password field.
- Guests can open the welcome screen from Settings and from the sync
  button. Forgot password is still a placeholder; Terms and Privacy
  are plain text.
- The welcome photo morphs into the form band (not in the UI spec).

## Known issues, not fixed
- The app opens Android's "Alarms and reminders" page on every launch.
- Task reminders and the morning digest are never scheduled, and the
  manifest lacks the receivers scheduled notifications need.
- The time picker's text-input mode crashes (reported, not
  reproduced).
- The task form does not save subtasks or tags on create.
- test/widget_test.dart is the broken Flutter template.
