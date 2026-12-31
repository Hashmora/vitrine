#import "Settings/SGModPage.h"

// A lightweight, inert settings preview. The feature supplies its original
// representative drawing. This class only follows existing local settings
// rows and the existing SGModPage pinned-header behavior.
typedef UIView *(^SGScreenPreviewDrawing)(NSInteger context, NSArray<SGModRow *> *rows);
UIViewController *SGScreenPreviewPage(NSString *title, NSString *intro, NSArray<SGModSection *> *sections,
    NSString *footer, NSArray<NSString *> *contexts, NSArray<NSNumber *> *sectionContexts, SGScreenPreviewDrawing drawing);
UIViewController *SGScreenPreviewCompactPage(NSString *title, NSString *intro, NSArray<SGModSection *> *sections,
    NSString *footer, NSArray<NSString *> *contexts, NSArray<NSNumber *> *sectionContexts, CGFloat height, SGScreenPreviewDrawing drawing);
UIView *SGPreviewRealArt(CGFloat side, NSString *url);
UIView *SGPreviewLibraryCover(NSUInteger index,CGFloat side);
UIView *SGPreviewLibraryRow(NSUInteger index,BOOL compact,BOOL pinned);
UIView *SGPreviewLibraryFilters(BOOL albums);
UIView *SGPreviewLibraryGrid(BOOL small);



// Convenience for independent original preview scenes. These do not read
// account state, start playback, fetch content or change a preference.
BOOL SGPreviewShown(NSArray<SGModRow *> *rows, NSString *key, BOOL fallback);
UILabel *SGPreviewLabel(NSString *value, CGFloat size, UIFontWeight weight, UIColor *color);
UIImageView *SGPreviewIcon(NSString *symbol, UIColor *color, CGFloat side);
UIStackView *SGPreviewStack(NSArray<UIView *> *views, UILayoutConstraintAxis axis, CGFloat spacing);
UIView *SGPreviewArt(CGFloat side, NSInteger variant, NSString *symbol);
UIView *SGPreviewTile(NSString *title, NSString *symbol, NSString *identifier);
void SGPreviewHeight(UIView *view, CGFloat height);
void SGPreviewWidth(UIView *view, CGFloat width);
UIColor *SGPreviewSecondary(void);
UIColor *SGPreviewSurface(void);
