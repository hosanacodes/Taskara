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
- Tags sync inside their task, and the task form saves tags and
  sub-tasks; see Decisions - 2026-12-09.

## Recurring tasks
- Only the patterns the form offers are supported. The next task is
  created when the current one is completed; missed occurrences are
  skipped.
- Editing a task changes that task only; changing the repeat settings
  affects future tasks. Deleting an open repeating task offers "This
  task only" or "This and all future tasks"; see Decisions -
  2026-12-09, Repeats. Deleting an already completed one does not stop
  the series.
- The "this one or all" choice and relative-day monthly patterns are
  done; see Decisions - 2026-12-09, Repeats.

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
- The morning digest is never scheduled. Fixed; see Decisions -
  2026-12-15, Morning summary.
- The time picker's text-input mode crashes (reported, not
  reproduced).
- test/widget_test.dart was the broken Flutter template. Removed on
  2026-12-11.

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
- Tall tiles in the Day view start at 45 minutes. Superseded on 2026-12-10, see below.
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
  account. Guests from before this build do not get the defaults, and
  tapping Continue as guest again from the welcome screen does not
  give them: it only goes back. Defaults are created once, and only
  for names the user does not already have.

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
- Deleting asks "Delete this task?" on a short sheet and says it
  cannot be undone. An open repeating task asks which tasks to delete;
  see Decisions - 2026-12-09, Repeats.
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
- A change made offline and pushed late can be missed by another
  device, because the delta compares client times with a server
  marker. Fixed by pulling on server_updated_at; see Decisions -
  2026-12-10, Sync.
- Migrations a7c3e19d5b42 and c4d8f2a61b93 have not been run on
  production.

# Decisions - 2026-12-09

## Task form
- Add and edit use one tall sheet (showTaskFormSheet,
  showTaskEditSheet). The full-page form and the /task/new and
  /task/:id/edit routes are removed.
- One date and one time range: the start time is stored as due_at and
  the end sets duration_mins. No time means all day (local midnight).
  The form does not set start_at; an edit clears an existing start_at
  when the due moment changes.
- No Status in the form. New tasks start pending.
- Editing can clear description, date, duration and category. Saves go
  through createTaskFromForm and updateTaskFromForm.
- Pickers open inline, one at a time. The Starts wheel has no 00:00.
- Closing a form with changes asks before discarding.
- After an edit from task detail, the detail sheet opens again.
- Sub-task changes in edit mode apply on Save. An entry is edited by
  tapping it; clearing its text removes it.
- The close X is a bare icon although the mockups draw a square.
- Category tiles follow the app's alphabetical order. A new category
  takes its colour from the chosen icon; typing an existing name
  selects that category.
- Default categories are created only for names the user does not
  have, so they cannot double.

## Repeats
- Monthly repeats can be "on day N" or "on the first to fourth or last
  weekday".
- Editing a task does not change a monthly rule's day unless the date
  or the repeat changes.
- Deleting a repeating task offers "This task only" (the next one is
  created) or "This and all future tasks". A task removed with "This
  task only" does not use up one of an "after N times" series.

