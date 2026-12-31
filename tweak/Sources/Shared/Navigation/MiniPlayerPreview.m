#import "Core/SGCore.h"
#import "Settings/SGModPage.h"
#import "MiniPlayerPreview.h"

static NSString *const kSampleTitle=@"Starboy", *const kSampleArtist=@"The Weeknd";

// Original vector covers, cached once. No external images or network.
UIImage *SGMiniPreviewArtwork(NSUInteger index) {
    static NSArray<UIImage *> *images;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        NSMutableArray<UIImage *> *covers=[NSMutableArray array];
        NSArray<NSNumber *> *colors=@[@0xBB1D45,@0x157B81,@0x302E39];
        for(NSUInteger i=0;i<colors.count;i++) {
            UIImage *cover=[[[UIGraphicsImageRenderer alloc] initWithSize:CGSizeMake(128,128)] imageWithActions:^(UIGraphicsImageRendererContext *ctx) {
                [SGColorRGB(colors[i].integerValue) setFill]; UIRectFill(CGRectMake(0,0,128,128));
                if(i==0) {
                    // Original graphic: a deep-blue burst over a red night sky.
                    [SGColorRGB(0x101D3F) setFill];
                    UIBezierPath *halo=[UIBezierPath bezierPathWithOvalInRect:CGRectMake(12,26,104,104)]; [halo fill];
                    UIBezierPath *burst=[UIBezierPath bezierPath];
                    [burst moveToPoint:CGPointMake(64,39)];
                    [burst addLineToPoint:CGPointMake(72,73)]; [burst addLineToPoint:CGPointMake(104,81)];
                    [burst addLineToPoint:CGPointMake(72,90)]; [burst addLineToPoint:CGPointMake(64,119)];
                    [burst addLineToPoint:CGPointMake(56,90)]; [burst addLineToPoint:CGPointMake(24,81)];
                    [burst addLineToPoint:CGPointMake(56,73)]; [burst closePath];
                    [SGColorRGB(0x417FED) setFill]; [burst fill];
                    NSMutableParagraphStyle *paragraph=[NSMutableParagraphStyle new]; paragraph.alignment=NSTextAlignmentCenter;
                    [@"STARBOY" drawInRect:CGRectMake(4,4,120,21) withAttributes:@{
                        NSFontAttributeName:[UIFont systemFontOfSize:17 weight:UIFontWeightHeavy],
                        NSForegroundColorAttributeName:SGColorRGB(0xF9D54A), NSParagraphStyleAttributeName:paragraph
                    }];
                    return;
                }
                UIColor *dark=SGColorRGB(i==1?0x13353F:0x111113);
                [dark setFill]; [[UIBezierPath bezierPathWithRoundedRect:CGRectMake(28,26,72,100) cornerRadius:32] fill];
                for(NSUInteger j=0;j<12;j++) {
                    [[UIColor colorWithWhite:1 alpha:.12] setStroke];
                    UIBezierPath *path=[UIBezierPath bezierPath];
                    [path moveToPoint:CGPointMake(0,10+j*10)]; [path addLineToPoint:CGPointMake(128,4+j*10+(j%3)*3)];
                    path.lineWidth=.8; [path stroke];
                }
                [SGColorRGB(i==0?0xF9D54A:0xA6DDE0) setFill]; [[UIBezierPath bezierPathWithOvalInRect:CGRectMake(45,34,38,38)] fill];
                [dark setFill]; [[UIBezierPath bezierPathWithRoundedRect:CGRectMake(40,55,48,53) cornerRadius:19] fill];

            }];
            [covers addObject:cover];
        }
        images=[covers copy];
    });
    return images[index%images.count];
}

// Original illustration and a Starboy sample label. Swiping changes only this demo.
@implementation SGMiniPlayerPreview {
    UIView *_plate, *_tint, *_art, *_progress;
    UIImageView *_artMark, *_play, *_next, *_device, *_like, *_queue;
    UILabel *_track, *_artist;
    SGMiniPlayerPreviewState _state;
    NSUInteger _sample;
}

