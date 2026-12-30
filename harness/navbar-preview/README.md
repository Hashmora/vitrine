# Navbar and mini-player preview
Build with `./build.sh` and install the standalone harness on an arm64 iOS simulator. It uses the actual preview container, sample renderer, redesigned preference reader, and native settings page. The expanded tab bar is represented by a stock UIKit fixture; no commercial host or playback is required.

The harness exercises expanded/minimized selection, stable header height, split spacing, compact/card artwork state, progress and buttons, disabled minimize, narrow and RTL layout, sample-track cycling, and native settings-cell rendering. The compact-phone default is supplied by the harness. Results are saved in the harness's temporary directory as `verification.txt`. The controls below the sample are for manual review.
