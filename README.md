# evolve

A new Flutter project.

## Getting Started

This project is a starting point for a Flutter application.

A few resources to get you started if this is your first Flutter project:

- [Lab: Write your first Flutter app](https://docs.flutter.dev/get-started/codelab)
- [Cookbook: Useful Flutter samples](https://docs.flutter.dev/cookbook)

For help getting started with Flutter development, view the
[online documentation](https://docs.flutter.dev/), which offers tutorials,
samples, guidance on mobile development, and a full API reference.

## Workout routines

The workout library includes 16 built-in routines. Custom routines can combine
local exercises with the paginated ExerciseDB catalogue, and can be reordered,
edited, and configured per exercise. Custom routines are saved on-device with
SharedPreferences. ExerciseDB IDs are kept separate from local exercise IDs so
live demonstrations and workout records can resolve either source.

## Account data sync

Signed-in users' profile, workout history, weight entries, and routines are
stored in one `UserData` row per Parse user. Each row has an owner pointer and
an ACL that grants access only to that owner. Parse Server maintains the row's
built-in `updatedAt` timestamp. The app keeps a per-user SharedPreferences
cache for offline startup and retries pending uploads when connectivity returns.
Guest data remains local-only.