static UIImageView *mark(NSString *symbol, CGFloat size) {
    UIImageView *view = [[UIImageView alloc] initWithImage:[UIImage systemImageNamed:symbol
        withConfiguration:[UIImageSymbolConfiguration configurationWithPointSize:size weight:UIImageSymbolWeightMedium]]];
    view.tintColor = UIColor.whiteColor;
    view.contentMode = UIViewContentModeScaleAspectFit;
    return view;
}

static UILabel *textLabel(CGFloat size, UIColor *color) {
    UILabel *label = [UILabel new];
    label.font = [UIFont systemFontOfSize:size weight:UIFontWeightMedium];
    label.textColor = color;
    label.lineBreakMode = NSLineBreakByTruncatingTail;
    return label;
}

- (instancetype)initWithFrame:(CGRect)frame {
    if (!(self = [super initWithFrame:frame])) return nil;
    _plate = [UIView new];
    _plate.layer.cornerCurve = kCACornerCurveContinuous;
    _plate.clipsToBounds = YES;
    [self addSubview:_plate];
    _plate.backgroundColor = [UIColor colorWithWhite:0.17 alpha:1];
    _tint = [UIView new];
    _tint.userInteractionEnabled = NO;
    [_plate addSubview:_tint];
    _art = [UIView new];
    _art.accessibilityIdentifier = @"mini-player-preview-artwork";
    _art.layer.cornerCurve = kCACornerCurveContinuous;
    _art.clipsToBounds=YES; _artMark=[UIImageView new]; _artMark.contentMode=UIViewContentModeScaleAspectFill;
    [_art addSubview:_artMark];
    _track = textLabel(13, UIColor.whiteColor);
    _artist = textLabel(11, [UIColor colorWithWhite:1 alpha:0.72]);
    _play = mark(@"play.fill", 19);
    _next = mark(@"forward.end.fill", 19);
    _device = mark(@"hifispeaker", 17);
    _like = mark(@"heart", 18);
    _queue = mark(@"list.number", 15);
    _progress = [UIView new];
    _progress.backgroundColor = [UIColor colorWithWhite:1 alpha:0.65];
    _progress.layer.cornerRadius = 1;
    for (UIView *view in @[_art, _track, _artist, _play, _next, _device, _like, _queue, _progress])
        [_plate addSubview:view];
    for (NSNumber *direction in @[@(UISwipeGestureRecognizerDirectionLeft), @(UISwipeGestureRecognizerDirectionRight)]) {
        UISwipeGestureRecognizer *swipe = [[UISwipeGestureRecognizer alloc] initWithTarget:self action:@selector(swiped:)];
        swipe.direction = direction.unsignedIntegerValue;
        [self addGestureRecognizer:swipe];
    }
    self.isAccessibilityElement = YES;
    self.accessibilityLabel = SGL(@"Mini player preview");
    self.accessibilityHint = SGL(@"Swipe to preview a different track");
    self.accessibilityTraits = UIAccessibilityTraitAdjustable;
    [self showSample];
    return self;
}

- (void)showSample {
    NSArray *colors = @[[UIColor colorWithRed:0.24 green:0.39 blue:0.62 alpha:1],
                        [UIColor colorWithRed:0.47 green:0.29 blue:0.49 alpha:1],
                        [UIColor colorWithRed:0.15 green:0.41 blue:0.37 alpha:1]];
    _art.backgroundColor = colors[_sample]; _artMark.image=SGMiniPreviewArtwork(_sample);
    _track.text = _sample == 0 ? kSampleTitle : [NSString stringWithFormat:@"%@ %lu", SGL(@"Track"), (unsigned long)_sample + 1];
    _artist.text = _sample == 0 ? kSampleArtist : SGL(@"Artist");
    self.accessibilityValue = _state.twoLines ? [NSString stringWithFormat:@"%@, %@", _track.text, _artist.text] : _track.text;
}

