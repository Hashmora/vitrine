#import <UIKit/UIKit.h>
// A separate settings destination for the existing ambient mix. It shares the
// existing DSP preference keys and never enables the master effects switch.
UIViewController *SGAmbientSettingsPage(void);
NSString *SGAmbientSummary(void);

// Shared menu model, used by Home's existing menu and the player dropdown.
// Injecting a presenter lets the same UIKit actions be checked in isolation.
UIMenu *SGAmbientQuickMenu(void (^openSettings)(void));
UIViewController *SGAmbientQuickController(void);
void SGAmbientPresentQuickControls(void);
