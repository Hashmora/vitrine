#import <UIKit/UIKit.h>
#import "Core/SGCore.h"
#import "Settings/SGModPage.h"
#import "Native/Home/Home.h"
#import "Redesigned/Home/Home.h"

static UIView *part(UIView *root, NSString *identifier) {
    if ([root.accessibilityIdentifier isEqualToString:identifier]) return root;
    for (UIView *child in root.subviews) { UIView *v = part(child, identifier); if (v) return v; }
    return nil;
}
static NSArray<UIView *> *allViews(UIView *root) {
    if (!root) return @[];
    NSMutableArray *result = [NSMutableArray arrayWithObject:root];
    for (UIView *child in root.subviews) [result addObjectsFromArray:allViews(child)];
    return result;
}
@interface App : UIResponder <UIApplicationDelegate>
@property (nonatomic, strong) UIWindow *window;
@property (nonatomic, strong) SGModPage *page;
@property (nonatomic, strong) NSMutableArray<NSString *> *results;
@property (nonatomic) NSUInteger failures;
@end
@implementation App
- (void)check:(BOOL)ok text:(NSString *)message {
    if (!ok) self.failures++;
    [self.results addObject:[NSString stringWithFormat:@"%@ %@", ok ? @"PASS" : @"FAIL", message]];
}
- (UISegmentedControl *)selector { return (UISegmentedControl *)part(self.page.view, @"contextual-screen-selector"); }
- (UIView *)card { return part(self.page.view, @"contextual-screen-card"); }
- (void)choose:(NSInteger)index {
    [self selector].selectedSegmentIndex = index; [[self selector] sendActionsForControlEvents:UIControlEventValueChanged]; [self.page.view layoutIfNeeded];
}
- (BOOL)toggle:(SGModRow *)row section:(NSUInteger)section index:(NSUInteger)index on:(BOOL)on {
    NSIndexPath *path = [NSIndexPath indexPathForRow:index inSection:section];
    UITableView *table = self.page.tableView;
    [table scrollToRowAtIndexPath:path atScrollPosition:UITableViewScrollPositionMiddle animated:NO]; [table layoutIfNeeded];
    for (UIView *v in allViews([table cellForRowAtIndexPath:path])) if ([v isKindOfClass:UISwitch.class]) {
        UISwitch *control = (UISwitch *)v; [control setOn:on animated:NO]; [control sendActionsForControlEvents:UIControlEventValueChanged];
        [self.page.view layoutIfNeeded]; return YES;
    }
    return NO;
}
- (void)finish {
    NSString *report = [NSString stringWithFormat:@"%lu checks, %lu failures\n%@\n", (unsigned long)self.results.count,
        (unsigned long)self.failures, [self.results componentsJoinedByString:@"\n"]];
    [report writeToFile:[NSTemporaryDirectory() stringByAppendingPathComponent:@"verification.txt"] atomically:YES encoding:NSUTF8StringEncoding error:nil];
    NSLog(@"%@", report);
}
- (void)verify:(BOOL)native {
    UIView *preview = part(self.page.view, @"contextual-screen-preview");
    [self check:preview.window && [self selector].numberOfSegments == (native ? 2 : 3) text:@"real Home settings factory has the expected contexts"];
    CGFloat h = self.page.tableView.tableHeaderView.bounds.size.height;
    CGFloat origin = [preview convertRect:preview.bounds toView:self.window].origin.y;
    [self check:self.page.previewStays text:@"preview fits pinned layout on phone"];
    for (NSUInteger i = 0; i < self.page.settingsSections.count; i++) {
        NSArray<SGModRow *> *rows = self.page.settingsSections[i].rows;
        for (NSUInteger j = 0; j < rows.count; j++) {
            SGModRow *row = rows[j];
            if (row.flag || !row.key || row.menuKey || row.menu || row.setSegmentIndex) continue;
            BOOL before = SGFlag(row.key, row.defaultOn) != row.inverted;
            BOOL ok = [self toggle:row section:i index:j on:!before];
            BOOL actual = SGFlag(row.key, row.defaultOn) != row.inverted;
            NSInteger index = i;
            UILabel *status = (UILabel *)part([self card], @"contextual-screen-status");
            BOOL value = [status.text containsString:row.title] && [status.text hasSuffix:actual ? @"On" : @"Off"];
            [self check:ok && actual != before && [self selector].selectedSegmentIndex == index && value text:[NSString stringWithFormat:@"%@: setting and focused context", row.title]];
            if ((native && i == 1) || (!native && i == 2))
                [self check:(part([self card], row.key) != nil) == actual text:[NSString stringWithFormat:@"%@: visible sample follows preference", row.title]];
            BOOL restored = [self toggle:row section:i index:j on:before];
            [self check:restored && (SGFlag(row.key, row.defaultOn) != row.inverted) == before text:[NSString stringWithFormat:@"%@: restored", row.title]];
        }
    }
    if (native) {
        SGModRow *color = self.page.settingsSections[0].rows[1];
        NSIndexPath *path = [NSIndexPath indexPathForRow:1 inSection:0];
        [self.page.tableView scrollToRowAtIndexPath:path atScrollPosition:UITableViewScrollPositionMiddle animated:NO]; [self.page.tableView layoutIfNeeded];
        for (UIView *v in allViews([self.page.tableView cellForRowAtIndexPath:path])) if ([v isKindOfClass:UIButton.class] && [v.accessibilityLabel isEqualToString:@"Blue"]) {
            [(UIButton *)v sendActionsForControlEvents:UIControlEventTouchUpInside]; break;
        }
        UILabel *status=(UILabel *)part([self card],@"contextual-screen-status");
        [self check:SGHomeChoiceValue(SGHomeChoiceTint)==2 && [status.text containsString:color.title] && [self selector].selectedSegmentIndex==0 text:@"actual gradient swatch stores tint and focuses preview"];
        for (NSUInteger j=2;j<=3;j++) {
            SGModRow *row=self.page.settingsSections[0].rows[j];
            NSInteger original=SGInt(row.menuKey,row.menuFallback);
            // The real menu stores this key then calls chosen; exercise that same callback.
            NSInteger chosen=original==0?1:0; SGSetInt(row.menuKey,chosen); row.chosen(chosen);
            UILabel *label=(UILabel *)part([self card],@"contextual-screen-status");
            [self check:SGInt(row.menuKey,row.menuFallback)==chosen && [label.text containsString:row.title] text:[NSString stringWithFormat:@"%@: menu storage and preview callback",row.title]];
            SGSetInt(row.menuKey,original); row.chosen(original);
        }
    } else {
        SGModRow *from=self.page.settingsSections[0].rows[3]; from.chosen(2);
        UILabel *status=(UILabel *)part([self card],@"contextual-screen-status");
        [self check:[SGRHomeTopPicksFrom() isEqualToString:@"Sol"] && [status.text containsString:@"Sol"] && [self selector].selectedSegmentIndex==0 text:@"shelf selection's actual chosen callback updates saved source"];
        from.chosen(0);
    }
    [self check:fabs(self.page.tableView.tableHeaderView.bounds.size.height - h) < 1 text:@"all changes preserve header height"];
    [self check:fabs([preview convertRect:preview.bounds toView:self.window].origin.y - origin) < 1 text:@"preview stays pinned while scrolling across all sections"];
    CGFloat offset = self.page.tableView.contentOffset.y;
    [self choose:0]; [self check:fabs(self.page.tableView.contentOffset.y - offset) < 1 text:@"manual context selection does not jump the table"];
    [self.page.tableView setContentOffset:CGPointMake(0, -self.page.tableView.adjustedContentInset.top) animated:NO];
    [self choose:0]; [self.page.view layoutIfNeeded];
    [self finish];
}
- (BOOL)application:(UIApplication *)application didFinishLaunchingWithOptions:(NSDictionary *)options {
    BOOL native = [NSProcessInfo.processInfo.arguments containsObject:@"native"];
    self.results = [NSMutableArray array];
    // This is the harness's own preferences domain, not the host application's.
    for (NSString *key in [NSUserDefaults.standardUserDefaults.dictionaryRepresentation.allKeys copy])
        if ([key hasPrefix:@"spotifyglass."]) [NSUserDefaults.standardUserDefaults removeObjectForKey:key];
    SGPrefsChanged();
    self.window = [[UIWindow alloc] initWithFrame:UIScreen.mainScreen.bounds];
    self.window.overrideUserInterfaceStyle = UIUserInterfaceStyleDark;
    self.page = (SGModPage *)(native ? SGHomeSettingsPage() : SGRHomeSettingsPage());
    self.window.rootViewController = [[UINavigationController alloc] initWithRootViewController:self.page];
    [self.window makeKeyAndVisible];
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, 1500 * NSEC_PER_MSEC), dispatch_get_main_queue(), ^{
        if ([NSProcessInfo.processInfo.arguments containsObject:@"demo"]) {
            [self choose:0];
            dispatch_after(dispatch_time(DISPATCH_TIME_NOW, 2 * NSEC_PER_SEC), dispatch_get_main_queue(), ^{ [self toggle:self.page.settingsSections[0].rows[2] section:0 index:2 on:NO]; });
            dispatch_after(dispatch_time(DISPATCH_TIME_NOW, 4 * NSEC_PER_SEC), dispatch_get_main_queue(), ^{ [self toggle:self.page.settingsSections[0].rows[2] section:0 index:2 on:YES]; });
            dispatch_after(dispatch_time(DISPATCH_TIME_NOW, 6 * NSEC_PER_SEC), dispatch_get_main_queue(), ^{ [self toggle:self.page.settingsSections[0].rows[1] section:0 index:1 on:YES]; });
            dispatch_after(dispatch_time(DISPATCH_TIME_NOW, 8 * NSEC_PER_SEC), dispatch_get_main_queue(), ^{ [self toggle:self.page.settingsSections[2].rows[0] section:2 index:0 on:NO]; });
        } else if ([NSProcessInfo.processInfo.arguments containsObject:@"verify"]) [self verify:native];
        else if ([NSProcessInfo.processInfo.arguments containsObject:@"tracks"]) [self choose:1];
        else if ([NSProcessInfo.processInfo.arguments containsObject:@"related"]) [self choose:native ? 1 : 2];
    });
    return YES;
}
@end
int main(int argc, char **argv) {
    @autoreleasepool { return UIApplicationMain(argc, argv, nil, NSStringFromClass(App.class)); }
}