- (void)changeSample:(NSInteger)step {
    _sample = (_sample + (step > 0 ? 1 : 2)) % 3;
    if (UIAccessibilityIsReduceMotionEnabled() || !self.window) [self showSample];
    else [UIView transitionWithView:_plate duration:0.18 options:UIViewAnimationOptionTransitionCrossDissolve |
        UIViewAnimationOptionAllowUserInteraction | UIViewAnimationOptionBeginFromCurrentState animations:^{ [self showSample]; } completion:nil];
}

- (void)swiped:(UISwipeGestureRecognizer *)gesture {
    BOOL left = gesture.direction == UISwipeGestureRecognizerDirectionLeft;
    BOOL rtl = self.effectiveUserInterfaceLayoutDirection == UIUserInterfaceLayoutDirectionRightToLeft;
    [self changeSample:left != rtl ? 1 : -1];
}
- (void)accessibilityIncrement { [self changeSample:1]; }
- (void)accessibilityDecrement { [self changeSample:-1]; }

- (void)showState:(SGMiniPlayerPreviewState)state color:(UIColor *)color {
    _state = state;
    self.accessibilityValue = state.twoLines ? [NSString stringWithFormat:@"%@, %@", _track.text, _artist.text] : _track.text;
    _tint.backgroundColor = color;
    [self setNeedsLayout];
}

- (void)layoutSubviews {
    [super layoutSubviews];
    CGFloat width = self.bounds.size.width;
    CGFloat height = MIN(self.bounds.size.height, _state.compact ? 48 : 56);
    _plate.frame = CGRectMake(0, floor((self.bounds.size.height - height) / 2), width, height);
    _plate.layer.cornerRadius = height / 2;
    _tint.frame = _plate.bounds;
    CGFloat art = _state.compact ? 30 : 36;
    _art.frame = CGRectMake(10, (height - art) / 2, art, art);
    _art.layer.cornerRadius = _state.circle ? art / 2 : 6.5;
    _artMark.frame = _art.bounds;
    CGFloat left = CGRectGetMaxX(_art.frame) + 8, right = width - 10;
    // Keep at least a readable sample title; narrower previews omit secondary controls before clipping them.
    CGFloat buttonWidth = width < 220 ? 22 : 28;
    NSArray *buttons = @[_play, _next, _device, _like, _queue];
    BOOL shown[] = {YES, _state.next, _state.device, _state.like, _state.queueBadge};
    for (NSUInteger i = 0; i < buttons.count; i++) {
        UIImageView *button = buttons[i];
        BOOL fits = shown[i] && (i == 0 || right - buttonWidth >= left + 36);
        button.hidden = !fits;
        if (!fits) continue;
        right -= buttonWidth;
        button.frame = CGRectMake(right + 3, (height - 20) / 2, buttonWidth - 6, 20);
    }
    CGFloat textWidth = MAX(0, right - left - 3);
    _track.frame = CGRectMake(left, _state.twoLines ? (height - 31) / 2 : (height - 17) / 2, textWidth, 17);
    _artist.hidden = !_state.twoLines;
    _artist.frame = CGRectMake(left, CGRectGetMaxY(_track.frame), textWidth, 14);
    _progress.hidden = !_state.progress;
    _progress.frame = CGRectMake(24, height - 4, MAX(0, (width - 48) * 0.42), 2);
    if (self.effectiveUserInterfaceLayoutDirection == UIUserInterfaceLayoutDirectionRightToLeft) {
        for (UIView *view in _plate.subviews) {
            if (view.hidden) continue;
            CGRect frame = view.frame;
            frame.origin.x = width - CGRectGetMaxX(frame);
            view.frame = frame;
        }
    }
    _track.textAlignment = _artist.textAlignment = self.effectiveUserInterfaceLayoutDirection == UIUserInterfaceLayoutDirectionRightToLeft ?
        NSTextAlignmentRight : NSTextAlignmentLeft;
}
@end
