Standalone UIKit preview tests using the real native/redesigned Library settings factories.
The cover cache is represented by synthetic swatches in the fixture; no account or media lookup.
Build `./build.sh`; launch `com.vitrine.librarysettingspreviewharness verify` or `native verify`.
Native remote feature flags are not activated by the fixture. The list/grid context is a
preview only, not a setting that changes the host's stored library layout. `demo` is a short video scenario.
Reports: app's `tmp/verification.txt`.
