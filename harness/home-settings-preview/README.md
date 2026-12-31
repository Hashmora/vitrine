Standalone UIKit preview tests using the real Home settings factories, gradient swatch/choice sources,
and settings framework. Shelf inventory is synthetic; sample artwork uses public official album images only, no feed/account lookup or audio playback.
Build `./build.sh`; launch `com.vitrine.homesettingspreviewharness verify` or `native verify`.
Reports: app's `tmp/verification.txt`. Toggle rows and swatch are actual controls; three menu choices
exercise their source storage/callback (not the displayed pop-up menu). `demo` is a short video scenario.
