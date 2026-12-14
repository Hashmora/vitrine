#import "Core/SGCore.h"
#import "SGRSearchDock.h"
#import "Redesigned/Navbar/Navbar.h"

%ctor {
    if (!SGRedesignedUI()) return;
    if (!SGHidden(SGRKeyBottomSearch)) return;
    SGRSearchDockInstall();
}
