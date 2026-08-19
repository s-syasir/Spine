# Spine

A personal, local-first, open-source book reading/tracking app - same
architecture as [`Fork`](../Fork): a local SQLite database on the phone is
the real data, mirrored (lossily) into a Joplin note via a small backend
service ([`spine-backend`](../../Web%20Dev/Spine-backend), private repo).

## Status

Scaffold only - `flutter create` skeleton, package id `com.yasir.spine`.
Nothing built yet. Next steps, in order:

1. Decide the Joplin note format (which note is the source list - "Books
   to Read" - and what fields/headings it uses for status, author, etc.)
2. Design the local schema (status: want-to-read/reading/finished, rating,
   author, notes, maybe pages/progress)
3. Build `spine-backend`'s note parsing/sync, mirroring `Fork-backend`'s
   `placeNote.ts` pattern
4. Build the Flutter app's data layer + UI, mirroring `Fork`'s structure

## Build

```bash
flutter run
# or
flutter build apk --release
adb install -r build/app/outputs/flutter-apk/app-release.apk
```

Note: this repo's canonical copy lives on an NTFS `noexec` mount, which
breaks `flutter build`'s Gradle step. Build from a copy on a normal
filesystem (e.g. `~/Spine`) instead - same workaround `Fork` uses.