## Tags
- A tag is its cleaned name (trimmed, no leading #, lower case). Tags
  sync inside the task as tag_names; a missing key leaves links alone,
  a list replaces them. No tag records are synced and there is no
  migration.
- Task detail lists tags alphabetically.
- Tags saved on a device before this change reach the server only when
  the task is next edited.

## Reminders
- A task stores reminder_mins, minutes before its start (due_at).
  All-day tasks count back from 09:00. Backend migration 2d4fcc40c9b9;
  Drift schema 4.
- A reminder needs a date. New tasks take the Settings default once
  they have a date unless the user chose one.
- Notifications are scheduled only for pending tasks and are
  rescheduled after every task change, after a sync that changed
  tasks, at app start and at sign-in; sign-out cancels them.
- Exact-alarm access is requested when a reminder is picked by hand,
  not at launch; without it reminders are inexact.
- Tapping a reminder opens the task over the current screen.

## Known issues, not fixed
- Not checked: reminders after a phone reboot, the release build's
  shrinker rules, the sign-in, sign-out and sync reminder hooks on a
  device, Doze, and a refused notification permission. The reboot was
  checked on 2026-12-15; see Decisions - 2026-12-15, Phone restart. So
  was the refused permission; see Decisions - 2026-12-15, Notification
  permission. The release build's shrinker rules, the reboot with a
  release build, and Doze with battery saver were checked on 2026-12-15
  too; see Decisions - 2026-12-15, Release build and battery checks.
- Two app cards can appear in recents after a notification tap.
- Morning digest is never scheduled; overdue alerts have no caller;
  the rollover notification cancels itself; the rollover counts
  today's all-day tasks as overdue. The last two are fixed; see
  Decisions - 2026-12-15, Day-start check. The overdue alerts part is
  fixed too; see Decisions - 2026-12-15, Missed-task alert. So is the
  morning digest part; see Decisions - 2026-12-15, Morning summary.
- Search keeps listing a task deleted from the full page until the
  query changes.
- TaskRepository.createTask and updateTask are used only by tests.
- test/widget_test.dart did not compile. Removed on 2026-12-11.

## Deploy order
- The backend must be deployed before an app build from this branch
  syncs with production: an older server returns empty tag lists and
  would wipe local tags.
- The next backend deploy runs migrations a7c3e19d5b42, c4d8f2a61b93
  and 2d4fcc40c9b9.

# Decisions - 2026-12-10

## Settings page
- Settings is one grouped page: General, Tasks, Notifications, Your
  data, About and Account.
- A profile card at the top shows the backup status and Sync now.
  Guests see a guest card and no Account group.
- Rate Taskara and Privacy policy are left out until a store listing
  and a policy page exist.
- The Categories and Edit profile headers use a bare back chevron
  although the mockups draw a square.

## Pickers
- Theme, Reminder for new tasks, Start of my day and the Morning
  summary time each open a short sheet. Superseded on 2026-12-15, see
  below.
- Reminder for new tasks offers None (stored as 0), 15 min, 30 min,
  1 hour, 2 hours and 1 day.
- Start of my day is saved under wake_up_hour and wake_up_minute and
  applies at the next app start. Superseded on 2026-12-15, see below.
- On Morning summary the row opens the time; only the switch turns it
  on or off. Superseded on 2026-12-15, see below.

## Categories
- Categories have their own screen under Settings.
- Adding uses the task form's new category sheet. Editing reuses it:
  the colour follows the icon and a duplicate name is refused.
- Deleting asks first. The category's tasks are kept and show no
  category; their stored category id is not cleared.

## Sign out
- Sign out asks first. Local data stays on the phone under the
  account, and the backup status resets.

## Export
- Export uses share_plus 12.0.2; 13.x conflicts with
  flutter_secure_storage_windows.
- It writes one JSON file of tasks and categories, with no ids, and
  shares it through the phone's share sheet. Guests can export.

## Delete account
- For 30 days after a delete, signing in by email or Google restores
  the account, and registering with that email is refused.
- After 30 days the account and all its data are permanently removed,
  by the daily cleanup inside the backend (at start and every
  ACCOUNT_PURGE_INTERVAL_HOURS) or when that email is used again.
- After a successful delete the app removes the account's local data
  and signs out.

## Edit profile
- Name and password are changed through PATCH /auth/me and POST
  /auth/password. Errors come back as 400 with plain text.
- Accounts that sign in with Google see no password section
  (has_password).
- The server's name wins at sign-in.
- Navigation refreshes only when the sign-in status changes.

## Search page redesign
- Search rests on a tile grid: three status tiles, then All tasks,
  each category and, only when such tasks exist, No category. Counts
  are live.
- Results come from one live stream of the account's tasks, filtered
  and sorted in Dart. The old one-shot search query and filter
  providers are removed.
- Search matches the task title only, in any letter case. Every match
  in a title is highlighted.
- A typed word, an open tile and the filters all combine. An open tile
  shows as a removable chip in the field.
- Filters allow several values per group. The sheet hides the group an
  open tile already fixes. Clear all resets filters and puts the sort
  back to due date.
- The filter message for an empty list shows only for status, priority
  or category filters, never for a sort alone.
- Done tasks stay in the list, struck through. A row stays in a status
  view after its circle is tapped, until the view is left; changing
  the search or tile counts as leaving.
- Rows open the task detail sheet. The old full task page and the
  /task/:id route are removed.
- Search no longer focuses its field on open, and the New task button
  shows on the Search tab.
- Search's overdue line uses the Dashboard's calendar-day count and
  wording.
- A task whose category was deleted counts under No category.

## Calendar
- Day view tall tiles: a tile grows tall only while its task is
  running now (today, not done, not a projected repeat, has a
  duration, start <= now < end). A running task of any length grows.
  Overlapping running tasks all grow. Tasks with a time but no
  duration never grow. Other tasks show their length in the grey
  line. Known limits: a task that runs past midnight is not tall after
  midnight; the height changes at the minute tick without animation.

## Sync
- A server copy returned on push replaces the local row only when its
  updated_at is strictly newer than the local row's. An equal or older
  copy is ignored and the queue item is still removed.
- The conflict rule is unchanged: the latest edit wins, a delete beats
  an edit.
- Cause: a resent change got "server_newer" back and overwrote a newer
  local edit.
- For a signed-in user the app also syncs by itself, and the status on
  screen follows: 3 seconds after the last local save; on return to
  the foreground, unless a sync ended in the last 30 seconds; and 2
  seconds after the last network report of a connection.
- A sync that ends offline or failed is retried when any account on the
  phone has changes waiting, not only the signed-in account: after 30
  seconds, 1 minute, 2 minutes, 5 minutes, then 15 minutes for every
  later try. A sync that works resets the waits.
- A sync asked for while one is running is followed by exactly one
  more run, however many times it was asked.
- Guests never sync automatically.
- Nothing syncs while the app is closed.
- Offline means the phone has no network when a sync starts.
  Unreachable means a request got no reply or a 5xx. Any other failure
  is an error.
- A sync that ends unreachable is retried on the same waits even with
  nothing queued.
- Waiting changes are the queued changes of the signed-in account.
- The dashboard cloud shows a tick only when nothing is waiting and a
  sync has worked. With changes waiting it shows an up arrow, and
  before the first sync that works, no mark. Unreachable and error
  both show the exclamation mark.
- Settings counts the waiting changes when idle or offline. When
  unreachable it says "Can't reach the server. Trying again soon."
  with the error icon. The status line may take two lines.
- A request sent with a token and refused with 401 renews it. Requests
  refused while a renewal runs wait for that one and share its outcome.
- Renewed (a 2xx with an access token, tokens saved): the request is
  sent once more, and its caller gets that answer or that error.
- Rejected (the renewal got a 401, or no refresh token is stored): the
  app runs the normal sign-out.
- Failed (anything else: no reply, a timeout, a 5xx, another status, an
  unreadable body, a token that cannot be saved): nothing is deleted,
  and the request fails with the renewal's error where it has one, so
  no reply or a 5xx reads as unreachable.
- Only a rejection signs the user out. A network or server fault never
  does, and neither does a 401 for a refresh token that is no longer
  the stored one.
- That sign-out keeps the local data and the sync queue on the phone.
- A sync run is for one account. Asked for the same account while it
  runs, the app joins it; asked for another, it waits for the run to
  end and then starts that account's.
- A run checks that its account is still the signed-in one before the
  owner repair; before the pull and after its reply; before the pull
  marker is saved, before missing rules are queued, before guest data
  is adopted and before the sub-task backfill; and before each push
  batch and after its reply.
- A run that fails a check is cancelled: it writes nothing more, and
  changes no status, backup time, retry or follow-up. Queue items it
  had not cleared stay queued.
- Sync requests are not sent, or replayed after a renewal, under
  another account's token: each is held back unless its account is the
  one stored on the phone.
- A new task pushed with one of the user's own deleted categories, or
  a task moved to one, is stored with no category. An update that
  keeps the category already stored on the task keeps it, even if that
  category has since been deleted. Unknown categories and other users'
  categories are still refused.
- A repeating task's next occurrence gets no category when the one it
  would copy is deleted or missing on the phone.
- A delete the server accepts also removes what was queued for the same
  record at or before it, and for a task what was queued for its
  sub-tasks by then.
- A create or update the server accepts also removes the refused changes
  queued for the same record at or before it.
- A change the server refuses does not fail the sync: a run in which
  every request got a reply ends as synced. The refusal is counted on
  the queued change.
- A change refused 5 times or more is parked: it is resent only in the
  first sync after the app starts and after each sign-in.
- A refused change is not counted as waiting and is no reason for a
  retry.
- When idle with a refused change, the dashboard cloud shows the
  exclamation mark, labelled "Some changes could not be backed up", and
  Settings says "N changes could not be backed up." ("1 change" for
  one) with the error icon and colour. This comes before the waiting
  and backed up states.
- The pull returns tasks, categories and sub-tasks by
  server_updated_at, the time the database stored them, and looks back
  120 seconds before the marker. Backend migration 9f1c6b2e4a87.
- The pull's server_time comes from the database clock, read before its
  queries.
- Last write wins still uses updated_at from the editing device.
- That migration stamps every existing row, so everything is sent to
  each device again, once.
- A sign-in or sign-up whose access token carries no user id fails, and
  nothing is stored.

## Known issues, not fixed
- Morning summary and Overdue alerts still send nothing. The Morning
  summary part is fixed; see Decisions - 2026-12-15, Morning summary.
  The Overdue alerts part is fixed too; see Decisions - 2026-12-15,
  Missed-task alert.
- A restore makes tokens issued before the deletion work again.
- Changing the password does not sign other devices out.
- Register has no minimum password length on the server.
- After sign-out a guest sees no tasks, because they stay under the
  account.
- A change the server keeps refusing is parked after five refusals and
  then resent once per app start.
- A sync running during a delete could write rows back.
- The delete sheet can be pulled down while deleting.
- Screens using headerTopSpace sit about 4 dp lower than the mockups
  on the Redmi.
- A purge failure log can include the database host name.
- With more than one server process, each would run its own cleanup
  loop.
- Google sign-in with an email already registered by password is not
  handled.
- The nudge-banner state in auth_providers.dart is unused.
- Not checked on a device: the "Backup failed" and older backup-time
  wordings, and the Google-only Edit profile state.

## Deploy order
- Deploy the backend before any app build from main talks to
  production.
- That deploy runs migrations a7c3e19d5b42, c4d8f2a61b93,
  2d4fcc40c9b9 and 9f1c6b2e4a87.

# Decisions - 2026-12-15

## Day-start check
- The "N tasks have rolled over" notification uses id 2. Ids in use: 0
  is the morning summary, 1 is the day-start alarm, 2 is the
  rolled-over notification, and ids derived from a task start at
  1,000,000, so 2 cannot meet one. Re-arming the alarm cancels id 1, so
  the result needed an id of its own to stay on screen. Superseded on
  2026-12-15, see Morning summary below.
- The count uses Task.isOverdue: a timed task once its due time has
  passed, an all-day task from the day after its due day. A task due
  today at 00:00 is not counted. See Decisions - 2026-12-03, Dashboard.
  Superseded on 2026-12-15, see Morning summary below.
- The check runs for the account signed in when it runs. The
  already-ran-today marker is stored per account as
  last_rollover_date_<userId>. The old global last_rollover_date is
  unused and not migrated, so each account's first check after this
  change runs once more. Superseded on 2026-12-15, see Morning summary
  below.
- Saving Start of my day re-arms the day-start alarm at once. This
  replaces "applies at the next app start" in Decisions - 2026-12-10,
  Pickers. Superseded on 2026-12-15, see Morning summary below.
- Guests get no day-start check and no day-start alarm. Start of my day
  still saves their time. Superseded on 2026-12-15, see Morning summary
  below.
- Checked on the Redmi on 15 Dec 2026, all three passed: a test
  account with one timed task due yesterday and all-day tasks due
  yesterday and today got a "2 tasks have rolled over" notification
  that was still shown a minute later; a new Start of my day time fired
  the day-start notification on time with no restart; after signing out
  and in as a second account, with no restart, that account got its own
  "1 task has rolled over" notification.

## Missed-task alert
- Overdue alerts means one "Task overdue" notification at the due time,
  for a task that is not done, not deleted and has a due time. Pending
  and ongoing tasks both get it.
- All-day tasks never get it.
- A due time already past is skipped; nothing is posted late.
- Completing or deleting a task, or editing it so it no longer
  qualifies, removes its alert, including one already showing.
- Tapping the alert opens the task sheet, as a reminder tap does.
- Guests get alerts on the same terms as reminders. Sign-out and
  account deletion cancel the pending ones.
- Checked on the Redmi on 15 Dec 2026, all six passed: the alert fired
  with the app in the background; a tap opened the task's sheet from
  the background, with the app closed and with it open; completing a
  task removed its alert from the shade; a task done early and an
  all-day task due today got none.

## Morning summary
- One "Good morning" notification arrives at Start of my day, only while
  the Morning summary switch is on. Start of my day is the only time
  kept; the summary no longer has one of its own.
- The counts are worked out for that morning from the tasks as they are
  stored. Overdue follows Task.isOverdue at that moment; today means due
  that day and not overdue by then. Pending and ongoing tasks both
  count.
- A second line, "Waiting a week", names tasks on the one morning they
  reach a week overdue.
- When today and overdue are both zero, that morning gets no
  notification.
- The next 7 mornings are prepared ahead and refreshed on every task
  change, after a sync that changed tasks, at app start and at sign-in.
  No background library is used, so summaries pause after 7 days without
  opening the app.
- Ids are 11 to 24, on a 14-day cycle counted from 1 January 2026.
  Cancelling an id also removes the notification showing under it, so
  this morning's summary must not share its id with any of the next
  seven. Ids by weekday would have shared one.
- Tapping the summary opens the dashboard.
- Guests get it on the same terms as reminders. Sign-out and account
  deletion cancel the pending ones.
- The day-start check, the "N tasks have rolled over" notification, its
  per-account marker and the separate 7-day nudge are removed. Ids 0, 1
  and 2 are only cancelled now, to clear what earlier builds left.
- Settings keeps Start of my day, the Morning summary switch and Overdue
  alerts. The summary's own time and the One-week nudge row are gone.
- Checked on the Redmi on 15 Dec 2026, all nine passed: the Settings
  rows; 7 summaries pending with 7 different ids; arrival on time with
  the app closed, with the right text; a tap from closed and from the
  background opened the dashboard; a summary on screen stayed there
  after an edit and a completion; the switch cleared and restored the
  pending ones; none were pending with every task done, or after
  signing out.

## Notification permission
- The app asks for the notification permission once: the first time a
  user is signed in or a guest and past the sign-in screens. It stores
  notification_permission_asked before the dialog opens, and never asks
  by itself again.
- While notifications are off, Settings shows "Notifications are off" as
  the first Notifications row. While they are on but exact alarms are not
  allowed, it shows "Reminders may arrive late" there instead. With both
  on, neither shows.
- Tapping the first row asks with the system dialog and, if notifications
  are still off, opens the phone's notification page for the app. Tapping
  the second opens the phone's alarm page through the plugin.
- Both states are read again each time the app returns to the foreground.
  When either goes from off to on, all reminders, alerts and summaries
  are rescheduled.
- The notification page is opened by the app's first native code, the
  com.taskara.app/settings channel in MainActivity.kt. It was chosen over
  a new package.
- The task form still asks when a reminder is picked by hand.
- Checked on the Redmi Note 11 (Android 13) on 15 Dec 2026, all nine
  passed: no dialog before sign-in; one dialog on reaching the dashboard;
  none after two restarts; each row showed in its state, opened the right
  phone page and went once its setting was on; everything was
  rescheduled, with exact alarms again; an overdue alert still arrived on
  time.

## Leftover notifications
- Sign-out and account deletion cancel every notification, pending and
  showing: reminders, overdue alerts and morning summaries.
- After every full reschedule, a notification showing on the reminders or
  overdue channel is removed when its id does not belong to one of the
  owner's unfinished tasks with a due date.
- Leftovers are matched by channel and id, because on Android the plugin
  returns no payload for showing notifications.
- Showing morning summaries stay.
- A full reschedule still clears a showing reminder for an unfinished
  task. That is how it already worked and was left as it is.
- Below Android 8 and on iOS no channel is given, so leftovers are not
  removed there.
- Checked on the Redmi on 15 Dec 2026, all five passed: the alert of a
  task finished on another device went after the sync and another task's
  stayed; the alert of a task deleted there went too; a showing summary
  stayed; alarms and an alert survived a phone restart, see Phone restart
  below; signing out cleared everything showing and pending.

## Phone restart
- After a restart, Taskara's alarms come back only once the phone is first
  unlocked, about two minutes later, without the app being opened.
- Checked on the Redmi on 15 Dec 2026: all pending alarms came back with
  their exact times, and an overdue alert due after that arrived on time
  with the app still not opened.

## Release build and battery checks
- Checked on the Redmi Note 11 (Android 13, HyperOS) on 15 Dec 2026 with
  a release build, code shrinking (R8) on, pointed at the local backend.
  All six passed.
- The app starts and signs in.
- An overdue alert, a reminder and the morning summary each arrived on
  time with the app swiped away. Tapping the alert and the reminder opened
  their task's sheet; tapping the summary opened the dashboard.
- After a normal restart and unlock the alarms came back, and an overdue
  alert arrived on time without the app being opened.
- With Android's battery saver on and the phone forced into device idle
  about a minute before, an overdue alert arrived 0.4 seconds late. The
  app was in the background, not swiped away.

## Known issues, not fixed
- The rollover counts pending tasks only. The Dashboard's Overdue card
  also counts ongoing ones, so the two can differ. Fixed; see Morning
  summary above.
- Deleting an account leaves its last_rollover_date_<userId> marker in
  the preferences. Fixed; see Morning summary above: no marker is
  written any more, and one an earlier build stored is never read.
- Signing in re-arms the day-start alarm, which clears a "Good morning"
  notification that is on screen. Fixed; see Morning summary above.
- A task finished or deleted on another device leaves an alert that is
  already showing on this one. Fixed; see Leftover notifications above.
- An alert missed while the phone was off may post late after a reboot.
- Without exact-alarm access an alert can arrive late, or be dropped if
  the app reschedules after the due time and before it arrives.
- Not checked on a device: an all-day task on a future day, and alerts
  with exact-alarm access refused.
- Without exact-alarm access a summary can arrive late, and a refresh
  after its time and before it arrives drops it.
- Tapping the summary while a task sheet is open leaves the sheet on top
  of the dashboard.
- Phones that had the app before may still list an empty "Daily
  Rollover" notification category.
- The notification header showed the name "Taskara" and the Flutter logo
  in the debug build. The logo is fixed; see Decisions - 2026-12-17, App
  name and launcher icon.
- A screen reader may read the Morning summary and Overdue alerts rows
  as one switch.
- The nudge icon in settings_pieces.dart is unused.
- Android closes the app and drops its alarms when exact-alarm access is
  withdrawn, so nothing is scheduled until the app is next opened.
- Existing installs with notifications off are asked once more, since
  earlier builds did not record that they had asked.
- iOS still asks for the notification permission at startup, through the
  plugin.
- The system permission dialog and the phone's notification page call the
  app "Taskara". Its notifications showed the Flutter logo; fixed, see
  Decisions - 2026-12-17, App name and launcher icon.
- A notification for a task finished on another device stays until the
  app next opens or syncs.
- Not checked: an alert that falls due between a restart and the first
  unlock.
- Not checked: HyperOS's own battery mode, which is separate from
  Android's battery saver, and several hours of idle.
- On the Redmi, Taskara's auto-start is off, its battery setting is
  "Battery saver (recommended)" and "Pause app activity if unused" is on.
  The phone says the last one can stop notifications from an unused app.
- The release APK was signed with the debug key.

# Decisions - 2026-12-16

## Events
- An event is a task record with kind "event". The phone and the server
  gained four fields: kind, end_at, is_all_day and location. Drift schema
  5; backend migration 430bf71ed3dd.
- A timed event keeps its start in due_at and its end in end_at. An
  all-day event has is_all_day true, due_at at local midnight of its first
  day and end_at at local midnight of its last day.
- Tasks keep the midnight rule for all day. In Dart the stored flag is
  Task.eventAllDay; Task.isAllDay is the getter both kinds use.
- In a sync update, a field missing from the payload leaves the stored
  value, on the server and on pull. A present null clears end_at and
  location and makes is_all_day false. A null or unknown kind leaves the
  server's stored kind; on pull a null kind reads as "task".
- The app keeps events pending and ignores a status change for one. The
  server does not enforce this.
- Events are never overdue and get no missed-task alert. They keep
  reminders.
- Events are not counted on the dashboard and its hero cards, in the week
  counts, in the morning summary, or on Search's status and category
  tiles.
- The Calendar shows an event on every day it covers. The dashboard's
  Today card lists events covering today, uncounted. Search finds them
  through the Events tile and by typing; a status or priority filter
  leaves them out.
- An event's tile is filled with its category's tint, indigo with no
  category, and has no circle. An ended event fades as a whole, with no
  strike-through.
- Month grid labels and bars for events are drawn like task labels.
  Dashboard and Search rows show the category and the time only, under the
  title.

## Repeating events
- When the latest event of a series has ended, the app creates the next
  one and keeps the ended one. An occurrence under way is taken; missed
  ones are skipped.
- The new event's id is a UUID v5 from the rule and the start in UTC, so
  devices agree. Nothing is created when that id exists, deleted or not.
- Its created and updated times are the moment the one before it ended, so
  an edit on one device is newer than another device's creating it.
- This runs when the user is known, on return to the app, each minute while
  it is open, and after a sync.
- "This and all future events" deletes the event and turns repeat off on
  the series' other rows. An ended event is deleted alone, with no choice.
- Coming events are projected in the Calendar from the series' latest row,
  while it repeats and has not ended. Tapping one opens the real event.
- Checked on the Redmi on 16 Dec 2026, all passed: the next event appeared
  within about a minute and only once, also after a restart; coming days
  showed in Week and Month; a daily all-day event got no second row the
  same day; "This and all future events" stopped the series.

## Known issues, not fixed
- Nothing runs while the app is closed, so a next event and its reminder
  wait for the app to be opened.
- Moving a coming event to an earlier day can skip the day it left.
- Devices in different time zones can derive different ids for the same
  occurrence: when the start falls on another weekday or day of the month
  there (weekly on chosen days, monthly), or when one zone changes its
  clocks. It is likeliest for all-day events, which start at midnight.
- Two devices syncing one series was not tested on devices.
- The Today card shows three rows, so ended events can push later items
  off it.
- REST PATCH /tasks/{id} with is_all_day null fails. The app does not use
  that route.
- Export has no kind, end_at or location, so an event reads as a task. Its
  all_day value is right.
- The Calendar's screen-reader labels count events as tasks.
- The test "titleMatchRanges finds the query whatever its case or the
  title's" fails. It predates this work.

## Deploy order
- The next backend deploy also runs 430bf71ed3dd, after a7c3e19d5b42,
  c4d8f2a61b93, 2d4fcc40c9b9 and 9f1c6b2e4a87.

# Decisions - 2026-12-17

## Home: Up next and the nothing planned state
- The Up next card shows in every home layout when anything is coming:
  the normal, caught-up and "No tasks yet" ones. The nothing planned
  state has none, since nothing is coming then.
- Up next lists the next 3 open tasks and events from tomorrow onwards,
  with no upper limit on how far ahead. An ongoing task stays in Today,
  even when it is due later. Saved rows only: the projected days of a
  repeating task or event are not listed.
- The hero's Upcoming page keeps its own rule, tasks only and the next 3
  calendar days, so it can differ from Up next.
- The caught-up card shows when no task is overdue or left for today,
  unless the nothing planned state applies. It has no button. Its
  wording:
  - Tasks finished today: "You're all caught up", with "Nothing overdue,
    and all N of today's tasks are done." or, for one, "Nothing overdue,
    and the 1 task for today is done." When nothing is coming, "Nothing
    planned ahead." follows.
  - None finished today, something coming: "Nothing due today", with
    "Nothing overdue. Next up is <day>." The day is "tomorrow", a weekday
    such as "Friday" up to six days ahead, or a date such as "24 Dec"
    after that.
  - None finished today, nothing coming: "Nothing due today", with
    "Nothing overdue, and nothing planned ahead."
- The nothing planned state applies when all four hold: the user has a
  task of any status, no task is overdue or left for today, Up next is
  empty, and no event covers today. An ended event still counts as one
  today.
- It shows one hero block with an "Add a task" button, and no carousel,
  caught-up, Overdue, Today or Up next card. The block has two variants:
  - No task finished today: a clear calendar page, "Nothing planned" and
    "Your list is clear and nothing is coming up. What's next?"
  - Tasks finished today: ticked cards, "You're all caught up" and "All N
    of today's tasks are done and nothing is coming up. What's next?" or,
    for one, "Today's task is done and nothing is coming up. What's
    next?"
- Under it, "Done today" lists the tasks finished today. With none
  finished today, "Recently done" lists the last ones finished. Both go
  latest first, show 3 at most and never an event. With no finished task
  there is no card. The arrow opens Search on Done, a row opens its task,
  and the green circle is not a button.
- In dark mode the hero's glow is darker than the mockups on purpose, to
  match "No tasks yet".

## Event tiles
- Event tiles and the event chips in the Calendar's Week view have no
  outline. This changes the events design, at Eword's request. The soft
  fill in the category's colour stays, and sets events apart from tasks.
- The panel around the all-day band in the Day view keeps its own outline.

## App name and launcher icon
- The app is named "Taskara" and uses the fanned cards launcher icon, with
  adaptive and themed layers.
- The icon files are generated with flutter_launcher_icons, a build-time
  dependency only, approved by Eword. adaptive_icon_foreground_inset is 0,
  because the artwork carries its own padding.
- The masters live in app/launcher_icon/ and are not bundled into the app.
- Notifications use the fanned cards outline icon.
