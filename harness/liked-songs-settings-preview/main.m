#import <UIKit/UIKit.h>
#import "Core/SGCore.h"
#import "Settings/SGModPage.h"
#import "Redesigned/Library/Library.h"
#import "Redesigned/Playlist/Playlist.h"

static UIView *part(UIView *root,NSString *identifier){
    if([root.accessibilityIdentifier isEqualToString:identifier])return root;
    for(UIView *child in root.subviews){UIView*v=part(child,identifier);if(v)return v;}
    return nil;
}
static NSArray<UIView*> *all(UIView *root){
    if(!root)return @[];
    NSMutableArray *r=[NSMutableArray arrayWithObject:root];for(UIView *v in root.subviews)[r addObjectsFromArray:all(v)];return r;
}
@interface App:UIResponder<UIApplicationDelegate>
@property(nonatomic,strong)UIWindow *window;
@property(nonatomic,strong)UINavigationController *nav;
@property(nonatomic,strong)SGModPage *page;
@property(nonatomic,strong)NSMutableArray<NSString *> *results;
@property(nonatomic)NSUInteger failures;
@end
@implementation App
- (void)check:(BOOL)ok text:(NSString*)message{if(!ok)self.failures++;[self.results addObject:[NSString stringWithFormat:@"%@ %@",ok?@"PASS":@"FAIL",message]];}
- (UISegmentedControl*)selector{return (UISegmentedControl*)part(self.page.view,@"contextual-screen-selector");}
- (UIView*)card{return part(self.page.view,@"contextual-screen-card");}
- (void)choose:(NSInteger)i{self.selector.selectedSegmentIndex=i;[self.selector sendActionsForControlEvents:UIControlEventValueChanged];[self.page.view layoutIfNeeded];}
- (BOOL)toggle:(NSUInteger)row on:(BOOL)on{
    UITableView *table=self.page.tableView;NSIndexPath *path=[NSIndexPath indexPathForRow:row inSection:1];[table scrollToRowAtIndexPath:path atScrollPosition:UITableViewScrollPositionMiddle animated:NO];[table layoutIfNeeded];
    for(UIView*v in all([table cellForRowAtIndexPath:path]))if([v isKindOfClass:UISwitch.class]){UISwitch*sw=(UISwitch*)v;[sw setOn:on animated:NO];[sw sendActionsForControlEvents:UIControlEventValueChanged];[self.page.view layoutIfNeeded];return YES;}
    return NO;
}
- (NSArray<UIControl*>*)colors{
    UITableView*table=self.page.tableView;NSIndexPath*path=[NSIndexPath indexPathForRow:0 inSection:0];[table scrollToRowAtIndexPath:path atScrollPosition:UITableViewScrollPositionMiddle animated:NO];[table layoutIfNeeded];
    NSMutableArray*cards=[NSMutableArray new];for(UIView*v in all([table cellForRowAtIndexPath:path]))if([NSStringFromClass(v.class) isEqualToString:@"SGPictureCard"])[cards addObject:v];return cards;
}
- (void)after:(double)s block:(dispatch_block_t)b{dispatch_after(dispatch_time(DISPATCH_TIME_NOW,(int64_t)(s*NSEC_PER_SEC)),dispatch_get_main_queue(),b);}
- (void)verify{
    UIView *preview=part(self.page.view,@"contextual-screen-preview");
    [self check:preview.window&&self.selector.numberOfSegments==4 text:@"real dedicated Liked Songs settings page"];
    [self check:self.page.previewStays text:@"pinned preview"];
    [self check:self.selector.hidden&&part(self.card,@"contextual-screen-status").hidden&&preview.bounds.size.height<=180 text:@"single compact card without duplicate selector/status"];
    [preview accessibilityActivate];
    [self check:self.selector.selectedSegmentIndex==1 text:@"accessible card tap cycles the illustrative context"];
    [self choose:0];
    CGFloat y=[preview convertRect:preview.bounds toView:self.window].origin.y;
    CGFloat height=preview.bounds.size.height;
    SGModRow *colors=self.page.settingsSections[0].rows[0];NSArray<UIControl*>*cards=[self colors];
    NSInteger original=colors.segmentIndex();
    [self check:cards.count==7 text:@"all seven existing color cards"];
    for(NSInteger n=0;n<7;n++){
        [cards[n] sendActionsForControlEvents:UIControlEventTouchUpInside];[self.page.view layoutIfNeeded];
        UIView*art=part(self.card,@"Liked Songs colors"),*tint=part(self.card,@"liked-cover-tint");
        [self check:SGInt(SGRKeyLikedColors,0)==n&&self.selector.selectedSegmentIndex==0&&art&&tint text:[NSString stringWithFormat:@"%ld actual color preference follows header and background",(long)n]];
    }
    [cards[original] sendActionsForControlEvents:UIControlEventTouchUpInside];
    [self check:SGInt(SGRKeyLikedColors,0)==original text:@"color restoration"];
    for(NSInteger i=0;i<2;i++){
        NSString*key=i?SGRKeyGlassAddButtons:SGRKeyPlaylistGlassChips;BOOL before=SGHidden(key);
        [self check:[self toggle:i on:!before]&&SGHidden(key)!=before&&self.selector.selectedSegmentIndex==1 text:[NSString stringWithFormat:@"existing glass switch %ld focuses filters",(long)i]];
        UIView*chip=part(self.card,key);[self check:chip&&chip.layer.borderWidth==(!before?1:0) text:@"illustration follows glass style"];
        [self check:[self toggle:i on:before]&&SGHidden(key)==before text:@"glass switch restored"];
    }
    [self check:fabs([preview convertRect:preview.bounds toView:self.window].origin.y-y)<1&&fabs(preview.bounds.size.height-height)<1 text:@"all changes preserve pinned geometry"];
    [self choose:2];[self check:part(self.card,@"liked-track-sample")!=nil text:@"track rows, original example only"];
    [self choose:3];[self check:part(self.card,@"liked-compact-sample")&&part(self.card,@"liked-track-sample") text:@"regular/compact illustration only"];
    [self choose:1];[self check:part(self.card,SGRKeyPlaylistGlassChips)!=nil&&part(self.card,SGRKeyGlassAddButtons)!=nil text:@"filter/Find/Sort context"];
    [self choose:0];[self check:SGInt(SGRKeyLikedColors,0)==original text:@"context selection does not mutate preferences"];
    [self.results addObject:[NSString stringWithFormat:@"%lu/%lu passed",(unsigned long)(self.results.count-self.failures),(unsigned long)self.results.count]];
    [[self.results componentsJoinedByString:@"\n"] writeToFile:[NSTemporaryDirectory() stringByAppendingPathComponent:@"verification.txt"] atomically:YES encoding:NSUTF8StringEncoding error:nil];
}
- (BOOL)application:(UIApplication*)app didFinishLaunchingWithOptions:(NSDictionary*)options{
    self.results=[NSMutableArray new];
    for(NSString*k in NSUserDefaults.standardUserDefaults.dictionaryRepresentation.allKeys.copy)if([k hasPrefix:@"spotifyglass."]&&![k isEqualToString:@"spotifyglass.redesign"]&&![k isEqualToString:@"spotifyglass.redesign.untested"])[NSUserDefaults.standardUserDefaults removeObjectForKey:k];
    SGPrefsChanged();
    self.window=[[UIWindow alloc]initWithFrame:UIScreen.mainScreen.bounds];
    SGModPage *library=(SGModPage*)SGRLibrarySettingsPage();
    SGModRow*entry=nil;for(SGModRow*r in library.settingsSections.firstObject.rows)if([r.title isEqualToString:@"Liked Songs"])entry=r;
    [self check:entry.page!=nil text:@"Library entry exists without removing original settings"];
    self.nav=[[UINavigationController alloc]initWithRootViewController:library];self.window.rootViewController=self.nav;[self.window makeKeyAndVisible];
    self.page=(SGModPage*)entry.page();
    [self after:.8 block: ^{[self.nav pushViewController:self.page animated:NO];}];
    if([NSProcessInfo.processInfo.arguments containsObject:@"demo"]){
        [self after:2 block:^{NSArray<UIControl*>*cards=[self colors];if(cards.count>4)[cards[4] sendActionsForControlEvents:UIControlEventTouchUpInside];}];
        [self after:4 block:^{[self toggle:0 on:YES];}];
        [self after:6 block:^{[self choose:2];}];
        [self after:8 block:^{[self choose:3];}];
    }else [self after:2 block:^{[self verify];}];
    return YES;
}
@end
int main(int argc,char**argv){@autoreleasepool{return UIApplicationMain(argc,argv,nil,NSStringFromClass(App.class));}}
