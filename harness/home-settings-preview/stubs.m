#import "Core/SGCore.h"
#import "Settings/SGModPage.h"
#import "Redesigned/Home/Home.h"
NSString *const SGMotionChangedNotification = @"harness-motion-change";
NSArray<SGModSection *> *SGKnownFlags(NSArray<SGModSection *> *sections) { return sections; }
// Fixed synthetic shelf inventory; production settings factory and swatches are real.
NSArray<NSString *> *SGRHomeShelvesSeen(void) { return @[@"Dawn",@"Sol",@"Nova",@"Evening",@"Morning",@"Noon",@"Midnight",@"Rain"]; }
NSString *SGRHomeShelfHideKey(NSString *identity) { return [SGRKeyHomeShelfHidePrefix stringByAppendingString:identity]; }
NSString *SGRHomeTopPicksFrom(void) { return [NSUserDefaults.standardUserDefaults stringForKey:SGRKeyHomeTopPicksFrom]; }
SGModRow *SGRHomeTopPicksRow(void) { return SGWithSymbol(SGSwitchRow(@"Top picks", @"Home's first shelf above the shortcuts, as large cards in their covers' colors", SGRKeyHomeTopPicks), @"rectangle.stack"); }
