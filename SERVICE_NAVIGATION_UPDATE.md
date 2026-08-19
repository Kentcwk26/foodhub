# FoodHub Service Navigation Update

This update moves Reservations and Takeaway out of the main drawer and makes them sub-features of the Tables service area.

## Changes

- Drawer > Service now contains only Tables and Kitchen.
- Tables, Reservations, and Takeaway are grouped behind a shared segmented service switcher.
- The switcher is visible at the top of all three service screens.
- Navigating to Reservations or Takeaway keeps Tables highlighted in the drawer, because they now belong to the Tables service hub.
- Existing routes remain unchanged (`/tables`, `/reservations`, `/takeaway`), so bookmarks and internal navigation continue to work.

## Files changed

- `lib/features/staff/staff_shell.dart`
- `lib/features/staff/tables_screen.dart`
- `lib/features/staff/reservations_screen.dart`
- `lib/features/staff/takeaway_screen.dart`
- Added `lib/features/staff/service_section_switcher.dart`
