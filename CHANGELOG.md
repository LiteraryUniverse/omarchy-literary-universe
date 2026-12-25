# Changelog

## 0.2.0

Tested on Omarchy 4.6.3. The shelf, avatar, diary week and streak, and notification and blog pictures appear once Literary Universe itself is updated to a version after 1.4.3. Until then the panel shows the latest cover, two diary days and placeholders.

- Two-column dashboard with pictures: the cover of your latest work over a blurred copy of itself, a shelf with your next four works, your avatar, notification pictures and the blog banner. A narrow screen gets one column. A work without a cover gets a book cover with its title.
- The diary shows the last seven days and your streak. Every day opens its entry.
- Works and notifications say how long ago they changed, in your language.
- Covers up to 5 MB and 6144 px tall now show. That is what LU accepts; the old limits of 2 MB and 4096 px hid larger ones.
- Pictures load beside your actions, so a slow one never holds up a note or a task.
- Every action now looks like one: outlined buttons, an accent fill on the next step, accent "View" links and whole rows that open notifications and the blog article.
- Tasks have a checkbox, a localized due date that turns red when overdue, and Enter adds one. Five tasks show at first, with a button for the rest.
- Buttons work while the panel refreshes, show the result at once and never send the same action twice. An action started right after another is no longer lost. Ctrl+Enter saves a note even while a draft is being stored, and Tab leaves the note box.
- Notes survive a lost connection, a rate limit and an account switch: one that could not be sent stays as a draft of the person who wrote it.
- Panels on several monitors no longer send an older version of a note, send a note twice, or replace what was written on another monitor when a failed note is sent again.
- Refreshing spins the refresh icon instead of pushing the panel down. Opening a page closes the panel.
- The note box starts at two lines and grows with the note.
- The snooze button says what it does and appears only while a desktop diary reminder can come.
- The bar logo keeps the bar color while the panel is open instead of the alert color.

## 0.1.0

First public release, for Omarchy 4 Quattro (tested on 4.5.0).

- Bar widget with a scrolling scratchpad view and capture, diary, personal tasks, continue writing, the latest three notifications and the latest LU blog article.
- OAuth login in the browser with separate permissions; tokens stay in the OS keyring.
- Optional desktop banners for diary reminders, messages and releases. Banners carry a fixed label, never notification text.
- Covers are downloaded by the helper with size and dimension limits and shown from a private local copy.
- 50 Omarchy languages.
