# Staff table/order UI update

This source snapshot updates the staff table workflow requested on 2026-08-19.

- Table details now use a back arrow to return to `/tables`.
- The ShellRoute drawer button is hidden on table-detail pages so it does not overlap the back arrow.
- Active QR sessions show the QR code plus a **Copy link** button; the raw customer URL is no longer displayed.
- Staff dine-in ordering is now a full-screen responsive menu/order builder instead of an AlertDialog.
  - search
  - category chips
  - responsive menu cards
  - item images/placeholders
  - quantity controls
  - modifiers
  - kitchen notes
  - desktop current-order panel
  - mobile sticky create-order bar
  - back arrow to return to the table
- Takeaway order creation reuses the same full-screen builder.
- Table detail order history now hides paid and voided orders. Those historical records remain in Firestore and continue to be available to Transactions/Reports.
- The Add Order action is disabled until the table has an active QR/table session, matching the existing repository requirement.

The environment used to prepare this ZIP does not contain Flutter/Dart executables, so the changes were structurally checked but not compiled with `flutter analyze` here.
