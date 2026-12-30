#import "Core/SGCore.h"
#import "Settings/SGModPage.h"
#import "Settings/SGPageStyle.h"
#import "Shared/Navigation/MiniPlayerPreview.h"
#import "NowPlayingBar.h"

static SGMiniPlayerPreviewState nativePreviewState(void) {
    id like = SGFlagOverride(@"ios-feature-nowplayingbar.add_button");
    // Unset means Spotify decides. Show a representative default, not a claim about a live experiment.
    return (SGMiniPlayerPreviewState){
        .device = !SGHidden(SGHideBarConnect),
        .like = !like || [like boolValue],
        .twoLines = [SGFlagOverride(@"ios-feature-nowplayingbar.two_lines_information_unit") boolValue],
        .queueBadge = [SGFlagOverride(@"ios-feature-nowplayingbar.queue_badge") boolValue],
    };
}

UIViewController *SGNowPlayingBarSettingsPage(void) {
    SGModRow *previewRow = [SGModRow new];
    previewRow.title = @"Mini player preview";
    previewRow.cell = ^UITableViewCell *(UITableView *table) {
        UITableViewCell *cell = SGDequeueCell(table, @"nativeMiniPlayerPreview");
        cell.selectionStyle = UITableViewCellSelectionStyleNone;
        SGMiniPlayerPreview *preview = [cell.contentView viewWithTag:701] ? (SGMiniPlayerPreview *)[cell.contentView viewWithTag:701] : nil;
        if (!preview) {
            preview = [SGMiniPlayerPreview new];
            preview.tag = 701;
            preview.translatesAutoresizingMaskIntoConstraints = NO;
            [cell.contentView addSubview:preview];
            [NSLayoutConstraint activateConstraints:@[
                [preview.leadingAnchor constraintEqualToAnchor:cell.contentView.layoutMarginsGuide.leadingAnchor],
                [preview.trailingAnchor constraintEqualToAnchor:cell.contentView.layoutMarginsGuide.trailingAnchor],
                [preview.topAnchor constraintEqualToAnchor:cell.contentView.topAnchor constant:8],
                [preview.bottomAnchor constraintEqualToAnchor:cell.contentView.bottomAnchor constant:-8],
                [preview.heightAnchor constraintEqualToConstant:62],
            ]];
        }
        [preview showState:nativePreviewState() color:nil];
        return cell;
    };
    NSArray<SGModSection *> *sections = @[
        SGSection(@"Mini player preview", @[previewRow]),
        SGSection(nil, @[
            SGFormerly(SGShownRow(@"Device button", nil, SGHideBarConnect), @"Hide the device button"),
            SGFormerly(SGShownFlagRow(@"Like button", @"ios-feature-nowplayingbar.add_button"), @"Save button"),
        ]),
        SGNotedSection(@"Spotify's own", @[
            SGFlagRow(@"Two lines of track info", @"ios-feature-nowplayingbar.two_lines_information_unit"),
            SGFlagRow(@"Queue badge", @"ios-feature-nowplayingbar.queue_badge"),
            SGFlagRow(@"Hold and drag to resize", @"ios-feature-nowplayingbar.hold_and_drag_to_resize"),
            SGFlagRow(@"Video in the mini player", @"ios-feature-nowplaying.video_in_miniplayer"),
            SGFlagRow(@"Bar to cover art animation", @"ios-feature-nowplaying.bartocoverart_animation_enabled"),
            SGFlagRow(@"Mini player transition animations", @"ios-feature-nowplaying.miniplayer_transition_animations"),
        ], @"On forces this feature on. Off lets Spotify decide."),
    ];
    // These callbacks ask SGModPage to reload its preview cell after a preference is stored.
    for (SGModSection *section in sections) for (SGModRow *row in section.rows)
        if (row.key) row.changed = ^(BOOL on) {};
    return [[SGModPage alloc] initWithTitle:@"Mini player" intro:SGRestartNote sections:sections footer:nil];
}
