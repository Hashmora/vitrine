Standalone UIKit preview tests using the real Home settings factories, gradient swatch/choice sources,
and settings framework. Shelf inventory and sample artwork are synthetic, no feed/account lookup.
Build `./build.sh`; launch `com.vitrine.homesettingspreviewharness verify` or `native verify`.
Reports: app's `tmp/verification.txt`. Toggle rows and swatch are actual controls; three menu choices
exercise their source storage/callback (not the displayed pop-up menu). `demo` is a short video scenario.
