#import <UIKit/UIKit.h>

// Fixed, public artwork URLs from Apple's album metadata. These previews request
// images only, never audio, account metadata, or a user's listening history.
// A single request per artwork URL is shared across recreated preview views.
static NSString *const SGPreviewStarboyArtwork = @"https://is1-ssl.mzstatic.com/image/thumb/Music115/v4/b5/92/bb/b592bb72-52e3-e756-9b26-9f56d08f47ab/16UMGIM67864.rgb.jpg/600x600bb.jpg";
static NSString *const SGPreviewAfterHoursArtwork = @"https://is1-ssl.mzstatic.com/image/thumb/Music125/v4/2b/b9/fe/2bb9fef5-d7f3-8345-25a9-db0e79fde4e4/20UMGIM11048.rgb.jpg/300x300bb.jpg";
static NSString *const SGPreviewBeautyArtwork = @"https://is1-ssl.mzstatic.com/image/thumb/Music124/v4/30/05/1e/30051e57-a63a-3acc-4b30-42568293f5f7/15UMGIM36514.rgb.jpg/300x300bb.jpg";
static NSString *const SGPreviewDuaArtwork=@"https://is1-ssl.mzstatic.com/image/thumb/AMCArtistImages122/v4/fc/05/ea/fc05eaef-da77-d1a1-cccd-058d2668beaf/1fbd4b36-578b-4bad-be97-d4910f004da8_ami-identity-6a4cdfcea5ca482d082ae1239048d924-2024-03-13T19-39-37.988Z_cropped.png/300x300bb.jpg";
static NSString *const SGPreviewBratArtwork=@"https://is1-ssl.mzstatic.com/image/thumb/Music221/v4/88/4e/63/884e6321-ad41-aab1-f6f0-20efcafcfd55/075679666130.jpg/300x300bb.jpg";
typedef void (^SGPreviewArtworkCompletion)(UIImage *image);

static inline NSMutableDictionary<NSString *, id> *SGPreviewArtworkCache(void) {
    static NSMutableDictionary<NSString *, id> *cache;
    static dispatch_once_t once;
    dispatch_once(&once, ^{ cache = [NSMutableDictionary dictionary]; });
    return cache;
}
static inline UIImage *SGPreviewCachedArtwork(NSString *url) {
    id cached = SGPreviewArtworkCache()[url];
    return [cached isKindOfClass:UIImage.class] ? cached : nil;
}
static inline void SGPreviewLoadArtwork(NSString *url, SGPreviewArtworkCompletion completion) {
    // UIKit preview construction and completion callbacks run on the main queue.
    if (!NSThread.isMainThread) {
        dispatch_async(dispatch_get_main_queue(), ^{ SGPreviewLoadArtwork(url,completion); }); return;
    }
    NSMutableDictionary *cache = SGPreviewArtworkCache();
    id cached = cache[url];
    if ([cached isKindOfClass:UIImage.class]) { completion(cached); return; }
    if (cached == NSNull.null) { completion(nil); return; }
    if ([cached isKindOfClass:NSMutableArray.class]) { [cached addObject:[completion copy]]; return; }
    cache[url] = [NSMutableArray arrayWithObject:[completion copy]];
    NSMutableURLRequest *request = [NSMutableURLRequest requestWithURL:[NSURL URLWithString:url]
        cachePolicy:NSURLRequestUseProtocolCachePolicy timeoutInterval:12];
    [[NSURLSession.sharedSession dataTaskWithRequest:request completionHandler:^(NSData *data, NSURLResponse *response, NSError *error) {
        NSHTTPURLResponse *http = [response isKindOfClass:NSHTTPURLResponse.class] ? (NSHTTPURLResponse *)response : nil;
        BOOL valid = !error && http.statusCode == 200 && data.length > 0 && data.length <= 2*1024*1024;
        UIImage *image = valid ? [UIImage imageWithData:data] : nil;
        dispatch_async(dispatch_get_main_queue(), ^{
            NSArray *callbacks = [cache[url] copy];
            cache[url] = image ?: NSNull.null;
            for (SGPreviewArtworkCompletion callback in callbacks) callback(image);
        });
    }] resume];
}
