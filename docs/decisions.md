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

# Decisions - 2026-12-07

## Calendar
- Tasks appear on the Calendar by due date and time. A due time of
  local midnight is all day. Tasks with no due date do not appear. An
  overdue task stays on its due day. Start date plays no part.
- Done tasks stay on their day, dimmed and struck through; they do not
  fold away as on the dashboard. In the Day view and the Month day
  card they keep their place; in the Week rows and the Month cells
  they are listed after the day's open tasks.
- Future occurrences of repeating tasks are drawn from the rule, from
  tomorrow onwards, and cannot be completed early. Tapping one opens
  the real open task.
- Day, Week and Month are one screen. The indigo card morphs between
  views; there is no inner navigator. One selected day is shared by
  the three views, and the calendar routes accept date=YYYY-MM-DD.
- The plus button and the empty states' button start a new task on
  the selected day.
- Month labels are the task title clipped to the cell; there is no
  short-title field.
- Tall tiles in the Day view start at 45 minutes.
- The month title opens the Material date picker; a month picker is
  not designed.
- Tapping a task opens the existing task detail; the redesigned detail
  sheet is separate work.

## Navigation
- The four bottom tabs switch instantly with no transition. The former
  200 ms fade let a leaving Calendar page claim the new page's
  content, which left the Calendar blank.

## Categories
- A category has an optional icon, one of: checklist, ring, cards,
  columns, grid, book, bag, trip, people, heart, idea, fitness. The
  server stores any short string; the app falls back to the name rule,
  then the checklist.
- Five default categories (Work, Health, Personal, Finance, Home) are
  created by the server for every new account and by the app once for
  a new guest. When guest data joins an account, at sign-up or
  sign-in, any guest category whose name matches one of the account's
  is merged into it, the five defaults included.
- The app database is at schema version 2; this was its first
  migration.

## Known issues, not fixed
- Opening the welcome screen and returning within 100 ms from code
  breaks the outer shell; not reachable by tapping (reproduced in a
  timed test, not on the phone).
- Scrolling and animation run at about 30 to 40 fps on the Redmi Note
  11 across the app (measured on the phone, 7 Dec 2026).
- A default category a guest deleted returns when they create an
  account. Guests from before this build do not get the defaults
  unless they tap Continue as guest again from the welcome screen.
- Clearing a date, time, duration or category on an existing task does
  not save.
- Cancel on an untouched new task asks "Discard changes?".

# Decisions - 2026-12-08

## Task detail sheet
- Task detail is a tall bottom sheet, 78 dp below the top of the
  screen, with Start and Complete, Complete, or Re-open pinned at the
  bottom. It stays open after a status change.
- The time shown runs from the due time to the due time plus the
  duration. Midnight reads "All day". Repeats shows a short label or
  "Never".
- A finished task shows "Finished at HH:MM" for today, otherwise
  "Finished on" with the date.
- The word Overdue uses the coral accent, not the red token.
- The edit and delete icons on the sheet and the back arrow on the
  auth screens are bare, with no square behind them.
- Sub-tasks are added from the sheet, including a quiet add row under
  existing ones. Finished tasks show no add controls.
- Deleting asks "Delete this task?" on a short sheet, says it cannot
  be undone, and says it stops the repeat for a repeating task.
- Re-opening a finished repeating task removes the next task that
  finishing created, when that task is still untouched.
- Sub-tasks sync as their own entity, "subtask", with a deleted
  marker on both sides, last write wins per sub-task, pushed after
  their tasks. Backend migration c4d8f2a61b93; the app database is at
  schema version 3.
- Sync calls wait 60 seconds and push 20 changes at a time.
- The sheet reads its task through taskDetailProvider, because Task
  equality compares ids only.

## Known issues, not fixed
- Search still opens the old full page; the search rebuild replaces
  it and removes the /task/:id page.
- A sub-task cannot be renamed or removed from the sheet.
- Re-opening a task through the edit form does not remove the next
  task.
- The task form still does not save sub-tasks or tags, and tags do
  not sync.
- A change made offline and pushed late can be missed by another
  device, because the delta compares client times with a server
  marker.
- Notification taps do not open a task.
- Migrations a7c3e19d5b42 and c4d8f2a61b93 have not been run on
  production.
