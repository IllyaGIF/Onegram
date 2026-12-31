#import "OGMusicBrowserController.h"
#import "../OnegramPlatform/OGPlatformText.h"
#import "OGRuTracker.h"
#import "OGMusicCollection.h"
#import "OGMusicMiniPlayer.h"
#import "TGMusicPlayer.h"
#import "TGMessageContextMenu.h"
#import "TGMusicPlayerController.h"
#import "TGMusicPlayerItemSignals.h"
#import "TGOnegramDownloads.h"
#import "TGCustomActionSheet.h"
#import "TGTelegraph.h"
#import "TGPresentation.h"
#import "TGPresentationImages.h"
#import "TGPresentationAssets.h"
#import "TGFlatControls.h"
#import "TGGlossyMessagesStyle.h"
#import "TGMaterialDesign.h"
#import "TGMaterialNavigationBarDecorator.h"
#import "../OnegramPlatform/OGPlatformMaterial.h"
#import "../OnegramUI/Material/OGMaterialGlyphs.h"
#import "../OnegramUI/Material/OGMaterialNavigationButton.h"
#import "../submodules/LegacyComponents/LegacyComponents/LegacyComponents.h"
#import <QuartzCore/QuartzCore.h>

#if ONEGRAM_MATERIAL
#import "TGMainTabsController.h"
#import "TGMaterialMusicPlayerMiniView.h"
#import "TGMaterialColors.h"
#endif

typedef enum {
    OGMusicHome,
    OGMusicSearch,
    OGMusicArtist,
    OGMusicSongs,
    OGMusicAlbums,
    OGMusicRelease,
    OGMusicLibrary,
    OGMusicSaved,
    OGMusicLiked,
    OGMusicHistory
} OGMusicScreen;

typedef enum {
    OGMusicGlyphMore,
    OGMusicGlyphLike,
    OGMusicGlyphLiked,
    OGMusicGlyphDownloads,
    OGMusicGlyphHistory,
    OGMusicGlyphSearch
} OGMusicGlyphKind;

typedef enum {
    OGMusicIconSaved,
    OGMusicIconPlay,
    OGMusicIconPause
} OGMusicIconKind;

enum {
    OGMusicArtistsSection,
    OGMusicSongsSection,
    OGMusicAlbumsSection,
    OGMusicSourcesSection,
    OGMusicResultSections
};

enum {
    OGMusicLibraryAlbumsSection,
    OGMusicLibraryTracksSection
};

enum {
    OGMusicHomeShortcutsSection,
    OGMusicHomeRecentSection,
    OGMusicHomeLikedSection,
    OGMusicHomeAlbumsSection,
    OGMusicHomeHistorySection,
    OGMusicHomeSections
};

typedef enum {
    OGMusicSortRecent,
    OGMusicSortTitle,
    OGMusicSortArtist
} OGMusicSort;

static const CGFloat OGMusicTrackRowHeight = 60;
static const CGFloat OGMusicSectionHeaderHeight = 36;
static const CGFloat OGMusicArtSide = 44;
static const CGFloat OGMusicCardSide = 132;
static const CGFloat OGMusicCardSpacing = 12;
static const CGFloat OGMusicCarouselHeight = 196;
static const CGFloat OGMusicShortcutsHeight = 84;
static const CGFloat OGMusicShortcutIconSide = 24;
static const CGFloat OGMusicListRowHeight = 44;
static const CGFloat OGMusicListButtonHeight = 30;
static const CGFloat OGMusicSearchBarHeight = 44;
static const CGFloat OGMusicSearchIconSide = 22;
static const CGFloat OGMusicSaveIconSide = 24;
static const CGFloat OGMusicStatusIconSide = 18;
static const CGFloat OGMusicAlbumSaveIconSide = 32;
static const CGFloat OGMusicPlayIconSide = 56;
static const CGFloat OGMusicThumbnailSide = 144;
static const CGFloat OGMusicCoverSide = 640;
static const NSUInteger OGMusicTopSongs = 5;
static const NSUInteger OGMusicTopAlbums = 4;
static const NSUInteger OGMusicHomeTracks = 5;
static const NSUInteger OGMusicCollectionPrefetch = 3;
static const CGFloat OGMusicAlbumRowHeight = 80;
static const CGFloat OGMusicAlbumArtSide = 60;
static const NSTimeInterval OGMusicSearchRefreshDelay = 3.0;
static const NSUInteger OGMusicSearchRefreshLimit = 3;
static const NSTimeInterval OGMusicTypingDelay = 0.45;
static const CGFloat OGMusicMaterialCompactScreenHeight = 568;
static const CGFloat OGMusicMaterialCardGap = 3;
static const CGFloat OGMusicMaterialHeaderHeight = 48;
static const CGFloat OGMusicMaterialShortcutsHeight = 68;
static const CGFloat OGMusicMaterialButtonSide = 56;
static const CGFloat OGMusicMaterialButtonRadius = 20;
static NSString *const OGMusicLibrarySortKey = @"OnegramMusicLibrarySort";

static void OGMusicStyleListLabels(NSArray *labels)
{
    if (![TGPresentation glossyMessagesStyle]) return;
    for (UILabel *label in labels) label.highlightedTextColor = [UIColor whiteColor];
}

static void OGMusicStyleListButton(UIButton *button)
{
    button.backgroundColor = nil;
    button.layer.cornerRadius = 0;
    button.titleLabel.font = [TGGlossyMessagesStyle navigationButtonFont];
    button.titleLabel.shadowOffset = CGSizeMake(0, -1);
    [button setTitleColor:[TGGlossyMessagesStyle navigationTextColor] forState:UIControlStateNormal];
    [button setTitleColor:[TGGlossyMessagesStyle navigationTextColor] forState:UIControlStateHighlighted];
    [button setTitleShadowColor:[TGGlossyMessagesStyle navigationShadowColor] forState:UIControlStateNormal];
    [button setBackgroundImage:[TGGlossyMessagesStyle navigationButtonImageBack:false highlighted:false landscape:false] forState:UIControlStateNormal];
    [button setBackgroundImage:[TGGlossyMessagesStyle navigationButtonImageBack:false highlighted:true landscape:false] forState:UIControlStateHighlighted];
}

static bool OGMusicMaterial(void)
{
    return [TGPresentation materialStyle];
}

static bool OGMusicMaterialCompact(void)
{
    CGSize size = TGScreenSize();
    return MAX(size.width, size.height) <= OGMusicMaterialCompactScreenHeight;
}

static CGFloat OGMusicMaterialInset(void)
{
    return OGMusicMaterialCompact() ? 8 : 12;
}

static CGFloat OGMusicMaterialHeroHeight(void)
{
    return OGMusicMaterialCompact() ? 118 : 164;
}

static CGFloat OGMusicRowInset(void)
{
    return OGMusicMaterial() ? OGMusicMaterialInset() : 0;
}

static CGFloat OGMusicRowGap(void)
{
    return OGMusicMaterial() ? OGMusicMaterialCardGap : 0;
}

static UIColor *OGMusicPageColor(TGPresentationPallete *colors)
{
    return OGMusicMaterial() ? [TGMaterialDesign pageColorForPallete:colors] : colors.backgroundColor;
}

static UIColor *OGMusicSurfaceColor(TGPresentationPallete *colors)
{
    return OGMusicMaterial() ? colors.collectionMenuCellBackgroundColor : colors.sectionHeaderBackgroundColor;
}

static UIImage *OGMusicPlayGlyph(bool pause, CGFloat side, UIColor *color)
{
    UIGraphicsBeginImageContextWithOptions(CGSizeMake(side, side), false, 0);
    CGContextRef context = UIGraphicsGetCurrentContext();
    CGContextSetFillColorWithColor(context, color.CGColor);
    CGContextSetStrokeColorWithColor(context, color.CGColor);
    CGContextSetLineJoin(context, kCGLineJoinRound);
    CGContextSetLineWidth(context, side / 12);
    if (pause) {
        CGContextFillRect(context, CGRectMake(side * 0.24f, side * 0.2f, side * 0.18f, side * 0.6f));
        CGContextFillRect(context, CGRectMake(side * 0.58f, side * 0.2f, side * 0.18f, side * 0.6f));
    } else {
        CGContextMoveToPoint(context, side * 0.3f, side * 0.2f);
        CGContextAddLineToPoint(context, side * 0.3f, side * 0.8f);
        CGContextAddLineToPoint(context, side * 0.8f, side * 0.5f);
        CGContextClosePath(context);
        CGContextDrawPath(context, kCGPathFillStroke);
    }
    UIImage *image = UIGraphicsGetImageFromCurrentImageContext();
    UIGraphicsEndImageContext();
    return image;
}

static void OGMusicStylePill(UIButton *button, UIImage *image, UIColor *background, UIColor *color)
{
    button.adjustsImageWhenHighlighted = false;
    button.backgroundColor = background;
    button.titleLabel.font = TGMediumSystemFontOfSize(16);
    [button setTitleColor:color forState:UIControlStateNormal];
    [button setTitleColor:[color colorWithAlphaComponent:0.6f] forState:UIControlStateHighlighted];
    [button setImage:image forState:UIControlStateNormal];
    button.imageEdgeInsets = UIEdgeInsetsMake(0, -4, 0, 4);
    button.titleEdgeInsets = UIEdgeInsetsMake(0, 4, 0, -4);
}

static NSString *OGMusicSortName(OGMusicSort sort)
{
    switch (sort) {
        case OGMusicSortTitle: return TGLocalized(@"OnegramMusic.SortTitle");
        case OGMusicSortArtist: return TGLocalized(@"OnegramMusic.SortArtist");
        default: return TGLocalized(@"OnegramMusic.SortRecent");
    }
}

static UIImage *OGMusicIcon(OGMusicIconKind kind, CGFloat side, UIColor *color, UIColor *contrast)
{
    UIGraphicsBeginImageContextWithOptions(CGSizeMake(side, side), false, 0);
    CGContextRef context = UIGraphicsGetCurrentContext();
    CGContextSetLineCap(context, kCGLineCapRound);
    CGContextSetLineJoin(context, kCGLineJoinRound);
    CGContextSetLineWidth(context, MAX(1.5f, side / 16));
    CGContextSetFillColorWithColor(context, color.CGColor);
    CGContextFillEllipseInRect(context, CGRectMake(0, 0, side, side));
    CGContextSetStrokeColorWithColor(context, contrast.CGColor);
    CGContextSetFillColorWithColor(context, contrast.CGColor);
    if (kind == OGMusicIconSaved) {
        CGContextMoveToPoint(context, side / 2, side * 0.28f);
        CGContextAddLineToPoint(context, side / 2, side * 0.70f);
        CGContextMoveToPoint(context, side * 0.34f, side * 0.54f);
        CGContextAddLineToPoint(context, side / 2, side * 0.70f);
        CGContextAddLineToPoint(context, side * 0.66f, side * 0.54f);
        CGContextStrokePath(context);
    } else if (kind == OGMusicIconPlay) {
        CGContextMoveToPoint(context, side * 0.40f, side * 0.30f);
        CGContextAddLineToPoint(context, side * 0.40f, side * 0.70f);
        CGContextAddLineToPoint(context, side * 0.72f, side * 0.50f);
        CGContextClosePath(context);
        CGContextFillPath(context);
    } else {
        CGContextFillRect(context, CGRectMake(side * 0.35f, side * 0.31f, side * 0.11f, side * 0.38f));
        CGContextFillRect(context, CGRectMake(side * 0.54f, side * 0.31f, side * 0.11f, side * 0.38f));
    }
    UIImage *image = UIGraphicsGetImageFromCurrentImageContext();
    UIGraphicsEndImageContext();
    return image;
}

static UIImage *OGMusicGlyph(OGMusicGlyphKind kind, CGFloat side, UIColor *color)
{
    UIGraphicsBeginImageContextWithOptions(CGSizeMake(side, side), false, 0);
    CGContextRef context = UIGraphicsGetCurrentContext();
    CGContextSetFillColorWithColor(context, color.CGColor);
    CGContextSetStrokeColorWithColor(context, color.CGColor);
    if (kind == OGMusicGlyphMore) {
        CGFloat dot = MAX(3.0f, side * 0.15f);
        for (int i = -1; i <= 1; i++)
            CGContextFillEllipseInRect(context, CGRectMake(side / 2 + i * dot * 1.9f - dot / 2, side / 2 - dot / 2, dot, dot));
    } else if (kind == OGMusicGlyphSearch) {
        CGFloat unit = side / 24;
        CGContextSetLineCap(context, kCGLineCapRound);
        CGContextSetLineWidth(context, 2.6f * unit);
        CGContextStrokeEllipseInRect(context, CGRectMake(3.5f * unit, 3.5f * unit, 12 * unit, 12 * unit));
        CGContextSetLineWidth(context, 3.6f * unit);
        CGContextMoveToPoint(context, 14.6f * unit, 14.6f * unit);
        CGContextAddLineToPoint(context, 20 * unit, 20 * unit);
        CGContextStrokePath(context);
    } else if (kind == OGMusicGlyphDownloads || kind == OGMusicGlyphHistory) {
        CGFloat unit = side / 24;
        CGContextSetLineWidth(context, MAX(1.5f, 1.9f * unit));
        CGContextSetLineCap(context, kCGLineCapRound);
        CGContextSetLineJoin(context, kCGLineJoinRound);
        if (kind == OGMusicGlyphDownloads) {
            CGContextMoveToPoint(context, 12 * unit, 3.5f * unit);
            CGContextAddLineToPoint(context, 12 * unit, 15 * unit);
            CGContextMoveToPoint(context, 7 * unit, 10.5f * unit);
            CGContextAddLineToPoint(context, 12 * unit, 15.5f * unit);
            CGContextAddLineToPoint(context, 17 * unit, 10.5f * unit);
            CGContextMoveToPoint(context, 4.5f * unit, 16 * unit);
            CGContextAddLineToPoint(context, 4.5f * unit, 20 * unit);
            CGContextAddLineToPoint(context, 19.5f * unit, 20 * unit);
            CGContextAddLineToPoint(context, 19.5f * unit, 16 * unit);
        } else {
            CGContextAddEllipseInRect(context, CGRectMake(3.5f * unit, 3.5f * unit, 17 * unit, 17 * unit));
            CGContextMoveToPoint(context, 12 * unit, 7.5f * unit);
            CGContextAddLineToPoint(context, 12 * unit, 12 * unit);
            CGContextAddLineToPoint(context, 15.5f * unit, 14 * unit);
        }
        CGContextStrokePath(context);
    } else {
        CGFloat unit = side / 24;
        CGContextSetLineWidth(context, MAX(1.5f, 1.8f * unit));
        CGContextSetLineJoin(context, kCGLineJoinRound);
        CGContextMoveToPoint(context, 12 * unit, 20 * unit);
        CGContextAddCurveToPoint(context, 5 * unit, 15.2f * unit, 3 * unit, 12 * unit, 3 * unit, 8.8f * unit);
        CGContextAddCurveToPoint(context, 3 * unit, 6 * unit, 5.1f * unit, 4 * unit, 7.6f * unit, 4 * unit);
        CGContextAddCurveToPoint(context, 9.5f * unit, 4 * unit, 11.1f * unit, 5.1f * unit, 12 * unit, 6.7f * unit);
        CGContextAddCurveToPoint(context, 12.9f * unit, 5.1f * unit, 14.5f * unit, 4 * unit, 16.4f * unit, 4 * unit);
        CGContextAddCurveToPoint(context, 18.9f * unit, 4 * unit, 21 * unit, 6 * unit, 21 * unit, 8.8f * unit);
        CGContextAddCurveToPoint(context, 21 * unit, 12 * unit, 19 * unit, 15.2f * unit, 12 * unit, 20 * unit);
        CGContextClosePath(context);
        CGContextDrawPath(context, kind == OGMusicGlyphLiked ? kCGPathFillStroke : kCGPathStroke);
    }
    UIImage *image = UIGraphicsGetImageFromCurrentImageContext();
    UIGraphicsEndImageContext();
    return image;
}

static UIImage *OGMusicProgressIcon(double progress, CGFloat side, UIColor *color, UIColor *track)
{
    UIGraphicsBeginImageContextWithOptions(CGSizeMake(side, side), false, 0);
    CGContextRef context = UIGraphicsGetCurrentContext();
    CGFloat line = MAX(2.0f, side / 12);
    CGFloat radius = (side - line) / 2;
    CGContextSetLineWidth(context, line);
    CGContextSetLineCap(context, kCGLineCapRound);
    CGContextSetStrokeColorWithColor(context, track.CGColor);
    CGContextStrokeEllipseInRect(context, CGRectInset(CGRectMake(0, 0, side, side), line / 2, line / 2));
    CGContextSetStrokeColorWithColor(context, color.CGColor);
    CGContextAddArc(context, side / 2, side / 2, radius, (CGFloat)-M_PI_2, (CGFloat)(-M_PI_2 + 2 * M_PI * MAX(0.02, MIN(1.0, progress))), 0);
    CGContextStrokePath(context);
    CGFloat stop = side * 0.24f;
    CGContextSetFillColorWithColor(context, color.CGColor);
    CGContextFillRect(context, CGRectMake((side - stop) / 2, (side - stop) / 2, stop, stop));
    UIImage *image = UIGraphicsGetImageFromCurrentImageContext();
    UIGraphicsEndImageContext();
    return image;
}

static NSString *OGMusicHashKey(NSData *hash)
{
    const uint8_t *bytes = hash.bytes;
    NSMutableString *key = [NSMutableString stringWithCapacity:hash.length * 2];
    for (NSUInteger i = 0; i < hash.length; i++) [key appendFormat:@"%02x", bytes[i]];
    return key;
}

static NSString *OGMusicTopicKey(OGRuTrackerTopic *topic)
{
    return topic.releaseKey;
}

static NSString *OGMusicFileKey(NSData *hash, NSUInteger file)
{
    return [NSString stringWithFormat:@"album:%@:%lu.", OGMusicHashKey(hash), (unsigned long)file];
}

static SSignal *OGMusicAlbumSignal(OGRuTracker *client, NSMutableDictionary *albums, OGRuTrackerTopic *topic)
{
    return [[SSignal defer:^SSignal *{
        OGTorrentAlbum *album = albums[OGMusicTopicKey(topic)];
        if (album) return [SSignal single:album];
        SSignal *named = topic.tracks ? [SSignal single:topic] : [[[client details:topic] deliverOn:[SQueue mainQueue]] map:^id(OGRuTrackerTopic *details) {
            [topic applyDetails:details];
            return topic;
        }];
        return [[[named mapToSignal:^SSignal *(OGRuTrackerTopic *ready) {
            return [client album:ready];
        }] deliverOn:[SQueue mainQueue]] onNext:^(OGTorrentAlbum *loaded) {
            albums[OGMusicTopicKey(topic)] = loaded;
        }];
    }] startOn:[SQueue mainQueue]];
}

static NSArray *OGMusicGroupTracks(OGRuTrackerTopic *topic, OGRuTrackerTrack *selected)
{
    if (!selected) return topic.tracks;
    NSMutableSet *albums = [NSMutableSet set];
    for (OGRuTrackerTrack *track in topic.tracks) [albums addObject:track.album ?: @""];
    if (albums.count < 2) return topic.tracks;
    NSString *album = selected.album ?: @"";
    NSMutableArray *tracks = [NSMutableArray array];
    for (OGRuTrackerTrack *track in topic.tracks)
        if ([track.album ?: @"" isEqualToString:album]) [tracks addObject:track];
    return tracks;
}

static NSArray *OGMusicAlbumTracks(OGTorrentAlbum *album, NSArray *tracks)
{
    NSMutableArray *found = [NSMutableArray arrayWithCapacity:tracks.count];
    for (OGRuTrackerTrack *track in tracks) {
        OGTorrentTrack *playable = [album trackAtIndex:track.file];
        if (playable) [found addObject:playable];
    }
    return found;
}

static NSNumber *OGMusicChatKey(OGMusicChatTrack *chat, NSDictionary *taken)
{
    NSNumber *key = @(chat.messageId);
    for (int64_t copy = 1; taken[key]; copy++) key = @((copy << 32) | (uint32_t)chat.messageId);
    return key;
}

static SSignal *OGMusicCollectionTracksSignal(OGRuTracker *client, NSMutableDictionary *albums, NSArray *entries)
{
    return [[[SSignal defer:^SSignal *{
        NSMutableArray *signals = [NSMutableArray arrayWithCapacity:entries.count];
        for (OGMusicCollectionTrack *entry in entries) {
            NSUInteger file = entry.track.file;
            [signals addObject:[[[OGMusicAlbumSignal(client, albums, entry.topic) take:1] map:^id(OGTorrentAlbum *album) {
                return [album trackAtIndex:file] ?: [NSNull null];
            }] catch:^SSignal *(id error) {
                TGLog(@"OnegramMusic: liked track %@ unavailable: %@", entry.key, error);
                return [SSignal single:[NSNull null]];
            }]];
        }
        return [[SSignal combineSignals:signals] take:1];
    }] startOn:[SQueue mainQueue]] deliverOn:[SQueue mainQueue]];
}

static TGMusicPlayerPlaylistContinuation OGMusicLikedContinuation(OGRuTracker *client, NSMutableDictionary *albums, NSArray *likes)
{
    NSArray *keys = [likes valueForKey:@"key"];
    return ^SSignal *(TGMusicPlayerItem *lastItem) {
        NSString *key = [OGMusicCollection keyOfItem:lastItem];
        NSUInteger index = key ? [keys indexOfObject:key] : NSNotFound;
        if (index == NSNotFound || index + 1 >= likes.count) return nil;
        NSArray *next = [likes subarrayWithRange:NSMakeRange(index + 1, MIN(OGMusicCollectionPrefetch, likes.count - index - 1))];
        return [OGMusicCollectionTracksSignal(client, albums, next) map:^id(NSArray *tracks) {
            NSMutableArray *found = [NSMutableArray arrayWithCapacity:tracks.count];
            for (id track in tracks)
                if ([track isKindOfClass:[OGTorrentTrack class]]) [found addObject:track];
            return found;
        }];
    };
}

static NSString *OGMusicSize(int64_t bytes)
{
    if (bytes >= 1024LL * 1024 * 1024) return [NSString stringWithFormat:@"%.1f GB", bytes / (1024.0 * 1024 * 1024)];
    return [NSString stringWithFormat:@"%.0f MB", MAX(1.0, bytes / (1024.0 * 1024))];
}

static NSString *OGMusicTrackCount(NSUInteger count)
{
    return [effectiveLocalization() getPluralized:@"OnegramMusic.TrackCount" count:(int32_t)count];
}

static NSString *OGMusicJoinedWith(NSArray *parts, NSString *separator)
{
    NSMutableArray *present = [NSMutableArray array];
    for (id part in parts)
        if ([part isKindOfClass:[NSString class]] && [part length]) [present addObject:part];
    return [present componentsJoinedByString:separator];
}

static NSString *OGMusicJoined(NSArray *parts)
{
    return OGMusicJoinedWith(parts, @" · ");
}

static NSString *OGMusicJoinedBySpace(NSArray *parts)
{
    return OGMusicJoinedWith(parts, @" ");
}

static NSString *OGMusicAlbumName(OGRuTrackerTopic *topic)
{
    return topic.album ?: topic.artist ?: topic.title;
}

static NSString *OGMusicQuality(OGRuTrackerTopic *topic)
{
    NSString *format = topic.quality.length ? OGMusicJoinedBySpace(@[topic.formats ?: @"", topic.quality]) : topic.formats;
    NSString *source = nil;
    if ([topic.source isEqualToString:@"hires"] && !topic.quality.length) source = @"Hi-Res";
    else if ([topic.source isEqualToString:@"digitization"]) source = TGLocalized(@"OnegramMusic.Digitization");
    return OGMusicJoined(@[format ?: @"", source ?: @""]);
}

static NSString *OGMusicReleaseDetail(OGRuTrackerTopic *topic)
{
    NSString *kind = topic.collection ? TGLocalized(@"OnegramMusic.Collection") : nil;
    return OGMusicJoined(@[kind ?: @"", topic.artist ?: @"", topic.year ?: @""]);
}

static NSString *OGMusicReleaseInfo(OGRuTrackerTopic *topic)
{
    NSUInteger count = topic.tracks.count ?: (NSUInteger)topic.trackCount;
    return OGMusicJoined(@[OGMusicQuality(topic), count ? OGMusicTrackCount(count) : @"", OGMusicSize(topic.size),
        [NSString stringWithFormat:@"↑ %ld", (long)topic.seeds]]);
}

static double OGMusicQualityRank(NSString *format, NSString *quality, NSString *source)
{
    NSArray *resolution = [quality componentsSeparatedByString:@"/"];
    if (resolution.count == 2 && [resolution[0] integerValue] >= 16)
        return 10000 + [resolution[0] integerValue] * 1000 + [resolution[1] doubleValue];
    if ([quality hasPrefix:@"DSD"])
        return 50000 + [[quality substringFromIndex:3] integerValue];
    if ([source isEqualToString:@"hires"]) return 34000;
    if ([@[@"FLAC", @"WAV", @"ALAC", @"APE", @"WV", @"AIFF"] containsObject:format.uppercaseString] || [source isEqualToString:@"lossless"])
        return 10000;
    return [quality hasSuffix:@"kbps"] ? MIN(9999, quality.integerValue) : 0;
}

typedef enum {
    OGMusicVersionsAll,
    OGMusicVersionsSaved,
    OGMusicVersionsUnsaved
} OGMusicVersionsFilter;

@interface OGMusicVersionsMenu : TGMessageContextMenu
{
    TGMusicPlayerStatus *_status;
    OGRuTracker *_catalog;
    NSArray *_versions;
    id _current;
    OGRuTrackerHit *_opening;
    OGRuTrackerHit *_failedHit;
    SSignal *_request;
    id<SDisposable> _lookup;
    id<SDisposable> _selection;
    id<SDisposable> _playback;
    bool _expanded;
    OGMusicVersionsFilter _filter;
    UIImage *_downloadBadge;
    bool _loading;
    bool _refreshPending;
    NSString *_error;
}
@property (nonatomic, copy) bool (^downloaded)(OGRuTrackerTopic *);
@property (nonatomic, copy) void (^chooseAlbum)(id);
- (void)showFromView:(UIView *)view rect:(CGRect)rect;
- (void)loadVersions:(SSignal *)signal current:(id)current initial:(NSArray *)initial;
@end

@implementation OGMusicVersionsMenu

- (void)dealloc
{
    [self stopRequests];
}

- (void)stopRequests
{
    _opening = nil;
    _request = nil;
    [_lookup dispose];
    _lookup = nil;
    [_selection dispose];
    _selection = nil;
    [_playback dispose];
    _playback = nil;
    [[NSNotificationCenter defaultCenter] removeObserver:self];
}

- (void)dismissAnimated:(bool)animated completion:(void (^)(void))completion
{
    [self stopRequests];
    [super dismissAnimated:animated completion:completion];
}

- (void)showFromView:(UIView *)view rect:(CGRect)rect
{
    if (!view.window) return;
    __weak OGMusicVersionsMenu *weakSelf = self;
    self.actionSelected = ^(NSDictionary *action) {
        [weakSelf choose:action];
    };
    [self presentBelowRect:[view convertRect:rect toView:view.window] inWindow:view.window];
    [[NSNotificationCenter defaultCenter] addObserver:self selector:@selector(savesChanged:) name:OGTorrentAlbumSavesChanged object:nil];
    if (_chooseAlbum) return;
    _catalog = [[OGRuTracker alloc] init];
    _loading = true;
    [self refresh];
    _playback = [[TGTelegraphInstance.musicPlayer playingStatus] startWithNext:^(TGMusicPlayerStatus *status) {
        [weakSelf showStatus:status];
    }];
}

- (void)showStatus:(TGMusicPlayerStatus *)status
{
    if (![status.item.media isKindOfClass:[OGTorrentTrack class]]) {
        [self dismissAnimated:true completion:nil];
        return;
    }
    if ([_status.item.key isEqual:status.item.key]) {
        bool ready = _status.duration <= 0 && status.duration > 0;
        _status = status;
        if (ready) [self refresh];
        return;
    }
    if (_status && !(TGObjectCompare(_status.item.title, status.item.title) && TGObjectCompare(_status.item.performer, status.item.performer))) {
        [self dismissAnimated:true completion:nil];
        return;
    }
    _status = status;
    if (_opening) {
        _current = [OGRuTrackerHit hitWithTrack:status.item.media];
        return;
    }
    OGRuTrackerHit *hit = [OGRuTrackerHit hitWithTrack:status.item.media];
    [self loadVersions:[_catalog versionsForTrack:status.item.media artist:status.item.performer] current:hit initial:@[hit]];
}

- (void)loadVersions:(SSignal *)signal current:(id)current initial:(NSArray *)initial
{
    [_lookup dispose];
    _request = signal;
    _current = current;
    _versions = initial;
    _loading = true;
    _error = nil;
    _failedHit = nil;
    [self refresh];
    __weak OGMusicVersionsMenu *weakSelf = self;
    _lookup = [[signal deliverOn:[SQueue mainQueue]] startWithNext:^(NSArray *versions) {
        OGMusicVersionsMenu *owner = weakSelf;
        if (!owner || owner->_request != signal) return;
        owner->_versions = versions;
        [owner refresh];
    } error:^(NSError *error) {
        OGMusicVersionsMenu *owner = weakSelf;
        if (!owner || owner->_request != signal) return;
        owner->_loading = false;
        owner->_error = error.localizedDescription;
        [owner refresh];
    } completed:^{
        OGMusicVersionsMenu *owner = weakSelf;
        if (!owner || owner->_request != signal) return;
        owner->_loading = false;
        [owner refresh];
    }];
}

- (void)savesChanged:(NSNotification *)notification
{
    if (notification.userInfo[@"progress"] || _refreshPending || _opening) return;
    _refreshPending = true;
    __weak OGMusicVersionsMenu *weakSelf = self;
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.4 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
        OGMusicVersionsMenu *owner = weakSelf;
        if (!owner) return;
        owner->_refreshPending = false;
        if (owner->_request) [owner refresh];
    });
}

- (NSDictionary *)rowForVersion:(id)version
{
    OGRuTrackerHit *hit = [version isKindOfClass:[OGRuTrackerHit class]] ? version : nil;
    OGTorrentAlbum *album = [version isKindOfClass:[OGTorrentAlbum class]] ? version : nil;
    OGRuTrackerTopic *topic = hit ? hit.topic : (album ? nil : version);
    OGTorrentTrack *local = hit.localTrack ?: album.tracks.firstObject;
    bool current = hit ? [hit.sourceKey isEqual:[_current sourceKey]] : version == _current;
    bool saved = local ? local.saved : (_downloaded && _downloaded(topic));
    NSString *format = local ? local.path.pathExtension.uppercaseString : topic.formats;
    NSString *quality = local.quality ?: topic.quality;
    NSString *title = local && (local.quality.length || !topic.quality.length) ? local.formatLabel : OGMusicQuality(topic);
    if (current && hit && (local.quality.length || !topic.quality.length)) title = [TGMusicPlayer formatForStatus:_status];
    int64_t bytes = hit ? (local ? local.length : hit.track.length) : topic.size;
    NSString *name = hit.track.album ?: local.albumTitle ?: topic.title ?: album.title;
    NSString *detail = OGMusicJoined(@[bytes > 0 ? OGMusicSize(bytes) : @"", hit ? @"" : OGMusicTrackCount(album ? album.tracks.count : topic.trackCount), name ?: @""]);
    NSString *value = topic ? [NSString stringWithFormat:@"↑%ld  ↓%ld", (long)topic.seeds, (long)topic.peers] : @"";
    if (saved && !_downloadBadge) {
        TGPresentationPallete *colors = TGPresentation.current.pallete;
        _downloadBadge = OGMusicIcon(OGMusicIconSaved, OGMusicStatusIconSide, colors.accentColor, colors.accentContrastColor);
    }
    bool opening = hit && [_opening.sourceKey isEqual:hit.sourceKey];
    if (opening) value = @"…";
    return @{@"action": @"version", @"version": version, @"title": title.length ? title : @"RuTracker", @"disabled": @(opening),
             @"subtitle": detail, @"value": value, @"selected": @(current), @"emphasized": @(current),
             @"saved": @(saved), @"badge": saved && _downloadBadge ? _downloadBadge : [NSNull null],
             @"badgeLabel": saved ? TGLocalized(@"OnegramMusic.Downloaded") : @"",
             @"hash": local.releaseHash ?: OGMusicHashKey(topic.infoHash),
             @"rank": @(OGMusicQualityRank(format, quality, topic.source)), @"seeds": @(topic.seeds),
             @"peers": @(topic.peers), @"keepsOpen": @true};
}

- (void)refresh
{
    NSMutableArray *rows = [NSMutableArray array];
    NSUInteger count = 0;
    for (id version in _versions) {
        NSDictionary *row = [self rowForVersion:version];
        if ([row[@"saved"] boolValue]) count++;
        [rows addObject:row];
    }
    if (!count || (_filter == OGMusicVersionsUnsaved && count == rows.count)) _filter = OGMusicVersionsAll;
    [rows sortWithOptions:NSSortStable usingComparator:^NSComparisonResult(NSDictionary *a, NSDictionary *b) {
        NSComparisonResult order = [b[@"selected"] compare:a[@"selected"]];
        if (!order) order = [b[@"rank"] compare:a[@"rank"]];
        if (!order) order = [b[@"seeds"] compare:a[@"seeds"]];
        if (!order) order = [a[@"peers"] compare:b[@"peers"]];
        if (!order) order = [b[@"saved"] compare:a[@"saved"]];
        return order;
    }];
    NSMutableArray *actions = [NSMutableArray array];
    NSString *title = TGLocalized(_chooseAlbum ? @"OnegramMusic.AlbumVersions" : @"OnegramMusic.Versions");
    if (_opening) title = TGLocalized(@"OnegramMusic.OpeningVersion");
    else if (_loading) title = TGLocalized(@"OnegramMusic.LoadingVersions");
    OGMusicVersionsFilter next = _filter == OGMusicVersionsAll ? OGMusicVersionsSaved :
        (_filter == OGMusicVersionsSaved && count < rows.count ? OGMusicVersionsUnsaved : OGMusicVersionsAll);
    NSArray *names = @[TGLocalized(@"OnegramMusic.AllVersions"), TGLocalized(@"OnegramMusic.Downloaded"), TGLocalized(@"OnegramMusic.NotDownloaded")];
    if (!_loading && !_opening && _filter != OGMusicVersionsAll) title = names[_filter];
    [actions addObject:@{@"action": @"filter", @"title": title, @"disabled": @(!count), @"keepsOpen": @true,
                         @"value": count ? names[next] : @"", @"next": @(next)}];
    NSUInteger matching = _filter == OGMusicVersionsUnsaved ? rows.count - count : rows.count;
    if (_error.length)
        [actions addObject:@{@"action": @"retry", @"title": TGLocalized(@"OnegramMusic.Retry"), @"subtitle": _error, @"keepsOpen": @true}];
    NSMutableSet *releases = [NSMutableSet set];
    NSUInteger shown = 0;
    for (NSDictionary *row in rows) {
        if (_filter != OGMusicVersionsAll && [row[@"saved"] boolValue] != (_filter == OGMusicVersionsSaved)) continue;
        if (_filter != OGMusicVersionsSaved && !_expanded) {
            if (shown >= 5) break;
            NSString *hash = row[@"hash"];
            if (hash.length && [releases containsObject:hash]) continue;
            if (hash.length) [releases addObject:hash];
        }
        [actions addObject:row];
        shown++;
    }
    if (_filter != OGMusicVersionsSaved && (_expanded || shown < matching))
        [actions addObject:@{@"action": @"more", @"title": TGLocalized(_expanded ? @"OnegramMusic.ShowLess" : @"OnegramMusic.ShowAll"),
                             @"value": [NSString stringWithFormat:@"%lu", (unsigned long)matching], @"keepsOpen": @true}];
    [self setAnchoredActions:actions];
}

- (void)choose:(NSDictionary *)action
{
    NSString *name = action[@"action"];
    if ([name isEqual:@"more"]) _expanded = !_expanded;
    else if ([name isEqual:@"filter"]) {
        _filter = [action[@"next"] intValue];
        _expanded = false;
    }
    else if ([name isEqual:@"retry"] && !_failedHit) {
        [self loadVersions:_request current:_current initial:_versions];
        return;
    } else if (_chooseAlbum) {
        void (^choose)(id) = _chooseAlbum;
        [self dismissAnimated:true completion:^{ choose(action[@"version"]); }];
        return;
    } else {
        OGRuTrackerHit *hit = action[@"version"] ?: _failedHit;
        _opening = hit;
        _failedHit = nil;
        _error = nil;
        [_selection dispose];
        [self refresh];
        __weak OGMusicVersionsMenu *weakSelf = self;
        _selection = [[[_catalog loadVersion:hit] deliverOn:[SQueue mainQueue]] startWithNext:^(OGTorrentTrack *track) {
            OGMusicVersionsMenu *owner = weakSelf;
            if (!owner || owner->_opening != hit) return;
            [TGTelegraphInstance.musicPlayer selectSource:track forItem:owner->_status.item];
            [owner dismissAnimated:true completion:nil];
        } error:^(NSError *error) {
            OGMusicVersionsMenu *owner = weakSelf;
            if (!owner || owner->_opening != hit) return;
            owner->_opening = nil;
            owner->_failedHit = hit;
            owner->_error = error.localizedDescription;
            [owner refresh];
        } completed:nil];
        return;
    }
    [self refresh];
}

@end

@interface OGMusicTrackCell : UITableViewCell
@property (nonatomic, copy) NSString *artworkKey;
@property (nonatomic, strong) UIImageView *art;
@property (nonatomic, strong) UILabel *number;
@property (nonatomic, strong) UILabel *name;
@property (nonatomic, strong) UILabel *detail;
@property (nonatomic, strong) UIButton *more;
@property (nonatomic, strong) UIImageView *status;
@property (nonatomic, copy) void (^morePressed)(void);
@property (nonatomic) bool showsArt;
@property (nonatomic) bool playing;
- (void)setCover:(UIImage *)cover placeholderColor:(UIColor *)color;
@end

@implementation OGMusicTrackCell
{
    bool _placeholder;
}

- (instancetype)initWithStyle:(UITableViewCellStyle)style reuseIdentifier:(NSString *)identifier
{
    self = [super initWithStyle:style reuseIdentifier:identifier];
    if (self) {
        _art = [[UIImageView alloc] init];
        _art.clipsToBounds = true;
        bool listStyle = [TGPresentation glossyMessagesStyle];
        _art.layer.cornerRadius = listStyle ? 0 : (OGMusicMaterial() ? 12 : 3);
        [self.contentView addSubview:_art];
        _number = [[UILabel alloc] init];
        _number.font = TGSystemFontOfSize(15);
        _number.textAlignment = NSTextAlignmentCenter;
        _name = [[UILabel alloc] init];
        _name.font = listStyle ? [TGGlossyMessagesStyle conversationNameFont] : TGSystemFontOfSize(16);
        _detail = [[UILabel alloc] init];
        _detail.font = listStyle ? [TGGlossyMessagesStyle conversationSummaryFont] : TGSystemFontOfSize(13);
        OGMusicStyleListLabels(@[_number, _name, _detail]);
        for (UILabel *label in @[_number, _name, _detail]) {
            label.backgroundColor = [UIColor clearColor];
            [self.contentView addSubview:label];
        }
        _status = [[UIImageView alloc] init];
        _status.contentMode = UIViewContentModeCenter;
        [self.contentView addSubview:_status];
        _more = [UIButton buttonWithType:UIButtonTypeCustom];
        [_more addTarget:self action:@selector(morePressedEvent) forControlEvents:UIControlEventTouchUpInside];
        [self.contentView addSubview:_more];
        if (![identifier isEqualToString:@"download"] && NSClassFromString(@"UILongPressGestureRecognizer") != nil)
            [self addGestureRecognizer:[[UILongPressGestureRecognizer alloc] initWithTarget:self action:@selector(longPressed:)]];
    }
    return self;
}

- (void)morePressedEvent
{
    if (_morePressed) _morePressed();
}

- (void)longPressed:(UILongPressGestureRecognizer *)press
{
    if (press.state == UIGestureRecognizerStateBegan && _morePressed) _morePressed();
}

- (void)setCover:(UIImage *)cover placeholderColor:(UIColor *)color
{
    _placeholder = cover == nil;
    _art.image = cover ?: TGImageNamed(@"MusicPlayerSmallAlbumArtPlaceholder");
    _art.backgroundColor = _placeholder ? color : nil;
    [self setNeedsLayout];
}

- (void)layoutSubviews
{
    [super layoutSubviews];
    CGSize size = self.contentView.bounds.size;
    CGFloat inset = OGMusicRowInset();
    size.height -= OGMusicRowGap();
    size.width -= inset;
    CGFloat left = inset + 12;
    _art.hidden = !_showsArt;
    _number.hidden = _showsArt || !_number.text.length;
    if (_showsArt) {
        _art.frame = CGRectMake(left, floor((size.height - OGMusicArtSide) / 2), OGMusicArtSide, OGMusicArtSide);
        if (!_placeholder) _art.contentMode = UIViewContentModeScaleAspectFill;
        else _art.contentMode = MAX(_art.image.size.width, _art.image.size.height) > OGMusicArtSide ? UIViewContentModeScaleAspectFit : UIViewContentModeCenter;
        left += OGMusicArtSide + 12;
    } else if (!_number.hidden) {
        _number.frame = CGRectMake(inset + 6, 0, 32, size.height);
        left = inset + 44;
    }
    bool status = _status.image != nil;
    CGFloat right = (_more.hidden ? 12 : 48) + (status ? 26 : 0);
    CGFloat width = MAX(0, size.width - left - right);
    CGFloat nameHeight = ceil(OGPlatformFontLineHeight(_name.font));
    CGFloat detailHeight = _detail.text.length ? ceil(OGPlatformFontLineHeight(_detail.font)) : 0;
    CGFloat top = floor((size.height - nameHeight - (detailHeight ? 2 + detailHeight : 0)) / 2);
    _name.frame = CGRectMake(left, top, width, nameHeight);
    _detail.frame = CGRectMake(left, top + nameHeight + 2, width, detailHeight);
    _more.frame = CGRectMake(size.width - 46, floor((size.height - 44) / 2), 44, 44);
    _status.hidden = !status;
    _status.frame = CGRectMake((_more.hidden ? size.width - 8 : size.width - 46) - 24, floor((size.height - 24) / 2), 24, 24);
}

@end

@interface OGMusicAlbumCell : UITableViewCell
@property (nonatomic) bool round;
@property (nonatomic, strong) UIImageView *art;
@property (nonatomic, strong) UILabel *name;
@property (nonatomic, strong) UILabel *detail;
@property (nonatomic, strong) UILabel *info;
- (void)setCover:(UIImage *)cover placeholderColor:(UIColor *)color;
@end

@implementation OGMusicAlbumCell

- (instancetype)initWithStyle:(UITableViewCellStyle)style reuseIdentifier:(NSString *)identifier
{
    self = [super initWithStyle:style reuseIdentifier:identifier];
    if (self) {
        _art = [[UIImageView alloc] init];
        _art.clipsToBounds = true;
        [self.contentView addSubview:_art];
        _name = [[UILabel alloc] init];
        _name.font = TGBoldSystemFontOfSize(16);
        _detail = [[UILabel alloc] init];
        _detail.font = TGSystemFontOfSize(13);
        _info = [[UILabel alloc] init];
        _info.font = TGSystemFontOfSize(12);
        OGMusicStyleListLabels(@[_name, _detail, _info]);
        for (UILabel *label in @[_name, _detail, _info]) {
            label.backgroundColor = [UIColor clearColor];
            [self.contentView addSubview:label];
        }
    }
    return self;
}

- (void)setCover:(UIImage *)cover placeholderColor:(UIColor *)color
{
    _art.image = cover ?: TGImageNamed(@"MusicPlayerSmallAlbumArtPlaceholder");
    _art.contentMode = cover ? UIViewContentModeScaleAspectFill : UIViewContentModeCenter;
    _art.backgroundColor = cover ? nil : color;
}

- (void)layoutSubviews
{
    [super layoutSubviews];
    CGSize size = self.contentView.bounds.size;
    CGFloat inset = OGMusicRowInset();
    size.height -= OGMusicRowGap();
    size.width -= inset;
    _art.frame = CGRectMake(inset + 12, floor((size.height - OGMusicAlbumArtSide) / 2), OGMusicAlbumArtSide, OGMusicAlbumArtSide);
    bool scalloped = _round && OGMusicMaterial();
    if (scalloped) OGPlatformApplyScallopedMask(_art.layer);
    else _art.layer.mask = nil;
    _art.layer.cornerRadius = scalloped ? 0 : (_round ? OGMusicAlbumArtSide / 2 : ([TGPresentation glossyMessagesStyle] ? 0 : (OGMusicMaterial() ? 14 : 4)));
    CGFloat left = inset + 12 + OGMusicAlbumArtSide + 12;
    CGFloat width = MAX(0, size.width - left - 12);
    NSArray *labels = @[_name, _detail, _info];
    CGFloat total = 0;
    for (UILabel *label in labels) if (label.text.length) total += ceil(OGPlatformFontLineHeight(label.font)) + 2;
    CGFloat y = floor((size.height - total + 2) / 2);
    for (UILabel *label in labels) {
        CGFloat height = label.text.length ? ceil(OGPlatformFontLineHeight(label.font)) : 0;
        label.frame = CGRectMake(left, y, width, height);
        if (height) y += height + 2;
    }
}

@end

@interface OGMusicCarouselCell : UITableViewCell
@property (nonatomic, copy) NSArray *artworkKeys;
@property (nonatomic, copy) void (^cardSelected)(NSUInteger index);
- (void)setTitles:(NSArray *)titles subtitles:(NSArray *)subtitles textColor:(UIColor *)textColor secondaryColor:(UIColor *)secondaryColor;
- (void)setCover:(UIImage *)cover atIndex:(NSUInteger)index placeholderColor:(UIColor *)color;
@end

@implementation OGMusicCarouselCell
{
    UIScrollView *_scroll;
    NSMutableArray *_cards;
    NSMutableArray *_covers;
}

- (instancetype)initWithStyle:(UITableViewCellStyle)style reuseIdentifier:(NSString *)identifier
{
    self = [super initWithStyle:style reuseIdentifier:identifier];
    if (self) {
        self.selectionStyle = UITableViewCellSelectionStyleNone;
        _scroll = [[UIScrollView alloc] init];
        _scroll.showsHorizontalScrollIndicator = false;
        _scroll.showsVerticalScrollIndicator = false;
        _scroll.alwaysBounceVertical = false;
        _scroll.directionalLockEnabled = true;
        _scroll.scrollsToTop = false;
        _scroll.backgroundColor = [UIColor clearColor];
        [self.contentView addSubview:_scroll];
        _cards = [NSMutableArray array];
        _covers = [NSMutableArray array];
    }
    return self;
}

- (void)setTitles:(NSArray *)titles subtitles:(NSArray *)subtitles textColor:(UIColor *)textColor secondaryColor:(UIColor *)secondaryColor
{
    _artworkKeys = nil;
    for (UIView *card in _cards) [card removeFromSuperview];
    [_cards removeAllObjects];
    [_covers removeAllObjects];
    bool listStyle = [TGPresentation glossyMessagesStyle];
    for (NSUInteger i = 0; i < titles.count; i++) {
        UIControl *card = [[UIControl alloc] initWithFrame:CGRectMake(OGMusicCardSpacing + i * (OGMusicCardSide + OGMusicCardSpacing), 10, OGMusicCardSide, OGMusicCarouselHeight - 20)];
        card.tag = (NSInteger)i;
        [card addTarget:self action:@selector(cardPressed:) forControlEvents:UIControlEventTouchUpInside];
        UIImageView *cover = [[UIImageView alloc] initWithFrame:CGRectMake(0, 0, OGMusicCardSide, OGMusicCardSide)];
        cover.clipsToBounds = true;
        if (listStyle) {
            cover.layer.borderWidth = TGScreenPixel;
            cover.layer.borderColor = UIColorRGBA(0x000000, 0.35f).CGColor;
        } else
            cover.layer.cornerRadius = OGMusicMaterial() ? 24 : 6;
        cover.userInteractionEnabled = false;
        [card addSubview:cover];
        UILabel *title = [[UILabel alloc] initWithFrame:CGRectMake(0, OGMusicCardSide + 7, OGMusicCardSide, 19)];
        title.font = listStyle ? [UIFont boldSystemFontOfSize:14] : TGBoldSystemFontOfSize(14);
        title.textColor = textColor;
        title.text = titles[i];
        UILabel *subtitle = [[UILabel alloc] initWithFrame:CGRectMake(0, OGMusicCardSide + 26, OGMusicCardSide, 17)];
        subtitle.font = TGSystemFontOfSize(13);
        subtitle.textColor = secondaryColor;
        subtitle.text = subtitles[i];
        for (UILabel *label in @[title, subtitle]) {
            label.backgroundColor = [UIColor clearColor];
            label.userInteractionEnabled = false;
            [card addSubview:label];
        }
        [_scroll addSubview:card];
        [_cards addObject:card];
        [_covers addObject:cover];
    }
    _scroll.contentSize = CGSizeMake(OGMusicCardSpacing + titles.count * (OGMusicCardSide + OGMusicCardSpacing), 0);
    _scroll.contentOffset = CGPointZero;
}

- (void)setCover:(UIImage *)cover atIndex:(NSUInteger)index placeholderColor:(UIColor *)color
{
    if (index >= _covers.count) return;
    UIImageView *view = _covers[index];
    view.image = cover ?: TGImageNamed(@"MusicPlayerSmallAlbumArtPlaceholder");
    view.contentMode = cover ? UIViewContentModeScaleAspectFill : UIViewContentModeCenter;
    view.backgroundColor = cover ? nil : color;
}

- (void)cardPressed:(UIControl *)card
{
    if (_cardSelected) _cardSelected((NSUInteger)card.tag);
}

- (void)layoutSubviews
{
    [super layoutSubviews];
    _scroll.frame = self.contentView.bounds;
}

@end

@interface OGMusicShortcutsCell : UITableViewCell
@property (nonatomic, copy) void (^shortcutSelected)(NSUInteger index);
- (void)setTitles:(NSArray *)titles icons:(NSArray *)icons textColor:(UIColor *)textColor background:(UIColor *)background;
@end

@implementation OGMusicShortcutsCell
{
    NSMutableArray *_chips;
}

- (instancetype)initWithStyle:(UITableViewCellStyle)style reuseIdentifier:(NSString *)identifier
{
    self = [super initWithStyle:style reuseIdentifier:identifier];
    if (self) {
        self.selectionStyle = UITableViewCellSelectionStyleNone;
        _chips = [NSMutableArray array];
    }
    return self;
}

- (void)setTitles:(NSArray *)titles icons:(NSArray *)icons textColor:(UIColor *)textColor background:(UIColor *)background
{
    for (UIView *chip in _chips) [chip removeFromSuperview];
    [_chips removeAllObjects];
    for (NSUInteger i = 0; i < titles.count; i++) {
        UIControl *chip = [[UIControl alloc] init];
        chip.tag = (NSInteger)i;
        chip.backgroundColor = background;
        chip.layer.cornerRadius = OGMusicMaterial() ? (OGMusicMaterialShortcutsHeight - 20) / 2 : 10;
        chip.isAccessibilityElement = true;
        chip.accessibilityLabel = titles[i];
        [chip addTarget:self action:@selector(chipPressed:) forControlEvents:UIControlEventTouchUpInside];
        [chip addTarget:self action:@selector(chipHighlighted:) forControlEvents:UIControlEventTouchDown | UIControlEventTouchDragEnter];
        [chip addTarget:self action:@selector(chipReleased:) forControlEvents:UIControlEventTouchUpInside | UIControlEventTouchUpOutside | UIControlEventTouchDragExit | UIControlEventTouchCancel];
        UIImageView *icon = [[UIImageView alloc] initWithImage:i < icons.count ? icons[i] : nil];
        icon.contentMode = UIViewContentModeCenter;
        icon.userInteractionEnabled = false;
        [chip addSubview:icon];
        UILabel *title = [[UILabel alloc] init];
        title.backgroundColor = [UIColor clearColor];
        title.font = TGMediumSystemFontOfSize(13);
        title.textColor = textColor;
        title.textAlignment = NSTextAlignmentCenter;
        title.adjustsFontSizeToFitWidth = true;
        title.text = titles[i];
        title.userInteractionEnabled = false;
        [chip addSubview:title];
        [_chips addObject:chip];
        [self.contentView addSubview:chip];
    }
    [self setNeedsLayout];
}

- (void)chipHighlighted:(UIControl *)chip
{
    chip.alpha = 0.55f;
}

- (void)chipReleased:(UIControl *)chip
{
    [UIView animateWithDuration:0.2 animations:^{
        chip.alpha = 1.0f;
    }];
}

- (void)chipPressed:(UIControl *)chip
{
    if (_shortcutSelected) _shortcutSelected((NSUInteger)chip.tag);
}

- (void)layoutSubviews
{
    [super layoutSubviews];
    if (!_chips.count) return;
    CGSize size = self.contentView.bounds.size;
    CGFloat spacing = 8;
    CGFloat width = floor((size.width - 24 - spacing * (_chips.count - 1)) / _chips.count);
    CGFloat height = size.height - 20;
    for (NSUInteger i = 0; i < _chips.count; i++) {
        UIControl *chip = _chips[i];
        chip.frame = CGRectMake(12 + i * (width + spacing), 10, width, height);
        UIView *icon = chip.subviews[0];
        UIView *title = chip.subviews[1];
        if (OGMusicMaterial()) {
            CGFloat textWidth = MIN(width - 16 - OGMusicShortcutIconSide - 4, ceil([title sizeThatFits:CGSizeMake(CGFLOAT_MAX, height)].width));
            CGFloat x = floor((width - OGMusicShortcutIconSide - 4 - textWidth) / 2);
            icon.frame = CGRectMake(x, floor((height - OGMusicShortcutIconSide) / 2), OGMusicShortcutIconSide, OGMusicShortcutIconSide);
            title.frame = CGRectMake(CGRectGetMaxX(icon.frame) + 4, 0, textWidth, height);
            continue;
        }
        icon.frame = CGRectMake(0, 9, width, OGMusicShortcutIconSide);
        title.frame = CGRectMake(4, height - 27, width - 8, 18);
    }
}

@end

@interface OGMusicHeroCell : UITableViewCell
@property (nonatomic, copy) NSString *artworkKey;
@property (nonatomic, copy) void (^playPressed)(void);
- (void)setTitle:(NSString *)title subtitle:(NSString *)subtitle colors:(TGPresentationPallete *)colors;
- (void)setCover:(UIImage *)cover placeholderColor:(UIColor *)color;
@end

@implementation OGMusicHeroCell
{
    UIView *_card;
    UIImageView *_art;
    UILabel *_name;
    UILabel *_detail;
    UIButton *_play;
}

- (instancetype)initWithStyle:(UITableViewCellStyle)style reuseIdentifier:(NSString *)identifier
{
    self = [super initWithStyle:style reuseIdentifier:identifier];
    if (self) {
        _card = [[UIView alloc] init];
        _card.layer.cornerRadius = 28;
        _card.userInteractionEnabled = false;
        [self.contentView addSubview:_card];
        _art = [[UIImageView alloc] init];
        _art.clipsToBounds = true;
        [self.contentView addSubview:_art];
        _name = [[UILabel alloc] init];
        _name.font = TGBoldSystemFontOfSize(OGMusicMaterialCompact() ? 17 : 20);
        _name.numberOfLines = 2;
        _detail = [[UILabel alloc] init];
        _detail.font = TGSystemFontOfSize(14);
        for (UILabel *label in @[_name, _detail]) {
            label.backgroundColor = [UIColor clearColor];
            [self.contentView addSubview:label];
        }
        _play = [UIButton buttonWithType:UIButtonTypeCustom];
        [_play setTitle:TGLocalized(@"OnegramMusic.Play") forState:UIControlStateNormal];
        [_play addTarget:self action:@selector(playPressedEvent) forControlEvents:UIControlEventTouchUpInside];
        [self.contentView addSubview:_play];
    }
    return self;
}

- (void)playPressedEvent
{
    if (_playPressed) _playPressed();
}

- (void)setTitle:(NSString *)title subtitle:(NSString *)subtitle colors:(TGPresentationPallete *)colors
{
    _card.backgroundColor = colors.accentContainerColor;
    _name.text = title;
    _name.textColor = colors.accentContainerTextColor;
    _detail.text = subtitle;
    _detail.textColor = [colors.accentContainerTextColor colorWithAlphaComponent:0.75f];
    OGMusicStylePill(_play, OGMusicPlayGlyph(false, 18, colors.accentContrastColor), colors.accentColor, colors.accentContrastColor);
    [self setNeedsLayout];
}

- (void)setCover:(UIImage *)cover placeholderColor:(UIColor *)color
{
    _art.image = cover ?: TGImageNamed(@"MusicPlayerSmallAlbumArtPlaceholder");
    _art.contentMode = cover ? UIViewContentModeScaleAspectFill : UIViewContentModeCenter;
    _art.backgroundColor = cover ? nil : color;
}

- (void)layoutSubviews
{
    [super layoutSubviews];
    CGFloat inset = OGMusicMaterialInset();
    CGRect card = CGRectMake(inset, 0, self.contentView.bounds.size.width - inset * 2, self.contentView.bounds.size.height - 8);
    _card.frame = card;
    CGFloat padding = OGMusicMaterialCompact() ? 12 : 20;
    CGFloat side = card.size.height - padding * 2;
    _art.frame = CGRectMake(CGRectGetMaxX(card) - padding - side, padding, side, side);
    OGPlatformApplyScallopedMask(_art.layer);
    CGFloat left = inset + (OGMusicMaterialCompact() ? 16 : 20);
    CGFloat width = MAX(0, _art.frame.origin.x - 12 - left);
    CGFloat buttonHeight = OGMusicMaterialCompact() ? 36 : 44;
    CGFloat nameHeight = MIN(ceil([_name sizeThatFits:CGSizeMake(width, CGFLOAT_MAX)].height), ceil(OGPlatformFontLineHeight(_name.font) * (OGMusicMaterialCompact() ? 1 : 2)));
    _name.frame = CGRectMake(left, padding, width, nameHeight);
    _detail.frame = CGRectMake(left, CGRectGetMaxY(_name.frame) + 2, width, ceil(OGPlatformFontLineHeight(_detail.font)));
    CGFloat buttonWidth = MIN(width, ceil([_play sizeThatFits:CGSizeMake(CGFLOAT_MAX, buttonHeight)].width) + 36);
    _play.frame = CGRectMake(left, card.size.height - padding - buttonHeight, buttonWidth, buttonHeight);
    _play.layer.cornerRadius = buttonHeight / 2;
}

@end

@interface OGMusicBrowserController () <UITableViewDataSource, UITableViewDelegate, UITextFieldDelegate, TGMaterialNavigationPage>
{
    TGPresentation *_presentation;
    OGRuTracker *_client;
    NSMutableDictionary *_albums;
    OGMusicScreen _screen;
    UITableView *_table;
    UITextField *_field;
    UILabel *_notice;
    TGActivityIndicatorView *_spinner;
    UIButton *_play;
    UIButton *_like;
    UIButton *_more;
    UIImageView *_saveStatus;
    NSArray *_artists;
    NSArray *_releases;
    NSArray *_hits;
    NSArray *_sources;
    OGRuTrackerArtist *_artist;
    NSArray *_downloads;
    NSArray *_sections;
    OGRuTrackerTopic *_topic;
    OGTorrentAlbum *_album;
    NSMutableDictionary *_savedFiles;
    NSString *_playingKey;
    id _playingItemKey;
    NSString *_playingTrackKey;
    bool _paused;
    bool _preparing;
    bool _closing;
    NSUInteger _queryGeneration;
    NSString *_lastQuery;
    NSUInteger _searchRefreshes;
    SMetaDisposable *_request;
    SMetaDisposable *_albumRequest;
    SMetaDisposable *_status;
    SDisposableSet *_artwork;
    UIImage *_savedIcon;
    UIImage *_albumSavedIcon;
    UIImage *_moreIcon;
    UIImage *_albumMoreIcon;
    UIImage *_albumLikeIcon;
    UIImage *_albumLikedIcon;
    NSArray *_shortcutIcons;
    NSArray *_shortcutHighlightedIcons;
    UIImageView *_searchBar;
    UIImage *_playIcon;
    UIImage *_pauseIcon;
    CGFloat _headerWidth;
    NSString *_initialQuery;
    NSArray *_libraryItems;
    NSArray *_shownItems;
    NSDictionary *_addedDates;
    NSDictionary *_chatTracks;
    OGMusicSort _sort;
    NSMutableSet *_thumbnailRequests;
    bool _libraryReloadScheduled;
    bool _libraryEditing;
    bool _libraryNeedsReload;
    NSUInteger _libraryGeneration;
    OGMusicMiniPlayer *_miniPlayer;
#if ONEGRAM_MATERIAL
    TGMaterialMusicPlayerMiniView *_floatingPlayer;
    bool _floatingPlayerCovered;
    UIColor *_coverSeed;
    UIImage *_seededCover;
#endif
    bool _tab;
    bool _focusSearch;
    NSArray *_recentReleases;
    NSArray *_likedReleases;
    NSArray *_likedTracks;
    NSArray *_historyTracks;
    NSArray *_savedEditions;
    TGPresentation *_basePresentation;
    UIButton *_save;
}
@end

@implementation OGMusicBrowserController

+ (void)presentTrackVersionsFromView:(UIView *)view rect:(CGRect)rect
{
    OGMusicVersionsMenu *menu = [[OGMusicVersionsMenu alloc] initWithActions:@[] style:[TGMessageContextMenu currentStyle] sourceRect:CGRectZero previewImage:nil backgroundImage:nil];
    [menu showFromView:view rect:rect];
}

+ (void)presentFromController:(UIViewController *)controller
{
    [self presentFromController:controller query:nil];
}

+ (void)presentFromController:(UIViewController *)controller query:(NSString *)query
{
    UIViewController *host = controller.navigationController ?: controller;
    if (!host.isViewLoaded || !host.view.window) return;
#if __IPHONE_OS_VERSION_MAX_ALLOWED >= 50000
    if (iosMajorVersion() >= 5 && host.presentedViewController != nil) return;
#endif
#if __IPHONE_OS_VERSION_MIN_REQUIRED < 50000
    if (iosMajorVersion() < 5 && host.modalViewController != nil) return;
#endif
    if ([host isKindOfClass:[UINavigationController class]]) {
        UINavigationController *navigation = (UINavigationController *)host;
        OGMusicBrowserController *search = navigation.viewControllers.firstObject;
        if ([search isKindOfClass:[OGMusicBrowserController class]] && search->_screen == OGMusicSearch) {
            if (search->_closing) return;
            if (navigation.topViewController != search)
                [navigation popToRootViewControllerAnimated:YES];
            if (query.length) {
                search->_field.text = query;
                [search searchNow];
            }
            return;
        }
    }
    OGMusicBrowserController *browser = [[self alloc] initWithClient:[[OGRuTracker alloc] init] albums:[NSMutableDictionary dictionary] screen:OGMusicSearch];
    browser->_initialQuery = query;
    TGNavigationController *nav = [TGNavigationController navigationControllerWithControllers:@[browser]];
    TGPresentViewController(host, nav, true, nil);
}

+ (OGMusicBrowserController *)tabController
{
    OGMusicBrowserController *browser = [[self alloc] initWithClient:[[OGRuTracker alloc] init] albums:[NSMutableDictionary dictionary] screen:OGMusicHome];
    browser->_tab = true;
    return browser;
}

+ (bool)musicTabVisibleInNavigationController:(UINavigationController *)navigation
{
    UIViewController *top = navigation.topViewController;
    if ([top isKindOfClass:[UITabBarController class]])
        top = [(UITabBarController *)top selectedViewController];
    return [top isKindOfClass:[OGMusicBrowserController class]] && ((OGMusicBrowserController *)top)->_tab;
}

- (void)showQuery:(NSString *)query
{
    if (_screen == OGMusicHome && self.isViewLoaded) {
        [self openPerformer:query];
        return;
    }
    if (!self.isViewLoaded) {
        _initialQuery = query;
        return;
    }
    if (![self frontmost])
        [self.navigationController popToRootViewControllerAnimated:true];
    if (!query.length) return;
    _field.text = query;
    [self searchNow];
}

- (bool)suppressesNavigationMusicPlayer
{
    return true;
}

- (bool)frontmost
{
    UIViewController *top = self.navigationController.topViewController;
    return !_closing && self.view.window && (top == self || (top != nil && top == self.parentViewController));
}

- (void)openPlayer
{
    if ([self frontmost]) [TGMusicPlayerController presentFromNavigationController:self.navigationController presentation:_presentation];
}

- (instancetype)initWithClient:(OGRuTracker *)client albums:(NSMutableDictionary *)albums screen:(OGMusicScreen)screen
{
    self = [super init];
    if (self) {
        self.automaticallyManageScrollViewInsets = false;
        _presentation = TGPresentation.current;
        _basePresentation = _presentation;
        _client = client;
        _albums = albums;
        _screen = screen;
        _savedFiles = [NSMutableDictionary dictionary];
        _request = [[SMetaDisposable alloc] init];
        _albumRequest = [[SMetaDisposable alloc] init];
        _status = [[SMetaDisposable alloc] init];
        _artwork = [[SDisposableSet alloc] init];
        _thumbnailRequests = [NSMutableSet set];
        [self loadIcons];
        [self setTitleText:TGLocalized(@"OnegramMusic.Title")];
        if (screen == OGMusicSearch) {
            [self setLeftBarButtonItem:[[UIBarButtonItem alloc] initWithTitle:TGLocalized(@"Common.Done") style:UIBarButtonItemStyleDone target:self action:@selector(done)]];
        }
        if (screen == OGMusicSongs) self.title = TGLocalized(@"OnegramMusic.Songs");
        if (screen == OGMusicAlbums) self.title = TGLocalized(@"OnegramMusic.Albums");
        if (screen == OGMusicLiked) self.title = TGLocalized(@"OnegramMusic.Liked");
        if (screen == OGMusicHistory) self.title = TGLocalized(@"OnegramMusic.History");
        if (screen == OGMusicLibrary) {
            self.title = TGLocalized(@"OnegramMusic.Library");
            NSNumber *sort = [[NSUserDefaults standardUserDefaults] objectForKey:OGMusicLibrarySortKey];
            _sort = sort.intValue >= OGMusicSortRecent && sort.intValue <= OGMusicSortArtist ? (OGMusicSort)sort.intValue : OGMusicSortRecent;
            [self setRightBarButtonItem:[[UIBarButtonItem alloc] initWithTitle:OGMusicSortName(_sort) style:UIBarButtonItemStylePlain target:self action:@selector(sortPressed)]];
        }
        [[NSNotificationCenter defaultCenter] addObserver:self selector:@selector(savesChanged:) name:OGTorrentAlbumSavesChanged object:nil];
        [[NSNotificationCenter defaultCenter] addObserver:self selector:@selector(trackArtworkLoaded:) name:OGMusicTrackArtworkLoaded object:nil];
        [[NSNotificationCenter defaultCenter] addObserver:self selector:@selector(collectionChanged) name:OGMusicCollectionChanged object:nil];
    }
    return self;
}

- (NSArray *)shortcutIconsWithColor:(UIColor *)color
{
    return @[OGMusicGlyph(OGMusicGlyphLiked, OGMusicShortcutIconSide, color), OGMusicGlyph(OGMusicGlyphDownloads, OGMusicShortcutIconSide, color), OGMusicGlyph(OGMusicGlyphHistory, OGMusicShortcutIconSide, color)];
}

- (NSArray *)shortcutTitles
{
    return @[TGLocalized(@"OnegramMusic.Liked"), TGLocalized(@"OnegramMusic.Library"), TGLocalized(@"OnegramMusic.History")];
}

- (void)openShortcut:(NSUInteger)index
{
    if (index == 1) [self library];
    else [self openCollection:index == 0 ? OGMusicLiked : OGMusicHistory];
}

- (void)loadIcons
{
    TGPresentationPallete *colors = _presentation.pallete;
    if (_screen == OGMusicHome) {
        UIBarButtonItem *button;
        if (OGMusicMaterial()) {
            OGMaterialNavigationButton *control = [[OGMaterialNavigationButton alloc] initWithFrame:CGRectZero];
            [control setImage:OGMaterialSearchImage([TGMaterialDesign controlColorForPallete:colors]) forState:UIControlStateNormal];
            control.accessibilityLabel = TGLocalized(@"Common.Search");
            [control addTarget:self action:@selector(openSearch) forControlEvents:UIControlEventTouchUpInside];
            [self setRightBarButtonItem:[[UIBarButtonItem alloc] initWithCustomView:control]];
        } else if ([TGPresentation glossyMessagesStyle]) {
            UIButton *control = [TGGlossyMessagesStyle navigationButtonWithImage:OGMusicGlyph(OGMusicGlyphSearch, OGMusicSearchIconSide, [TGGlossyMessagesStyle navigationTextColor])];
            control.accessibilityLabel = TGLocalized(@"Common.Search");
            [control addTarget:self action:@selector(openSearch) forControlEvents:UIControlEventTouchUpInside];
            button = [[UIBarButtonItem alloc] initWithCustomView:control];
        } else {
            button = [[UIBarButtonItem alloc] initWithImage:[TGPresentationAssets chatTitleSearchIcon:_presentation.navigationBarPallete.tintColor] style:UIBarButtonItemStylePlain target:self action:@selector(openSearch)];
            button.accessibilityLabel = TGLocalized(@"Common.Search");
        }
        if (button) [self setLeftBarButtonItem:button];
    }
    _savedIcon = OGMusicIcon(OGMusicIconSaved, OGMusicStatusIconSide, colors.accentColor, colors.accentContrastColor);
    _albumSavedIcon = OGMusicIcon(OGMusicIconSaved, OGMusicSaveIconSide, colors.accentColor, colors.accentContrastColor);
    _moreIcon = OGMusicGlyph(OGMusicGlyphMore, OGMusicSaveIconSide, colors.secondaryTextColor);
    _albumMoreIcon = OGMusicGlyph(OGMusicGlyphMore, OGMusicAlbumSaveIconSide, colors.accentColor);
    _albumLikeIcon = OGMusicGlyph(OGMusicGlyphLike, OGMusicAlbumSaveIconSide, colors.accentColor);
    _albumLikedIcon = OGMusicGlyph(OGMusicGlyphLiked, OGMusicAlbumSaveIconSide, colors.accentColor);
    bool listStyle = [TGPresentation glossyMessagesStyle];
    _shortcutIcons = [self shortcutIconsWithColor:listStyle ? colors.textColor : colors.accentColor];
    _shortcutHighlightedIcons = listStyle ? [self shortcutIconsWithColor:[UIColor whiteColor]] : nil;
    _playIcon = OGMusicIcon(OGMusicIconPlay, OGMusicPlayIconSide, colors.accentColor, colors.accentContrastColor);
    _pauseIcon = OGMusicIcon(OGMusicIconPause, OGMusicPlayIconSide, colors.accentColor, colors.accentContrastColor);
}

- (void)setPresentation:(TGPresentation *)presentation
{
    if (presentation == nil || presentation == _presentation || presentation == _basePresentation) return;
    _basePresentation = presentation;
#if ONEGRAM_MATERIAL
    presentation = [self coverPresentationWithBase:presentation];
#endif
    [self showPresentation:presentation];
}

#if ONEGRAM_MATERIAL
- (TGPresentation *)coverPresentationWithBase:(TGPresentation *)base
{
    if (!_coverSeed) return base;
    TGPresentationPallete *pallete = [TGMaterialColors palleteWithSeedColor:_coverSeed basePallete:base.pallete];
    return pallete == base.pallete ? base : [TGPresentation presentationWithPallete:pallete];
}

- (void)loadCoverColors:(UIImage *)cover
{
    if (!OGMusicMaterial() || !cover || cover == _seededCover) return;
    _seededCover = cover;
    __weak OGMusicBrowserController *weakSelf = self;
    [TGMaterialColors loadSeedsForImage:cover completion:^(NSArray *seeds) {
        OGMusicBrowserController *owner = weakSelf;
        if (!owner || !seeds.count || owner->_seededCover != cover || [owner->_coverSeed isEqual:seeds[0]]) return;
        owner->_coverSeed = seeds[0];
        [owner showPresentation:[owner coverPresentationWithBase:owner->_basePresentation ?: owner->_presentation]];
    }];
}
#endif

- (TGPresentationPallete *)materialNavigationPagePallete
{
    return _presentation.pallete;
}

- (UIColor *)materialNavigationEdgeColor
{
    return nil;
}

- (void)showPresentation:(TGPresentation *)presentation
{
    _presentation = presentation;
    [self.navigationController.navigationBar setNeedsLayout];
    [self loadIcons];
    if (!self.isViewLoaded) return;
    [self applyPresentation];
    [self installMiniPlayer];
#if ONEGRAM_MATERIAL
    [_floatingPlayer setPresentation:presentation];
#endif
    _headerWidth = 0;
    [self layoutContent];
    [_table reloadData];
}

- (void)applyPresentation
{
    TGPresentationPallete *colors = _presentation.pallete;
    self.view.backgroundColor = OGMusicPageColor(colors);
    _table.backgroundColor = OGMusicPageColor(colors);
    _notice.textColor = colors.secondaryTextColor;
    _spinner.activityIndicatorViewStyle = colors.isDark ? UIActivityIndicatorViewStyleWhite : UIActivityIndicatorViewStyleGray;
    if (_field) [self styleField:_field placeholder:_screen == OGMusicLibrary ? TGLocalized(@"OnegramMusic.LibraryQuery") : TGLocalized(@"OnegramMusic.Query")];
}

- (void)installMiniPlayer
{
    [_miniPlayer removeFromSuperview];
    _miniPlayer = [[OGMusicMiniPlayer alloc] initWithPresentation:_presentation];
    __weak OGMusicBrowserController *weakOwner = self;
    _miniPlayer.openPressed = ^{
        [weakOwner openPlayer];
    };
    _miniPlayer.visibilityChanged = ^(__unused bool visible) {
        OGMusicBrowserController *owner = weakOwner;
        if (!owner) return;
        [UIView animateWithDuration:0.2 animations:^{
            [owner layoutContent];
        }];
    };
    [self.view addSubview:_miniPlayer];
}

#if ONEGRAM_MATERIAL
- (void)installFloatingPlayerForStatus:(TGMusicPlayerStatus *)status animated:(bool)animated
{
    if (_screen == OGMusicHome || _floatingPlayer || ![TGMaterialMusicPlayerMiniView handlesStatus:status]) return;
    _floatingPlayer = [[TGMaterialMusicPlayerMiniView alloc] initWithPresentation:_presentation];
    if (!animated) [_floatingPlayer setStatus:status];
    __weak OGMusicBrowserController *weakOwner = self;
    _floatingPlayer.openPressed = ^{
        OGMusicBrowserController *owner = weakOwner;
        if ([owner frontmost])
            [TGMusicPlayerController presentFromNavigationController:owner.navigationController presentation:owner->_presentation transitionSource:owner->_floatingPlayer];
    };
    _floatingPlayer.visibilityChanged = ^(__unused bool visible) {
        OGMusicBrowserController *owner = weakOwner;
        if (!owner) return;
        [UIView animateWithDuration:0.2 animations:^{
            [owner layoutContent];
        }];
    };
    [self.view addSubview:_floatingPlayer];
    [self layoutContent];
}
#endif

- (CGFloat)layoutFloatingPlayerInFrame:(CGRect)frame
{
#if ONEGRAM_MATERIAL
    if (_screen == OGMusicHome) return [TGMainTabsController accessoryBottomInset];
    if (!_floatingPlayer) return 0;
    CGFloat height = [TGMaterialMusicPlayerMiniView reservedHeight];
    _floatingPlayer.frame = CGRectMake(frame.origin.x, CGRectGetMaxY(frame) - height, frame.size.width, [TGMaterialMusicPlayerMiniView cardHeight]);
    bool covered = self.controllerInset.bottom > self.controllerSafeAreaInset.bottom + FLT_EPSILON;
    if (_floatingPlayerCovered != covered) {
        _floatingPlayerCovered = covered;
        [_floatingPlayer setHostFactor:covered ? 0 : 1];
    }
    return _floatingPlayer.visible && !covered ? height : 0;
#else
    return 0;
#endif
}

- (void)dealloc
{
    [[NSNotificationCenter defaultCenter] removeObserver:self];
    [_artwork dispose];
    [_request dispose];
    [_albumRequest dispose];
    [_status dispose];
    _table.delegate = nil;
    _table.dataSource = nil;
    _field.delegate = nil;
}

- (void)done
{
    UINavigationController *nav = self.navigationController;
    if (_closing || nav.topViewController != self) return;
    _closing = true;
    _queryGeneration++;
    _lastQuery = nil;
    [self.view endEditing:YES];
    [_request dispose];
    [_albumRequest dispose];
    [_artwork dispose];
    [_status dispose];
    TGDismissViewController(nav, YES, nil);
}

- (OGMusicBrowserController *)child:(OGMusicScreen)screen
{
    OGMusicBrowserController *child = [[OGMusicBrowserController alloc] initWithClient:_client albums:_albums screen:screen];
    child->_tab = _tab;
    return child;
}

- (void)openCollection:(OGMusicScreen)screen
{
    [_field resignFirstResponder];
    [self.navigationController pushViewController:[self child:screen] animated:YES];
}

- (void)library
{
    [_field resignFirstResponder];
    [self.navigationController pushViewController:[self child:OGMusicLibrary] animated:YES];
}

- (void)styleField:(UITextField *)field placeholder:(NSString *)placeholder
{
    TGPresentationPallete *colors = _presentation.pallete;
    bool listStyle = [TGPresentation glossyMessagesStyle];
    field.background = listStyle ? [TGGlossyMessagesStyle searchFieldImage] : nil;
    field.backgroundColor = listStyle ? [UIColor clearColor] : (OGMusicMaterial() ? colors.collectionMenuCellBackgroundColor : colors.searchBarBackgroundColor);
    field.textColor = colors.searchBarTextColor;
    field.keyboardAppearance = colors.isDark ? UIKeyboardAppearanceAlert : UIKeyboardAppearanceDefault;
    UIImageView *icon = [[UIImageView alloc] initWithImage:listStyle ? [TGGlossyMessagesStyle searchIconImage] : TGTintedImage(TGImageNamed(@"SearchBarIcon.png"), colors.searchBarPlaceholderColor)];
    icon.contentMode = UIViewContentModeCenter;
    icon.frame = listStyle ? CGRectMake(0, 0, 28, 30) : CGRectMake(0, 0, 32, 32);
    field.leftView = icon;
#if __IPHONE_OS_VERSION_MAX_ALLOWED >= 60000
    if (iosMajorVersion() >= 6)
        field.attributedPlaceholder = [[NSAttributedString alloc] initWithString:placeholder attributes:@{NSForegroundColorAttributeName: colors.searchBarPlaceholderColor}];
    else
#endif
        field.placeholder = placeholder;
}

- (void)installSearchField
{
    if ([TGPresentation glossyMessagesStyle]) {
        _searchBar = [[UIImageView alloc] initWithImage:[TGGlossyMessagesStyle searchBarImageForSize:CGSizeMake(1, OGMusicSearchBarHeight)]];
        [self.view addSubview:_searchBar];
    }
    [self.view addSubview:_field];
}

- (UITextField *)searchFieldWithPlaceholder:(NSString *)placeholder
{
    UITextField *field = [[UITextField alloc] init];
    bool listStyle = [TGPresentation glossyMessagesStyle];
    field.font = listStyle ? [UIFont systemFontOfSize:14] : TGSystemFontOfSize(16);
    field.contentVerticalAlignment = UIControlContentVerticalAlignmentCenter;
    field.layer.cornerRadius = listStyle ? 0 : (OGMusicMaterial() ? 18 : 8);
    field.leftViewMode = UITextFieldViewModeAlways;
    field.clearButtonMode = UITextFieldViewModeWhileEditing;
    [self styleField:field placeholder:placeholder];
    field.returnKeyType = UIReturnKeySearch;
    field.autocorrectionType = UITextAutocorrectionTypeNo;
    field.delegate = self;
    [field addTarget:self action:@selector(queryChanged) forControlEvents:UIControlEventEditingChanged];
    return field;
}

- (void)loadView
{
    [super loadView];
    TGPresentationPallete *colors = _presentation.pallete;
    _table = [[UITableView alloc] initWithFrame:self.view.bounds style:UITableViewStylePlain];
    if ([TGPresentation glossyMessagesStyle]) {
        _table.separatorColor = colors.separatorColor;
        if (iosMajorVersion() >= 7) _table.separatorInset = UIEdgeInsetsZero;
    } else
        _table.separatorStyle = UITableViewCellSeparatorStyleNone;
    _table.dataSource = self;
    _table.delegate = self;
    _table.rowHeight = OGMusicTrackRowHeight + OGMusicRowGap();
    _table.tableFooterView = [[UIView alloc] initWithFrame:CGRectMake(0, 0, 1, 16)];
    [self.view addSubview:_table];
    _notice = [[UILabel alloc] init];
    _notice.numberOfLines = 0;
    _notice.backgroundColor = [UIColor clearColor];
    _notice.font = TGSystemFontOfSize(14);
    _notice.textAlignment = NSTextAlignmentCenter;
    _notice.userInteractionEnabled = false;
    [self.view addSubview:_notice];
    _spinner = [[TGActivityIndicatorView alloc] initWithActivityIndicatorStyle:colors.isDark ? UIActivityIndicatorViewStyleWhite : UIActivityIndicatorViewStyleGray];
    _spinner.hidesWhenStopped = true;
    [self.view addSubview:_spinner];
    [self installMiniPlayer];
#if ONEGRAM_MATERIAL
    [self installFloatingPlayerForStatus:[OGMusicCollection playingStatus] animated:false];
#endif
    if (_screen == OGMusicHome) {
        [self loadHome];
    } else if (_screen == OGMusicSearch) {
        _field = [self searchFieldWithPlaceholder:TGLocalized(@"OnegramMusic.Query")];
        [self installSearchField];
        [self loadHome];
        if (_initialQuery.length != 0) {
            _field.text = _initialQuery;
            [self searchNow];
        }
    } else if (_screen == OGMusicArtist) {
        self.title = _artist.name;
        [self loadArtist];
    } else if (_screen == OGMusicRelease) {
        [self buildSections];
        [self loadDetails];
        [self requestCover:_topic];
    } else if (_screen == OGMusicLibrary) {
        _field = [self searchFieldWithPlaceholder:TGLocalized(@"OnegramMusic.LibraryQuery")];
        _field.returnKeyType = UIReturnKeyDone;
        [self installSearchField];
        [self loadDownloads];
    } else if (_screen == OGMusicLiked || _screen == OGMusicHistory) {
        [self loadCollection];
    }
    [self applyPresentation];
    __weak OGMusicBrowserController *weakSelf = self;
    [_status setDisposable:[[TGTelegraphInstance.musicPlayer.playingStatus deliverOn:[SQueue mainQueue]] startWithNext:^(TGMusicPlayerStatus *status) {
        OGMusicBrowserController *owner = weakSelf;
        if (owner) [owner playerChanged:status];
    }]];
    [self layoutContent];
}

- (void)viewWillAppear:(BOOL)animated
{
    [super viewWillAppear:animated];
    if (_screen == OGMusicLibrary && _downloads) [self loadDownloads];
    if (_screen != OGMusicLibrary) [self refreshSaveProgress];
}

- (void)viewDidAppear:(BOOL)animated
{
    [super viewDidAppear:animated];
    if (_screen == OGMusicHome && _initialQuery.length) {
        [self openPerformer:_initialQuery];
        _initialQuery = nil;
    } else if (_focusSearch) {
        _focusSearch = false;
        [_field becomeFirstResponder];
    }
}

- (void)viewWillDisappear:(BOOL)animated
{
    [_field resignFirstResponder];
    [super viewWillDisappear:animated];
}

- (void)controllerInsetUpdated:(UIEdgeInsets)previousInset
{
    [super controllerInsetUpdated:previousInset];
    [self layoutContent];
}

- (void)viewDidLayoutSubviews
{
    if (iosMajorVersion() >= 5) [super viewDidLayoutSubviews];
    [self layoutContent];
}

- (void)layoutContent
{
    if (!_notice) return;
    CGRect frame = UIEdgeInsetsInsetRect(self.view.bounds, self.controllerInset);
    CGFloat w = frame.size.width;
    CGFloat playerHeight = [OGMusicMiniPlayer height];
    if (_miniPlayer.visible) {
        frame.size.height -= playerHeight;
        _miniPlayer.frame = CGRectMake(frame.origin.x, CGRectGetMaxY(frame), w, playerHeight);
    } else
        _miniPlayer.frame = CGRectMake(frame.origin.x, CGRectGetMaxY(frame) - playerHeight, w, playerHeight);
    CGFloat floatingHeight = [self layoutFloatingPlayerInFrame:frame];
    if (_screen != OGMusicHome) frame.size.height -= floatingHeight;
    if (_searchBar) {
        _searchBar.frame = CGRectMake(frame.origin.x, frame.origin.y, w, OGMusicSearchBarHeight);
        _field.frame = CGRectMake(frame.origin.x + 5, frame.origin.y + 7, w - 10, 30);
        frame.origin.y += OGMusicSearchBarHeight;
        frame.size.height -= OGMusicSearchBarHeight;
    } else if (_field) {
        _field.frame = CGRectMake(frame.origin.x + 12, frame.origin.y + 8, w - 24, 36);
        frame.origin.y += 52;
        frame.size.height -= 52;
    }
    CGRect tableFrame = frame;
    tableFrame.size.height += floatingHeight;
    _table.frame = tableFrame;
    UIEdgeInsets tableInset = UIEdgeInsetsMake(0, 0, floatingHeight, 0);
    if (!UIEdgeInsetsEqualToEdgeInsets(_table.contentInset, tableInset)) {
        _table.contentInset = tableInset;
        _table.scrollIndicatorInsets = tableInset;
    }
    _notice.frame = CGRectInset(frame, 24, 0);
    _spinner.center = CGPointMake(CGRectGetMidX(frame), CGRectGetMidY(frame));
    if (w > 0 && _headerWidth != w) {
        _headerWidth = w;
        [self updateHeader];
    }
}

- (void)alert:(NSString *)message
{
    [[[UIAlertView alloc] initWithTitle:TGLocalized(@"OnegramMusic.Title") message:message delegate:nil cancelButtonTitle:TGLocalized(@"Common.OK") otherButtonTitles:nil] show];
}

- (void)showError:(NSString *)error
{
    [_spinner stopAnimating];
    _preparing = false;
    [self alert:error];
}

#pragma mark - Search

- (BOOL)textFieldShouldClear:(UITextField *)field
{
    if (_screen == OGMusicSearch) {
        _queryGeneration++;
        [self showHome];
    }
    return YES;
}

- (BOOL)textFieldShouldReturn:(UITextField *)field
{
    [field resignFirstResponder];
    if (_screen == OGMusicSearch) [self searchNow];
    return YES;
}

- (void)queryChanged
{
    if (_screen == OGMusicLibrary) {
        [self applyLibraryFilter];
        return;
    }
    NSUInteger generation = ++_queryGeneration;
    if ([_field.text stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]].length < 2) {
        [self showHome];
        return;
    }
    __weak OGMusicBrowserController *weakSelf = self;
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(OGMusicTypingDelay * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
        OGMusicBrowserController *owner = weakSelf;
        if (owner && owner->_queryGeneration == generation) [owner searchNow];
    });
}

- (void)searchNow
{
    NSString *query = [_field.text stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]];
    if (query.length < 2 || [query isEqualToString:_lastQuery]) return;
    _lastQuery = query;
    _searchRefreshes = 0;
    [_artwork dispose];
    [_thumbnailRequests removeAllObjects];
    _artwork = [[SDisposableSet alloc] init];
    _notice.text = nil;
    [_spinner startAnimating];
    __weak OGMusicBrowserController *weakSelf = self;
    [_request setDisposable:[[[_client search:query] deliverOn:[SQueue mainQueue]] startWithNext:^(OGRuTrackerResults *results) {
        OGMusicBrowserController *owner = weakSelf;
        if (!owner || ![owner->_lastQuery isEqualToString:query]) return;
        [owner->_spinner stopAnimating];
        [owner showResults:results];
        owner->_notice.text = results.topics.count || results.hits.count || results.sources.count ? nil : TGLocalized(@"OnegramMusic.NoResults");
        [owner->_table reloadData];
        [owner->_table setContentOffset:CGPointZero];
        if (results.resolving) [owner scheduleSearchRefresh:query];
    } error:^(NSError *error) {
        OGMusicBrowserController *owner = weakSelf;
        if (!owner || ![owner->_lastQuery isEqualToString:query]) return;
        [owner showHome];
        [owner showError:error.localizedDescription];
    } completed:nil]];
}

- (void)scheduleSearchRefresh:(NSString *)query
{
    if (_searchRefreshes >= OGMusicSearchRefreshLimit) return;
    _searchRefreshes++;
    __weak OGMusicBrowserController *weakSelf = self;
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(OGMusicSearchRefreshDelay * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
        OGMusicBrowserController *owner = weakSelf;
        if (owner && [owner->_lastQuery isEqualToString:query]) [owner refreshSearch:query];
    });
}

- (void)refreshSearch:(NSString *)query
{
    __weak OGMusicBrowserController *weakSelf = self;
    [_request setDisposable:[[[_client search:query] deliverOn:[SQueue mainQueue]] startWithNext:^(OGRuTrackerResults *results) {
        OGMusicBrowserController *owner = weakSelf;
        if (!owner || ![owner->_lastQuery isEqualToString:query]) return;
        [owner keepArtworkIn:results];
        [owner showResults:results];
        [owner->_table reloadData];
        if (results.resolving) [owner scheduleSearchRefresh:query];
    } error:^(NSError *error) {
        TGLog(@"MUSIC search refresh failed: %@", error.localizedDescription);
    } completed:nil]];
}

- (bool)showsHome
{
    return _screen == OGMusicHome || (_screen == OGMusicSearch && !_tab && _lastQuery == nil);
}

- (void)showHome
{
    if (_lastQuery == nil) return;
    [_request setDisposable:nil];
    [_spinner stopAnimating];
    _lastQuery = nil;
    _searchRefreshes = 0;
    _artists = nil;
    _releases = nil;
    _hits = nil;
    _sources = nil;
    [self loadHome];
    [_table setContentOffset:CGPointZero];
}

- (void)loadHome
{
    if (![self showsHome]) {
        if (!_lastQuery) {
            _notice.text = nil;
            [_table reloadData];
        }
        return;
    }
    _recentReleases = [OGMusicCollection recentReleases];
    _likedReleases = [OGMusicCollection likedReleases];
    _likedTracks = [OGMusicCollection likedTracks];
    _historyTracks = [OGMusicCollection recentTracks];
    _notice.text = _recentReleases.count || _likedReleases.count || _likedTracks.count || _historyTracks.count ? nil : TGLocalized(@"OnegramMusic.Info");
    [_table reloadData];
}

- (void)loadCollection
{
    bool liked = _screen == OGMusicLiked;
    NSArray *tracks = liked ? [OGMusicCollection likedTracks] : [OGMusicCollection recentTracks];
    NSArray *shown = liked ? _likedTracks : _historyTracks;
    bool same = tracks.count == shown.count;
    for (NSUInteger i = 0; same && i < tracks.count; i++) {
        OGMusicCollectionTrack *track = tracks[i];
        OGMusicCollectionTrack *row = shown[i];
        same = [track.key isEqualToString:row.key];
    }
    if (liked) _likedTracks = tracks;
    else _historyTracks = tracks;
    _notice.text = tracks.count ? nil : TGLocalized(liked ? @"OnegramMusic.NoLiked" : @"OnegramMusic.NoHistory");
    if (!same) [_table reloadData];
}

- (void)collectionChanged
{
    if (_screen == OGMusicRelease) [self updateActions];
    if ([self showsHome]) [self loadHome];
    else if (_screen == OGMusicLiked || _screen == OGMusicHistory) [self loadCollection];
}

- (void)showResults:(OGRuTrackerResults *)results
{
    _artists = _screen == OGMusicSearch ? results.artists : nil;
    _releases = results.topics;
    _hits = results.hits;
    _sources = results.sources;
}

- (void)loadArtist
{
    [_spinner startAnimating];
    __weak OGMusicBrowserController *weakSelf = self;
    [_request setDisposable:[[[_client artist:_artist] deliverOn:[SQueue mainQueue]] startWithNext:^(OGRuTrackerResults *results) {
        OGMusicBrowserController *owner = weakSelf;
        if (!owner) return;
        [owner->_spinner stopAnimating];
        [owner showResults:results];
        owner->_notice.text = results.topics.count || results.hits.count ? nil : TGLocalized(@"OnegramMusic.NoResults");
        [owner->_table reloadData];
    } error:^(NSError *error) {
        OGMusicBrowserController *owner = weakSelf;
        if (owner) [owner showError:error.localizedDescription];
    } completed:nil]];
}

- (void)openArtist:(OGRuTrackerArtist *)artist
{
    [_field resignFirstResponder];
    OGMusicBrowserController *page = [self child:OGMusicArtist];
    page->_artist = artist;
    [self.navigationController pushViewController:page animated:YES];
}

- (void)keepArtworkIn:(OGRuTrackerResults *)results
{
    NSMutableDictionary *topics = [NSMutableDictionary dictionary];
    NSMutableDictionary *tracks = [NSMutableDictionary dictionary];
    NSMutableDictionary *pictures = [NSMutableDictionary dictionary];
    for (OGRuTrackerArtist *artist in _artists)
        if (artist.picture) pictures[@(artist.identifier)] = artist.picture;
    for (OGRuTrackerArtist *artist in results.artists)
        if (pictures[@(artist.identifier)]) artist.picture = pictures[@(artist.identifier)];
    for (OGRuTrackerTopic *topic in [_releases arrayByAddingObjectsFromArray:_sources ?: @[]]) topics[OGMusicTopicKey(topic)] = topic;
    for (OGRuTrackerHit *hit in _hits) {
        topics[OGMusicTopicKey(hit.topic)] = hit.topic;
        tracks[OGMusicFileKey(hit.topic.infoHash, hit.track.file)] = hit.track;
    }
    NSMutableArray *fresh = [NSMutableArray arrayWithArray:[results.topics arrayByAddingObjectsFromArray:results.sources]];
    for (OGRuTrackerHit *hit in results.hits) {
        [fresh addObject:hit.topic];
        OGRuTrackerTrack *previous = tracks[OGMusicFileKey(hit.topic.infoHash, hit.track.file)];
        if (previous.thumbnail) hit.track.thumbnail = previous.thumbnail;
    }
    for (OGRuTrackerTopic *topic in fresh) {
        OGRuTrackerTopic *previous = topics[OGMusicTopicKey(topic)];
        if (previous.cover) topic.cover = previous.cover;
        if (previous.thumbnail) topic.thumbnail = previous.thumbnail;
    }
}

#pragma mark - Artwork

- (void)requestArtwork:(SSignal *)signal key:(id)key loaded:(void (^)(UIImage *))loaded
{
    if ([_thumbnailRequests containsObject:key]) return;
    [_thumbnailRequests addObject:key];
    NSMutableSet *pending = _thumbnailRequests;
    [_artwork add:[[signal deliverOn:[SQueue mainQueue]] startWithNext:loaded error:^(__unused id error) {
        [pending removeObject:key];
    } completed:^{
        [pending removeObject:key];
    }]];
}

- (OGMusicCollectionTrack *)recentEntryForTopic:(OGRuTrackerTopic *)topic
{
    NSArray *history = _historyTracks ?: [OGMusicCollection recentTracks];
    for (OGMusicCollectionTrack *entry in history)
        if ([entry.topic.releaseKey isEqual:topic.releaseKey] && [entry.topic.infoHash isEqual:topic.infoHash]) return entry;
    return nil;
}

- (void)requestCover:(OGRuTrackerTopic *)topic
{
    if (topic.cover) return;
    OGRuTrackerTrack *track = [self recentEntryForTopic:topic].track;
    if (!track) track = topic.tracks.firstObject;
    if (!topic.hasCover && !track) return;
    SSignal *art = [_client cover:topic side:OGMusicCoverSide];
    if (track) {
        OGRuTracker *client = _client;
        art = [art catch:^SSignal *(__unused id error) {
            return [client cover:topic track:track side:OGMusicCoverSide];
        }];
    }
    __weak OGMusicBrowserController *weakSelf = self;
    [self requestArtwork:art key:topic loaded:^(UIImage *image) {
        topic.cover = image;
        [weakSelf artworkLoaded:topic];
    }];
}

- (void)requestThumbnail:(OGRuTrackerTopic *)topic
{
    if (!topic.hasCover || topic.thumbnail || topic.cover) return;
    __weak OGMusicBrowserController *weakSelf = self;
    [self requestArtwork:[_client cover:topic side:OGMusicThumbnailSide] key:topic loaded:^(UIImage *image) {
        topic.thumbnail = image;
        [weakSelf artworkLoaded:topic];
    }];
}

- (UIImage *)thumbnailForTrack:(OGRuTrackerTrack *)track topic:(OGRuTrackerTopic *)topic key:(NSString *)key
{
    UIImage *cached = [OGMusicCollection cachedThumbnailForKey:key] ?: track.thumbnail;
    if (cached) return cached;
    UIImage *known = topic.thumbnail ?: topic.cover;
    if (!key || [_thumbnailRequests containsObject:key]) return known;
    OGRuTracker *client = _client;
    SSignal *art = [SSignal defer:^SSignal *{
        UIImage *stored = [OGTorrentAlbum storedCoverForHash:topic.infoHash file:track.file];
        if (stored) return [SSignal single:stored];
        return [[client cover:topic track:track side:OGMusicThumbnailSide] catch:^SSignal *(id error) {
            if (known) return [SSignal single:known];
            return topic.hasCover ? [client cover:topic side:OGMusicThumbnailSide] : [SSignal fail:error];
        }];
    }];
    TGMusicPlayerStatus *status = [OGMusicCollection playingStatus];
    if ([key isEqual:[OGMusicCollection keyOfItem:status.item]] && status.albumArt) {
        SSignal *fileArt = art;
        art = [status.albumArt catch:^SSignal *(__unused id error) { return fileArt; }];
    }
    SSignal *thumbnail = [OGMusicCollection thumbnailForKey:key source:art];
    if ([self showsResults] || _screen == OGMusicSongs)
        [self requestArtwork:thumbnail key:key loaded:^(UIImage *image) { track.thumbnail = image; }];
    else
        [self requestArtwork:thumbnail key:key loaded:nil];
    return known;
}

- (void)requestPicture:(OGRuTrackerArtist *)artist
{
    if (artist.picture) return;
    __weak OGMusicBrowserController *weakSelf = self;
    [self requestArtwork:[_client picture:artist side:OGMusicThumbnailSide] key:artist loaded:^(UIImage *image) {
        artist.picture = image;
        OGMusicBrowserController *owner = weakSelf;
        if (!owner) return;
        for (NSIndexPath *path in owner->_table.indexPathsForVisibleRows) {
            UITableViewCell *cell = [owner->_table cellForRowAtIndexPath:path];
            if ([cell isKindOfClass:[OGMusicAlbumCell class]] && [owner artistAtIndexPath:path] == artist)
                [(OGMusicAlbumCell *)cell setCover:image placeholderColor:OGMusicSurfaceColor(owner->_presentation.pallete)];
        }
    }];
}

- (void)trackArtworkLoaded:(NSNotification *)notification
{
    NSString *key = notification.object;
    UIImage *image = notification.userInfo[@"image"];
    UIColor *placeholder = OGMusicSurfaceColor(_presentation.pallete);
    for (UITableViewCell *cell in _table.visibleCells) {
        if ([cell isKindOfClass:[OGMusicTrackCell class]]) {
            OGMusicTrackCell *row = (OGMusicTrackCell *)cell;
            if ([row.artworkKey isEqual:key]) [row setCover:image placeholderColor:placeholder];
        } else if ([cell isKindOfClass:[OGMusicCarouselCell class]]) {
            OGMusicCarouselCell *carousel = (OGMusicCarouselCell *)cell;
            for (NSUInteger i = 0; i < carousel.artworkKeys.count; i++)
                if ([carousel.artworkKeys[i] isEqual:key]) [carousel setCover:image atIndex:i placeholderColor:placeholder];
        } else if ([cell isKindOfClass:[OGMusicHeroCell class]] && [((OGMusicHeroCell *)cell).artworkKey isEqual:key])
            [(OGMusicHeroCell *)cell setCover:image placeholderColor:placeholder];
    }
}

- (void)artworkLoaded:(OGRuTrackerTopic *)topic
{
    if (_screen == OGMusicRelease && topic == _topic) {
#if ONEGRAM_MATERIAL
        [self loadCoverColors:topic.cover ?: topic.thumbnail];
#endif
        [self updateHeader];
        return;
    }
    UIColor *placeholder = OGMusicSurfaceColor(_presentation.pallete);
    UIImage *cover = topic.thumbnail ?: topic.cover;
    for (NSIndexPath *path in _table.indexPathsForVisibleRows) {
        UITableViewCell *cell = [_table cellForRowAtIndexPath:path];
        if ([cell isKindOfClass:[OGMusicAlbumCell class]] && [self releaseAtIndexPath:path] == topic)
            [(OGMusicAlbumCell *)cell setCover:cover placeholderColor:placeholder];
        else if ([cell isKindOfClass:[OGMusicTrackCell class]] && [self collectionTrackAtIndexPath:path].topic == topic)
            [(OGMusicTrackCell *)cell setCover:[OGMusicCollection cachedThumbnailForKey:((OGMusicTrackCell *)cell).artworkKey] ?: cover placeholderColor:placeholder];
        else if ([cell isKindOfClass:[OGMusicCarouselCell class]] && [self homeReleasesAtIndexPath:path]) {
            NSUInteger index = [[self carouselReleasesInSection:path.section] indexOfObjectIdenticalTo:topic];
            if (index != NSNotFound) [(OGMusicCarouselCell *)cell setCover:[OGMusicCollection cachedThumbnailForKey:[self recentEntryForTopic:topic].key] ?: cover atIndex:index placeholderColor:placeholder];
        } else if ([cell isKindOfClass:[OGMusicHeroCell class]] && _recentReleases.firstObject == topic)
            [(OGMusicHeroCell *)cell setCover:topic.cover ?: cover placeholderColor:placeholder];
    }
}

#pragma mark - Release

- (void)openRelease:(OGRuTrackerTopic *)topic
{
    [_field resignFirstResponder];
    OGMusicBrowserController *release = [self child:OGMusicRelease];
    release->_topic = topic;
    [self.navigationController pushViewController:release animated:YES];
}

- (void)showAlbumVersions:(UIButton *)button
{
    if (_preparing || _closing) return;
    OGTorrentTrack *first = _album.tracks.firstObject;
    NSString *artist = _topic.artist ?: first.performer;
    NSString *name = _topic.album ?: _album.title;
    if (!artist.length || !name.length) return;
    OGMusicVersionsMenu *menu = [[OGMusicVersionsMenu alloc] initWithActions:@[] style:[TGMessageContextMenu currentStyle] sourceRect:CGRectZero previewImage:nil backgroundImage:nil];
    __weak OGMusicBrowserController *weakSelf = self;
    menu.downloaded = ^bool(OGRuTrackerTopic *topic) {
        return [weakSelf hasDownloadedAlbum:topic];
    };
    menu.chooseAlbum = ^(id version) {
        OGMusicBrowserController *owner = weakSelf;
        if (!owner || owner->_closing || owner->_preparing || version == owner->_topic || version == owner->_album) return;
        [owner->_request setDisposable:nil];
        [owner->_spinner stopAnimating];
        if ([version isKindOfClass:[OGTorrentAlbum class]]) {
            owner->_topic = nil;
            owner->_screen = OGMusicSaved;
            owner->_album = version;
            owner.title = owner->_album.title;
        } else {
            owner->_screen = OGMusicRelease;
            owner->_album = nil;
            owner->_topic = version;
            owner.title = OGMusicAlbumName(version);
            [owner buildSections];
            [owner loadDetails];
            [owner requestCover:version];
        }
        [owner updateHeader];
        [owner->_table reloadData];
    };
    [menu showFromView:button rect:button.bounds];
    OGRuTrackerTopic *chosen = _topic;
    NSArray *saved = _savedEditions ?: @[];
    NSArray *initial = chosen ? [saved arrayByAddingObject:chosen] : saved;
    SSignal *versions = [[[_client versionsForAlbum:name artist:artist] deliverOn:[SQueue mainQueue]] map:^id(NSArray *topics) {
        NSMutableArray *releases = [initial mutableCopy];
        for (OGRuTrackerTopic *topic in topics) {
            if ([chosen.infoHash isEqual:topic.infoHash]) {
                if ([chosen.edition isEqual:topic.edition]) continue;
                if (!chosen.edition && chosen.tracks.count == topic.edition.count &&
                    [[NSSet setWithArray:[chosen.tracks valueForKey:@"file"]] isEqualToSet:[NSSet setWithArray:topic.edition]]) continue;
            }
            bool available = false;
            for (OGTorrentAlbum *album in saved) {
                OGTorrentTrack *track = album.tracks.firstObject;
                if ([track.releaseHash isEqual:OGMusicHashKey(topic.infoHash)] && [topic.edition containsObject:@(track.index)] &&
                    [weakSelf hasDownloadedAlbum:topic]) {
                    available = true;
                    break;
                }
            }
            if (!available) [releases addObject:topic];
        }
        return releases;
    }];
    [menu loadVersions:versions current:chosen ?: (id)_album initial:initial];
}

- (bool)hasDownloadedAlbum:(OGRuTrackerTopic *)topic
{
    NSIndexSet *saved = [self savedFilesOf:topic];
    if (!saved.count) return false;
    if (topic.edition.count) {
        for (NSNumber *index in topic.edition)
            if (![saved containsIndex:index.unsignedIntegerValue]) return false;
        return true;
    }
    for (OGRuTrackerTrack *track in topic.tracks)
        if (![saved containsIndex:track.file]) return false;
    return topic.tracks.count > 0;
}

- (void)loadDetails
{
    OGRuTrackerTopic *requested = _topic;
    if (!_topic.tracks) [_spinner startAnimating];
    __weak OGMusicBrowserController *weakSelf = self;
    [_request setDisposable:[[[_client details:_topic] deliverOn:[SQueue mainQueue]] startWithNext:^(OGRuTrackerTopic *details) {
        OGMusicBrowserController *owner = weakSelf;
        if (!owner || owner->_topic != requested) return;
        [owner->_topic applyDetails:details];
        if (!owner->_preparing) [owner->_spinner stopAnimating];
        [owner buildSections];
        [owner updateHeader];
        [owner->_table reloadData];
        [owner requestCover:owner->_topic];
    } error:^(NSError *error) {
        OGMusicBrowserController *owner = weakSelf;
        if (!owner) return;
        if (!owner->_preparing) [owner->_spinner stopAnimating];
        [owner alert:error.localizedDescription];
    } completed:nil]];
}

- (void)buildSections
{
    NSMutableArray *sections = [NSMutableArray array];
    NSMutableSet *albums = [NSMutableSet set];
    for (OGRuTrackerTrack *track in _topic.tracks) [albums addObject:track.album ?: @""];
    bool grouped = albums.count > 1;
    NSString *current = nil;
    NSMutableArray *rows = nil;
    for (OGRuTrackerTrack *track in _topic.tracks) {
        NSString *album = grouped ? track.album ?: @"" : @"";
        if (!rows || ![album isEqualToString:current]) {
            rows = [NSMutableArray array];
            [sections addObject:@{@"title": album, @"rows": rows}];
            current = album;
        }
        [rows addObject:track];
    }
    _sections = sections;
}

- (void)withAlbumOf:(OGRuTrackerTopic *)topic perform:(void (^)(OGTorrentAlbum *album))action
{
    OGTorrentAlbum *album = _albums[OGMusicTopicKey(topic)];
    if (album) {
        action(album);
        return;
    }
    if (_preparing || _closing) return;
    _preparing = true;
    [_spinner startAnimating];
    __weak OGMusicBrowserController *weakSelf = self;
    [_albumRequest setDisposable:[[OGMusicAlbumSignal(_client, _albums, topic) deliverOn:[SQueue mainQueue]] startWithNext:^(OGTorrentAlbum *loaded) {
        OGMusicBrowserController *owner = weakSelf;
        if (!owner) return;
        owner->_preparing = false;
        [owner->_spinner stopAnimating];
        action(loaded);
    } error:^(NSError *error) {
        OGMusicBrowserController *owner = weakSelf;
        if (owner) [owner showError:error.localizedDescription];
    } completed:nil]];
}

- (bool)play:(OGTorrentAlbum *)album topic:(OGRuTrackerTopic *)topic file:(NSInteger)file
{
    OGTorrentTrack *start = file >= 0 ? [album trackAtIndex:(NSUInteger)file] : nil;
    NSArray *queue = album.tracks;
    if (topic.tracks.count) {
        NSArray *shown = OGMusicAlbumTracks(album, OGMusicGroupTracks(topic, file >= 0 ? [topic trackForFile:(NSUInteger)file] : nil));
        if (shown.count && (!start || [shown indexOfObjectIdenticalTo:start] != NSNotFound)) queue = shown;
    }
    return [self playTracks:queue startingWith:start ?: queue.firstObject performer:topic.artist ?: album.title hit:nil bounded:true continuation:nil];
}

- (bool)playTracks:(NSArray *)tracks startingWith:(OGTorrentTrack *)start performer:(NSString *)performer hit:(OGRuTrackerHit *)hit bounded:(bool)bounded continuation:(TGMusicPlayerPlaylistContinuation)continuation
{
    if (!start) {
        [self showError:TGLocalized(@"OnegramMusic.NoAudio")];
        return false;
    }
    NSMutableArray *items = [NSMutableArray arrayWithCapacity:tracks.count];
    for (OGTorrentTrack *track in tracks) {
        NSString *artist = track == start && hit.track.performer.length ? hit.track.performer : track.performer ?: performer;
        [items addObject:[[TGMusicPlayerItem alloc] initWithKey:track.key media:track peerId:0 author:nil date:0 performer:artist title:track.title duration:0]];
    }
    TGMusicPlayerPlaylist *playlist = [[TGMusicPlayerPlaylist alloc] initWithItems:items bounded:bounded continuation:continuation];
    [TGTelegraphInstance.musicPlayer setPlaylist:[SSignal single:playlist] initialItemKey:start.key metadata:nil];
    return true;
}

- (void)playTopic:(OGRuTrackerTopic *)topic file:(NSInteger)file present:(bool)present
{
    __weak OGMusicBrowserController *weakSelf = self;
    [self withAlbumOf:topic perform:^(OGTorrentAlbum *album) {
        OGMusicBrowserController *owner = weakSelf;
        if (owner && [owner play:album topic:topic file:file] && present) [owner openPlayer];
    }];
}

- (void)openPlayerWithHit:(OGRuTrackerHit *)hit
{
    __weak OGMusicBrowserController *weakSelf = self;
    [self withAlbumOf:hit.topic perform:^(OGTorrentAlbum *album) {
        OGMusicBrowserController *owner = weakSelf;
        if (!owner || ![owner frontmost] || !album.tracks.count) return;
        NSArray *tracks = [hit playbackTracksInAlbum:album];
        if ([owner playTracks:tracks startingWith:tracks.firstObject performer:hit.topic.artist hit:hit bounded:false continuation:nil]) [owner openPlayer];
    }];
}

- (void)togglePlayback
{
    if (_paused) [TGTelegraphInstance.musicPlayer controlPlay];
    else [TGTelegraphInstance.musicPlayer controlPause];
}

- (void)playLiked:(OGMusicCollectionTrack *)entry
{
    NSArray *likes = [OGMusicCollection likedTracks];
    NSUInteger index = [[likes valueForKey:@"key"] indexOfObject:entry.key];
    if (index == NSNotFound || _preparing || _closing) return;
    _preparing = true;
    [_spinner startAnimating];
    OGRuTracker *client = _client;
    NSMutableDictionary *albums = _albums;
    NSArray *first = [likes subarrayWithRange:NSMakeRange(index, MIN(OGMusicCollectionPrefetch, likes.count - index))];
    __weak OGMusicBrowserController *weakSelf = self;
    [_albumRequest setDisposable:[OGMusicCollectionTracksSignal(client, albums, first) startWithNext:^(NSArray *tracks) {
        OGMusicBrowserController *owner = weakSelf;
        if (!owner) return;
        owner->_preparing = false;
        [owner->_spinner stopAnimating];
        NSMutableArray *queue = [NSMutableArray arrayWithCapacity:tracks.count];
        for (id track in tracks)
            if ([track isKindOfClass:[OGTorrentTrack class]]) [queue addObject:track];
        OGTorrentTrack *start = [tracks.firstObject isKindOfClass:[OGTorrentTrack class]] ? tracks.firstObject : nil;
        [owner playTracks:queue startingWith:start performer:entry.track.performer hit:nil bounded:false continuation:OGMusicLikedContinuation(client, albums, likes)];
    } error:nil completed:nil]];
}

- (void)saveFile:(NSUInteger)file ofTopic:(OGRuTrackerTopic *)topic
{
    if ([[self savedFilesOf:topic] containsIndex:file]) return;
    OGTorrentAlbum *album = _albums[OGMusicTopicKey(topic)];
    OGTorrentTrack *active = [album trackAtIndex:file];
    if (active.saveProgress) {
        [active cancelSave];
        return;
    }
    [self withAlbumOf:topic perform:^(OGTorrentAlbum *loaded) {
        OGTorrentTrack *track = [loaded trackAtIndex:file];
        [track save];
    }];
}

- (void)saveRelease
{
    if (_screen != OGMusicRelease || !_topic.tracks.count) return;
    OGTorrentAlbum *album = _albums[OGMusicTopicKey(_topic)];
    if (album.saveProgress) {
        [album cancelSave];
        return;
    }
    if ([self hasDownloadedAlbum:_topic]) return;
    [self withAlbumOf:_topic perform:^(OGTorrentAlbum *loaded) {
        [loaded save];
    }];
}

- (void)playPressed
{
    if ([self playingThisCollection]) {
        [self togglePlayback];
        return;
    }
    if (_screen == OGMusicSaved) {
        if ([self play:_album topic:nil file:-1]) [self openPlayer];
    } else if (_screen == OGMusicRelease && _topic.tracks.count) [self playTopic:_topic file:-1 present:true];
}

#pragma mark - State

- (NSIndexSet *)savedFilesOf:(OGRuTrackerTopic *)topic
{
    NSIndexSet *files = _savedFiles[@(topic.identifier)];
    if (!files) {
        files = [OGTorrentAlbum savedFilesOfHash:topic.infoHash];
        _savedFiles[@(topic.identifier)] = files;
    }
    return files;
}

- (NSNumber *)saveProgressOfFile:(NSUInteger)file topic:(OGRuTrackerTopic *)topic
{
    OGTorrentAlbum *album = _albums[OGMusicTopicKey(topic)];
    return [album trackAtIndex:file].saveProgress;
}

- (UIImage *)saveStatusOfFile:(NSUInteger)file topic:(OGRuTrackerTopic *)topic
{
    if ([[self savedFilesOf:topic] containsIndex:file]) return _savedIcon;
    NSNumber *progress = [self saveProgressOfFile:file topic:topic];
    return progress ? OGMusicProgressIcon(progress.doubleValue, OGMusicStatusIconSide, _presentation.pallete.accentColor, _presentation.pallete.separatorColor) : nil;
}

- (UIImage *)saveStatusAtIndexPath:(NSIndexPath *)path
{
    OGRuTrackerHit *hit = [self hitAtIndexPath:path];
    if (hit) return [self saveStatusOfFile:hit.track.file topic:hit.topic];
    OGMusicCollectionTrack *entry = [self collectionTrackAtIndexPath:path];
    if (entry) return entry.fromChat ? nil : [self saveStatusOfFile:entry.track.file topic:entry.topic];
    if (_screen != OGMusicRelease) return nil;
    OGRuTrackerTrack *track = _sections[path.section][@"rows"][path.row];
    return [self saveStatusOfFile:track.file topic:_topic];
}

- (void)showMenuOfTrack:(OGRuTrackerTrack *)track topic:(OGRuTrackerTopic *)topic
{
    NSUInteger file = track.file;
    NSString *performer = track.performer.length ? track.performer : topic.artist;
    OGMusicCollectionTrack *entry = [OGMusicCollection trackOfTopic:topic track:track];
    NSMutableArray *actions = [NSMutableArray array];
    if (entry)
        [actions addObject:[[TGActionSheetAction alloc] initWithTitle:TGLocalized([OGMusicCollection isLiked:entry] ? @"OnegramMusic.RemoveLike" : @"OnegramMusic.Like") action:@"like"]];
    if (![[self savedFilesOf:topic] containsIndex:file])
        [actions addObject:[[TGActionSheetAction alloc] initWithTitle:TGLocalized([self saveProgressOfFile:file topic:topic] ? @"OnegramMusic.CancelDownload" : @"OnegramMusic.Download") action:@"save"]];
    if (performer.length)
        [actions addObject:[[TGActionSheetAction alloc] initWithTitle:TGLocalized(@"OnegramMusic.GoToArtist") action:@"artist"]];
    if (_screen != OGMusicRelease)
        [actions addObject:[[TGActionSheetAction alloc] initWithTitle:TGLocalized(@"OnegramMusic.GoToAlbum") action:@"album"]];
    [actions addObject:[[TGActionSheetAction alloc] initWithTitle:TGLocalized(@"Common.Cancel") action:@"cancel" type:TGActionSheetActionTypeCancel]];
    __weak OGMusicBrowserController *weakSelf = self;
    [[[TGCustomActionSheet alloc] initWithTitle:OGMusicJoined(@[track.title ?: @"", performer ?: @""]) actions:actions actionBlock:^(__unused id target, NSString *action) {
        OGMusicBrowserController *owner = weakSelf;
        if (!owner) return;
        if ([action isEqualToString:@"like"]) [OGMusicCollection setLiked:![OGMusicCollection isLiked:entry] track:entry];
        else if ([action isEqualToString:@"save"]) [owner saveFile:file ofTopic:topic];
        else if ([action isEqualToString:@"artist"]) [owner openPerformer:performer];
        else if ([action isEqualToString:@"album"]) [owner openRelease:topic];
    } target:self] showInView:self.view];
}

- (void)showReleaseMenu
{
    if (_screen != OGMusicRelease) return;
    OGRuTrackerTopic *topic = _topic;
    NSMutableArray *actions = [NSMutableArray array];
    bool saved = topic.tracks.count && [self hasDownloadedAlbum:topic];
    if (!saved && topic.tracks.count)
        [actions addObject:[[TGActionSheetAction alloc] initWithTitle:TGLocalized([_albums[OGMusicTopicKey(topic)] saveProgress] ? @"OnegramMusic.CancelDownload" : @"OnegramMusic.DownloadAlbum") action:@"save"]];
    if (topic.artist.length)
        [actions addObject:[[TGActionSheetAction alloc] initWithTitle:TGLocalized(@"OnegramMusic.GoToArtist") action:@"artist"]];
    [actions addObject:[[TGActionSheetAction alloc] initWithTitle:TGLocalized(@"Common.Cancel") action:@"cancel" type:TGActionSheetActionTypeCancel]];
    __weak OGMusicBrowserController *weakSelf = self;
    [[[TGCustomActionSheet alloc] initWithTitle:OGMusicAlbumName(topic) actions:actions actionBlock:^(__unused id target, NSString *action) {
        OGMusicBrowserController *owner = weakSelf;
        if (!owner) return;
        if ([action isEqualToString:@"save"]) [owner saveRelease];
        else if ([action isEqualToString:@"artist"]) [owner openPerformer:topic.artist];
    } target:self] showInView:self.view];
}

- (void)likeRelease
{
    if (_screen == OGMusicRelease) [OGMusicCollection setLiked:![OGMusicCollection isReleaseLiked:_topic] release:_topic];
}

- (void)openSearch
{
    [self openPerformer:nil];
}

- (void)openPerformer:(NSString *)performer
{
    [_field resignFirstResponder];
    OGMusicBrowserController *search = [self child:OGMusicSearch];
    search->_initialQuery = performer;
    search->_focusSearch = !performer.length;
    [search setTitleText:TGLocalized(@"Common.Search")];
    [search setLeftBarButtonItem:nil];
    [self.navigationController pushViewController:search animated:YES];
}

- (void)savesChanged:(NSNotification *)notification
{
    if (notification.userInfo[@"progress"]) {
        if (_screen != OGMusicLibrary && self.view.window != nil) [self refreshSaveProgress];
        return;
    }
    [_savedFiles removeAllObjects];
    if (_screen == OGMusicLibrary && !_libraryReloadScheduled) {
        _libraryReloadScheduled = true;
        __weak OGMusicBrowserController *weakSelf = self;
        dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(OGMusicTypingDelay * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
            OGMusicBrowserController *owner = weakSelf;
            if (!owner) return;
            owner->_libraryReloadScheduled = false;
            [owner loadDownloads];
        });
    }
    [self refreshVisibleRows];
    [self updateActions];
}

- (bool)playingFile:(NSUInteger)file ofTopic:(OGRuTrackerTopic *)topic
{
    return [_playingKey hasPrefix:OGMusicFileKey(topic.infoHash, file)];
}

- (bool)playingThisCollection
{
    if (!_playingKey) return false;
    if (_screen == OGMusicRelease && (_topic.catalog || _topic.edition.count)) {
        for (OGRuTrackerTrack *track in _topic.tracks)
            if ([self playingFile:track.file ofTopic:_topic]) return true;
        return false;
    }
    if (_screen == OGMusicRelease) return [_playingKey hasPrefix:[NSString stringWithFormat:@"album:%@:", OGMusicHashKey(_topic.infoHash)]];
    if (_screen == OGMusicSaved) {
        for (OGTorrentTrack *track in _album.tracks)
            if ([track.key isEqualToString:_playingKey]) return true;
    }
    return false;
}

- (TGMusicPlayerItem *)libraryItemAtIndexPath:(NSIndexPath *)path
{
    if (_screen != OGMusicLibrary || path.section != OGMusicLibraryTracksSection || path.row >= (NSInteger)_shownItems.count) return nil;
    return _shownItems[path.row];
}

- (bool)showsLibraryAlbums
{
    return _downloads.count != 0 && ![self filteringLibrary];
}

- (void)playerChanged:(TGMusicPlayerStatus *)status
{
#if ONEGRAM_MATERIAL
    [self installFloatingPlayerForStatus:status animated:true];
#endif
    id key = status.item.key;
    NSString *playing = [key isKindOfClass:[NSString class]] ? key : nil;
    bool paused = status == nil || status.paused;
    if ((key == _playingItemKey || [key isEqual:_playingItemKey]) && paused == _paused) return;
    _playingKey = playing;
    _playingItemKey = key;
    _playingTrackKey = [OGMusicCollection thumbnailKeyForItem:status.item];
    _paused = paused;
    [self refreshVisibleRows];
    [self updateActions];
}

- (void)refreshVisibleRows
{
    for (NSIndexPath *path in _table.indexPathsForVisibleRows) {
        UITableViewCell *cell = [_table cellForRowAtIndexPath:path];
        if ([cell isKindOfClass:[OGMusicTrackCell class]]) [self configureTrackCell:(OGMusicTrackCell *)cell atIndexPath:path];
    }
}

- (void)refreshSaveProgress
{
    for (NSIndexPath *path in _table.indexPathsForVisibleRows) {
        UITableViewCell *visibleCell = [_table cellForRowAtIndexPath:path];
        if (![visibleCell isKindOfClass:[OGMusicTrackCell class]]) continue;
        OGMusicTrackCell *cell = (OGMusicTrackCell *)visibleCell;
        UIImage *status = [self saveStatusAtIndexPath:path];
        if (status == cell.status.image) continue;
        if ((status == nil) != (cell.status.image == nil)) [cell setNeedsLayout];
        cell.status.image = status;
    }
    [self updateActions];
}

#pragma mark - Header

- (void)updateLibraryHeader
{
    TGPresentationPallete *colors = _presentation.pallete;
    CGFloat width = _table.bounds.size.width;
    UIControl<TGSwitchControl> *toggle = TGSwitchControlCreate();
    [toggle setSwitchOnColor:colors.collectionMenuSwitchColor offColor:colors.collectionMenuSwitchColor != nil ? colors.collectionMenuAccessoryColor : nil];
    [toggle setOn:[OGTorrentAlbum savesPlayedTracks] animated:NO];
    [toggle addTarget:self action:@selector(savesPlayedChanged:) forControlEvents:UIControlEventValueChanged];
    CGSize toggleSize = toggle.frame.size;
    CGFloat inner = width - 32 - toggleSize.width - 12;
    UILabel *title = [[UILabel alloc] init];
    title.backgroundColor = [UIColor clearColor];
    title.font = TGSystemFontOfSize(16);
    title.textColor = colors.textColor;
    title.numberOfLines = 0;
    title.text = TGLocalized(@"OnegramMusic.SavePlayed");
    UILabel *detail = [[UILabel alloc] init];
    detail.backgroundColor = [UIColor clearColor];
    detail.font = TGSystemFontOfSize(13);
    detail.textColor = colors.secondaryTextColor;
    detail.numberOfLines = 0;
    detail.text = TGLocalized(@"OnegramMusic.SavePlayedInfo");
    CGFloat titleHeight = ceil([title sizeThatFits:CGSizeMake(inner, CGFLOAT_MAX)].height);
    CGFloat detailHeight = ceil([detail sizeThatFits:CGSizeMake(inner, CGFLOAT_MAX)].height);
    title.frame = CGRectMake(16, 12, inner, titleHeight);
    detail.frame = CGRectMake(16, CGRectGetMaxY(title.frame) + 3, inner, detailHeight);
    CGFloat toggleHeight = CGRectGetMaxY(detail.frame) + 12;
    toggle.frame = CGRectMake(width - 16 - toggleSize.width, floor((toggleHeight - toggleSize.height) / 2), toggleSize.width, toggleSize.height);
    UIView *separator = [[UIView alloc] initWithFrame:CGRectMake(16, toggleHeight - 1, width - 16, 1 / [UIScreen mainScreen].scale)];
    separator.backgroundColor = colors.separatorColor;
    UIView *header = [[UIView alloc] init];
    for (UIView *view in @[title, detail, toggle, separator]) [header addSubview:view];
    CGFloat height = toggleHeight;
    if (_shownItems.count) {
        CGFloat buttonWidth = floor((width - 16 * 3) / 2);
        bool listStyle = [TGPresentation glossyMessagesStyle];
        CGFloat buttonHeight = listStyle ? OGMusicListButtonHeight : 44;
        NSArray *buttons = @[@[TGLocalized(@"OnegramMusic.Play"), NSStringFromSelector(@selector(libraryPlayPressed))],
            @[TGLocalized(@"OnegramMusic.Shuffle"), NSStringFromSelector(@selector(libraryShufflePressed))]];
        for (NSUInteger i = 0; i < buttons.count; i++) {
            UIButton *button = [UIButton buttonWithType:UIButtonTypeCustom];
            button.frame = CGRectMake(16 + i * (buttonWidth + 16), toggleHeight + 12, buttonWidth, buttonHeight);
            button.backgroundColor = colors.sectionHeaderBackgroundColor;
            button.layer.cornerRadius = 10;
            button.titleLabel.font = TGBoldSystemFontOfSize(16);
            [button setTitle:buttons[i][0] forState:UIControlStateNormal];
            [button setTitleColor:colors.accentColor forState:UIControlStateNormal];
            [button setTitleColor:[colors.accentColor colorWithAlphaComponent:0.5f] forState:UIControlStateHighlighted];
            if (OGMusicMaterial()) {
                button.layer.cornerRadius = i == 0 ? buttonHeight / 2 : 14;
                OGMusicStylePill(button, i == 0 ? OGMusicPlayGlyph(false, 18, colors.accentContrastColor) : nil, i == 0 ? colors.accentColor : colors.secondaryContainerColor, i == 0 ? colors.accentContrastColor : colors.secondaryContainerTextColor);
                if (i != 0) button.titleEdgeInsets = UIEdgeInsetsZero;
            }
            if (listStyle) OGMusicStyleListButton(button);
            [button addTarget:self action:NSSelectorFromString(buttons[i][1]) forControlEvents:UIControlEventTouchUpInside];
            [header addSubview:button];
        }
        height = toggleHeight + 12 + buttonHeight + (listStyle ? 12 : 8);
    }
    header.frame = CGRectMake(0, 0, width, height);
    _table.tableHeaderView = header;
}

- (void)savesPlayedChanged:(UIControl<TGSwitchControl> *)toggle
{
    [OGTorrentAlbum setSavesPlayedTracks:toggle.isOn];
}

- (void)updateHeader
{
    if (_screen == OGMusicLibrary) {
        [self updateLibraryHeader];
        return;
    }
    if (_screen != OGMusicRelease && _screen != OGMusicSaved) return;
    TGPresentationPallete *colors = _presentation.pallete;
    CGFloat width = _table.bounds.size.width;
    if (width <= 0) return;
    CGFloat inner = width - 32;
    UIView *header = [[UIView alloc] init];
    OGTorrentTrack *first = _album.tracks.firstObject;
    bool canChoose = _screen == OGMusicSaved ? first.performer.length && _album.title.length : _topic.album.length && _topic.artist.length;
    CGFloat artTop = 16;
    if (canChoose) {
        TGModernButton *versions = [[TGModernButton alloc] init];
        versions.extendedEdgeInsets = UIEdgeInsetsMake(6, 6, 6, 6);
        NSString *format = first ? first.formatLabel : OGMusicQuality(_topic);
        [versions setTitle:[(format.length ? format : TGLocalized(@"OnegramMusic.AlbumVersions")) stringByAppendingString:@"  ▾"] forState:UIControlStateNormal];
        versions.titleLabel.font = TGMediumSystemFontOfSize(14);
        versions.titleLabel.adjustsFontSizeToFitWidth = true;
        [versions setTitleColor:colors.accentColor forState:UIControlStateNormal];
        versions.backgroundColor = OGMusicSurfaceColor(colors);
        versions.layer.cornerRadius = 16;
        versions.contentEdgeInsets = UIEdgeInsetsMake(0, 12, 0, 12);
        bool listStyle = [TGPresentation glossyMessagesStyle];
        if (listStyle) OGMusicStyleListButton(versions);
        CGFloat versionsHeight = listStyle ? OGMusicListButtonHeight : 32;
        versions.frame = CGRectMake(16, 8, MIN(inner, ceil([versions sizeThatFits:CGSizeMake(width, versionsHeight)].width)), versionsHeight);
        [versions addTarget:self action:@selector(showAlbumVersions:) forControlEvents:UIControlEventTouchUpInside];
        [header addSubview:versions];
        artTop = 52;
    }
    CGFloat side = MIN(width - 96, 280);
    UIImage *cover = _screen == OGMusicSaved ? _album.cover : _topic.cover ?: _topic.thumbnail;
#if ONEGRAM_MATERIAL
    [self loadCoverColors:cover];
#endif
    bool material = OGMusicMaterial();
    if (material) artTop = 0;
    CGRect artFrame = CGRectMake(floor((width - side) / 2), artTop, side, side);
    if (material) artFrame = CGRectMake(0, 0, width, MIN(width, OGMusicMaterialCompact() ? 220 : 340));
    UIImageView *art = [[UIImageView alloc] initWithFrame:artFrame];
    art.clipsToBounds = true;
    art.layer.cornerRadius = [TGPresentation glossyMessagesStyle] || material ? 0 : 6;
    art.image = cover ?: TGImageNamed(@"MusicPlayerAlbumArtPlaceholder.png");
    art.contentMode = cover ? UIViewContentModeScaleAspectFill : UIViewContentModeCenter;
    art.backgroundColor = cover ? nil : OGMusicSurfaceColor(colors);
    [header addSubview:art];
    CGFloat y = CGRectGetMaxY(art.frame) + 16;
    if (material) {
        UIColor *page = OGMusicPageColor(colors);
        CAGradientLayer *fade = [[CAGradientLayer alloc] init];
        fade.frame = CGRectMake(0, artFrame.size.height * 0.4f, width, artFrame.size.height * 0.6f);
        fade.colors = @[(id)[page colorWithAlphaComponent:0].CGColor, (id)page.CGColor];
        [art.layer addSublayer:fade];
        [header sendSubviewToBack:art];
        y = CGRectGetMaxY(art.frame) - 44;
    }
    NSString *title = _screen == OGMusicSaved ? _album.title : OGMusicAlbumName(_topic);
    NSString *subtitle = _screen == OGMusicSaved ? nil : OGMusicReleaseDetail(_topic);
    NSString *meta = _screen == OGMusicSaved ? OGMusicTrackCount(_album.tracks.count) : OGMusicReleaseInfo(_topic);
    NSArray *lines = @[@[title ?: @"", TGBoldSystemFontOfSize(material ? (OGMusicMaterialCompact() ? 26 : 34) : 22), colors.textColor, @2], @[subtitle ?: @"", TGSystemFontOfSize(15), colors.textColor, @1],
        @[meta ?: @"", TGSystemFontOfSize(13), colors.secondaryTextColor, @2]];
    for (NSArray *line in lines) {
        if (![line[0] length]) continue;
        UILabel *label = [[UILabel alloc] init];
        label.backgroundColor = [UIColor clearColor];
        label.text = line[0];
        label.font = line[1];
        label.textColor = line[2];
        label.numberOfLines = [line[3] integerValue];
        CGFloat height = ceil([label sizeThatFits:CGSizeMake(inner, CGFLOAT_MAX)].height);
        height = MIN(height, ceil(OGPlatformFontLineHeight(label.font) * label.numberOfLines));
        label.frame = CGRectMake(16, y, inner, height);
        [header addSubview:label];
        y += height + 4;
    }
    y += 4;
    if (material) {
        y = [self addMaterialActionsToHeader:header top:y + 8 width:width];
        header.frame = CGRectMake(0, 0, width, y);
        _table.tableHeaderView = header;
        [self updateActions];
        return;
    }
    CGFloat actionsTop = y + (OGMusicPlayIconSide - 44) / 2;
    _like = [UIButton buttonWithType:UIButtonTypeCustom];
    _like.frame = CGRectMake(8, actionsTop, 44, 44);
    [_like addTarget:self action:@selector(likeRelease) forControlEvents:UIControlEventTouchUpInside];
    [header addSubview:_like];
    _more = [UIButton buttonWithType:UIButtonTypeCustom];
    _more.frame = CGRectMake(56, actionsTop, 44, 44);
    [_more addTarget:self action:@selector(showReleaseMenu) forControlEvents:UIControlEventTouchUpInside];
    [header addSubview:_more];
    _saveStatus = [[UIImageView alloc] initWithFrame:CGRectMake(106, actionsTop + 6, 32, 32)];
    _saveStatus.contentMode = UIViewContentModeCenter;
    [header addSubview:_saveStatus];
    _play = [UIButton buttonWithType:UIButtonTypeCustom];
    _play.frame = CGRectMake(width - 16 - OGMusicPlayIconSide, y, OGMusicPlayIconSide, OGMusicPlayIconSide);
    [_play addTarget:self action:@selector(playPressed) forControlEvents:UIControlEventTouchUpInside];
    [header addSubview:_play];
    y += OGMusicPlayIconSide + 8;
    header.frame = CGRectMake(0, 0, width, y);
    _table.tableHeaderView = header;
    [self updateActions];
}

- (UIButton *)materialActionWithSelector:(SEL)selector frame:(CGRect)frame header:(UIView *)header
{
    UIButton *button = [UIButton buttonWithType:UIButtonTypeCustom];
    button.frame = frame;
    button.adjustsImageWhenHighlighted = false;
    button.backgroundColor = _presentation.pallete.secondaryContainerColor;
    button.layer.cornerRadius = OGMusicMaterialButtonRadius;
    [button addTarget:self action:selector forControlEvents:UIControlEventTouchUpInside];
    [header addSubview:button];
    return button;
}

- (CGFloat)addMaterialActionsToHeader:(UIView *)header top:(CGFloat)top width:(CGFloat)width
{
    CGFloat side = OGMusicMaterialCompact() ? 48 : OGMusicMaterialButtonSide;
    CGFloat spacing = 8;
    bool release = _screen == OGMusicRelease;
    CGFloat right = width - 16;
    _more = release ? [self materialActionWithSelector:@selector(showReleaseMenu) frame:CGRectMake(right - side, top, side, side) header:header] : nil;
    _save = release ? [self materialActionWithSelector:@selector(saveRelease) frame:CGRectMake(right - side * 2 - spacing, top, side, side) header:header] : nil;
    _like = release ? [self materialActionWithSelector:@selector(likeRelease) frame:CGRectMake(right - side * 3 - spacing * 2, top, side, side) header:header] : nil;
    _more.accessibilityLabel = TGLocalized(@"Common.More");
    _save.accessibilityLabel = TGLocalized(@"OnegramMusic.DownloadAlbum");
    _like.accessibilityLabel = TGLocalized(@"OnegramMusic.Liked");
    _play = [UIButton buttonWithType:UIButtonTypeCustom];
    _play.frame = CGRectMake(16, top, release ? CGRectGetMinX(_like.frame) - spacing - 16 : width - 32, side);
    _play.layer.cornerRadius = side / 2;
    [_play setTitle:TGLocalized(@"OnegramMusic.Play") forState:UIControlStateNormal];
    [_play addTarget:self action:@selector(playPressed) forControlEvents:UIControlEventTouchUpInside];
    [header addSubview:_play];
    _saveStatus = nil;
    return top + side + 16;
}

- (void)updateMaterialActions
{
    TGPresentationPallete *colors = _presentation.pallete;
    UIColor *tint = colors.secondaryContainerTextColor;
    bool playing = [self playingThisCollection] && !_paused;
    OGMusicStylePill(_play, OGMusicPlayGlyph(playing, 20, colors.accentContrastColor), colors.accentColor, colors.accentContrastColor);
    [_like setImage:OGMusicGlyph([OGMusicCollection isReleaseLiked:_topic] ? OGMusicGlyphLiked : OGMusicGlyphLike, 24, tint) forState:UIControlStateNormal];
    _like.enabled = _topic.infoHash.length != 0;
    [_more setImage:OGMusicGlyph(OGMusicGlyphMore, 24, tint) forState:UIControlStateNormal];
    if (_screen != OGMusicRelease) return;
    NSNumber *progress = [_albums[OGMusicTopicKey(_topic)] saveProgress];
    UIImage *status = OGMusicGlyph(OGMusicGlyphDownloads, 24, tint);
    if (progress) status = OGMusicProgressIcon(progress.doubleValue, 24, colors.accentColor, [tint colorWithAlphaComponent:0.25f]);
    else if (_topic.tracks.count && [self hasDownloadedAlbum:_topic]) status = _albumSavedIcon;
    [_save setImage:status forState:UIControlStateNormal];
}

- (void)updateActions
{
    if (!_play) return;
    if (OGMusicMaterial()) {
        [self updateMaterialActions];
        return;
    }
    [_play setImage:[self playingThisCollection] && !_paused ? _pauseIcon : _playIcon forState:UIControlStateNormal];
    bool release = _screen == OGMusicRelease;
    UIImage *status = _screen == OGMusicSaved ? _albumSavedIcon : nil;
    if (release) {
        NSNumber *progress = [_albums[OGMusicTopicKey(_topic)] saveProgress];
        if (progress) status = OGMusicProgressIcon(progress.doubleValue, OGMusicSaveIconSide, _presentation.pallete.accentColor, _presentation.pallete.separatorColor);
        else if (_topic.tracks.count && [self hasDownloadedAlbum:_topic]) status = _albumSavedIcon;
    }
    _like.hidden = !release || !_topic.infoHash.length;
    _more.hidden = !release;
    [_like setImage:[OGMusicCollection isReleaseLiked:_topic] ? _albumLikedIcon : _albumLikeIcon forState:UIControlStateNormal];
    [_more setImage:_albumMoreIcon forState:UIControlStateNormal];
    _saveStatus.image = status;
    _saveStatus.frame = CGRectMake(release ? 106 : 14, _saveStatus.frame.origin.y, 32, 32);
}

#pragma mark - Library

- (void)loadDownloads
{
    if (_libraryEditing) {
        _libraryNeedsReload = true;
        return;
    }
    [TGOnegramDownloads instance];
    NSUInteger generation = ++_libraryGeneration;
    if (!_downloads) [_spinner startAnimating];
    __weak OGMusicBrowserController *weakSelf = self;
    dispatch_async(dispatch_get_global_queue(DISPATCH_QUEUE_PRIORITY_DEFAULT, 0), ^{
        NSArray *albums = [OGTorrentAlbum downloads];
        NSMutableArray *items = [NSMutableArray array];
        NSMutableDictionary *dates = [NSMutableDictionary dictionary];
        NSMutableDictionary *chats = [NSMutableDictionary dictionary];
        for (OGTorrentAlbum *album in albums) {
            for (OGTorrentTrack *track in album.tracks) {
                if (dates[track.key]) continue;
                [items addObject:[[TGMusicPlayerItem alloc] initWithKey:track.key media:track peerId:0 author:nil date:0 performer:track.performer ?: album.title title:track.title duration:0]];
                dates[track.key] = track.savedDate ?: [NSDate distantPast];
            }
        }
        NSFileManager *manager = [NSFileManager defaultManager];
        for (OGMusicChatTrack *chat in [OGMusicChatTrack stored]) {
            NSNumber *key = OGMusicChatKey(chat, dates);
            TGMusicPlayerItem *item = [chat itemWithKey:key];
            if (![manager fileExistsAtPath:[TGMusicPlayerItemSignals pathForItem:item]]) continue;
            [items addObject:item];
            dates[key] = chat.added;
            chats[key] = chat;
        }
        dispatch_async(dispatch_get_main_queue(), ^{
            OGMusicBrowserController *owner = weakSelf;
            if (!owner || generation != owner->_libraryGeneration) return;
            if (owner->_libraryEditing) {
                owner->_libraryNeedsReload = true;
                return;
            }
            [owner->_spinner stopAnimating];
            owner->_downloads = albums;
            owner->_addedDates = dates;
            owner->_chatTracks = chats;
            owner->_libraryItems = items;
            [owner sortLibrary];
        });
    });
}

- (void)sortLibrary
{
    NSDictionary *dates = _addedDates;
    OGMusicSort sort = _sort;
    NSComparisonResult (^text)(NSString *, NSString *) = ^NSComparisonResult(NSString *left, NSString *right) {
        return [left ?: @"" localizedCaseInsensitiveCompare:right ?: @""];
    };
    _libraryItems = [_libraryItems sortedArrayUsingComparator:^NSComparisonResult(TGMusicPlayerItem *left, TGMusicPlayerItem *right) {
        NSComparisonResult result = NSOrderedSame;
        if (sort == OGMusicSortRecent) result = [dates[right.key] compare:dates[left.key]];
        else if (sort == OGMusicSortArtist) result = text(left.performer, right.performer);
        if (result == NSOrderedSame) result = text(left.title, right.title);
        if (result == NSOrderedSame) result = text(left.performer, right.performer);
        return result;
    }];
    [self applyLibraryFilter];
}

- (bool)filteringLibrary
{
    return [_field.text stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]].length != 0;
}

- (void)applyLibraryFilter
{
    NSArray *words = [[_field.text stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]] componentsSeparatedByCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]];
    NSMutableArray *shown = [NSMutableArray array];
    for (TGMusicPlayerItem *item in _libraryItems) {
        NSString *haystack = [NSString stringWithFormat:@"%@ %@", item.title ?: @"", item.performer ?: @""];
        bool matches = true;
        for (NSString *word in words)
            if (word.length && [haystack rangeOfString:word options:NSCaseInsensitiveSearch | NSDiacriticInsensitiveSearch].location == NSNotFound) matches = false;
        if (matches) [shown addObject:item];
    }
    _shownItems = shown;
    if (!_libraryItems.count && !_downloads.count) _notice.text = TGLocalized(@"OnegramMusic.EmptyLibrary");
    else _notice.text = shown.count ? nil : TGLocalized(@"OnegramMusic.NoResults");
    [self updateLibraryHeader];
    [_table reloadData];
}

- (void)sortPressed
{
    [_field resignFirstResponder];
    NSMutableArray *actions = [NSMutableArray array];
    for (int sort = OGMusicSortRecent; sort <= OGMusicSortArtist; sort++)
        [actions addObject:[[TGActionSheetAction alloc] initWithTitle:OGMusicSortName((OGMusicSort)sort) action:[NSString stringWithFormat:@"%d", sort]]];
    [actions addObject:[[TGActionSheetAction alloc] initWithTitle:TGLocalized(@"Common.Cancel") action:@"cancel" type:TGActionSheetActionTypeCancel]];
    __weak OGMusicBrowserController *weakSelf = self;
    [[[TGCustomActionSheet alloc] initWithTitle:nil actions:actions actionBlock:^(__unused id target, NSString *action) {
        OGMusicBrowserController *owner = weakSelf;
        if (!owner || [action isEqualToString:@"cancel"]) return;
        owner->_sort = (OGMusicSort)action.intValue;
        [[NSUserDefaults standardUserDefaults] setObject:@(owner->_sort) forKey:OGMusicLibrarySortKey];
        owner.navigationItem.rightBarButtonItem.title = OGMusicSortName(owner->_sort);
        [owner sortLibrary];
    } target:self] showInView:self.view];
}

- (void)playLibraryFrom:(TGMusicPlayerItem *)start shuffled:(bool)shuffled
{
    NSMutableArray *items = [_shownItems mutableCopy];
    if (!items.count) return;
    if (shuffled) {
        for (NSUInteger i = items.count; i > 1; i--) [items exchangeObjectAtIndex:i - 1 withObjectAtIndex:arc4random_uniform((uint32_t)i)];
    }
    TGMusicPlayerItem *initial = start ?: items.firstObject;
    TGMusicPlayerPlaylist *playlist = [[TGMusicPlayerPlaylist alloc] initWithVoice:false items:items itemKeyAliases:@{} markItemAsViewed:nil];
    [TGTelegraphInstance.musicPlayer setPlaylist:[SSignal single:playlist] initialItemKey:initial.key metadata:nil];
}

- (void)playChatTrack:(OGMusicCollectionTrack *)entry
{
    TGMusicPlayerItem *start = entry.chatItem;
    if (!start) return;
    NSMutableArray *items = [NSMutableArray array];
    NSMutableSet *otherKeys = [NSMutableSet setWithObject:start.key];
    for (OGMusicCollectionTrack *listed in [OGMusicCollection recentTracks]) {
        if ([listed.key isEqualToString:entry.key]) {
            [items addObject:start];
            continue;
        }
        TGMusicPlayerItem *item = listed.chatItem;
        if (!item || [otherKeys containsObject:item.key]) continue;
        [otherKeys addObject:item.key];
        [items addObject:item];
    }
    if ([items indexOfObjectIdenticalTo:start] == NSNotFound) [items insertObject:start atIndex:0];
    TGMusicPlayerPlaylist *playlist = [[TGMusicPlayerPlaylist alloc] initWithVoice:false items:items itemKeyAliases:@{} markItemAsViewed:nil];
    [TGTelegraphInstance.musicPlayer setPlaylist:[SSignal single:playlist] initialItemKey:start.key metadata:nil];
}

- (void)libraryPlayPressed
{
    [self playLibraryFrom:nil shuffled:false];
}

- (void)libraryShufflePressed
{
    [self playLibraryFrom:nil shuffled:true];
}

- (UIImage *)libraryArtFor:(TGMusicPlayerItem *)item key:(NSString *)key
{
    UIImage *cached = [OGMusicCollection cachedThumbnailForKey:key];
    if (!cached && key && ![_thumbnailRequests containsObject:key])
        [self requestArtwork:[OGMusicCollection thumbnailForItem:item] key:key loaded:nil];
    return cached;
}

- (void)openSaved:(OGTorrentAlbum *)album
{
    OGMusicBrowserController *saved = [self child:OGMusicSaved];
    saved->_album = album;
    OGTorrentTrack *first = album.tracks.firstObject;
    NSMutableArray *editions = [NSMutableArray arrayWithObject:album];
    for (OGTorrentAlbum *candidate in _downloads) {
        OGTorrentTrack *other = candidate.tracks.firstObject;
        if (candidate != album && [candidate.title.lowercaseString isEqual:album.title.lowercaseString] &&
            [other.performer.lowercaseString isEqual:first.performer.lowercaseString]) [editions addObject:candidate];
    }
    saved->_savedEditions = editions;
    saved.title = album.title;
    [self.navigationController pushViewController:saved animated:YES];
}

#pragma mark - Table

- (bool)showsResults
{
    return (_screen == OGMusicSearch && ![self showsHome]) || _screen == OGMusicArtist;
}

- (NSArray *)collectionTracksInSection:(NSInteger)section
{
    if ([self showsHome]) return section == OGMusicHomeLikedSection ? _likedTracks : section == OGMusicHomeHistorySection ? _historyTracks : nil;
    if (_screen == OGMusicLiked) return _likedTracks;
    if (_screen == OGMusicHistory) return _historyTracks;
    return nil;
}

- (bool)likedSection:(NSInteger)section
{
    return _screen == OGMusicLiked || ([self showsHome] && section == OGMusicHomeLikedSection);
}

- (NSUInteger)shownCollectionCountInSection:(NSInteger)section
{
    NSUInteger count = [self collectionTracksInSection:section].count;
    return [self showsHome] ? MIN(count, OGMusicHomeTracks) : count;
}

- (OGMusicCollectionTrack *)collectionTrackAtIndexPath:(NSIndexPath *)path
{
    NSArray *tracks = [self collectionTracksInSection:path.section];
    return path.row < (NSInteger)[self shownCollectionCountInSection:path.section] ? tracks[path.row] : nil;
}

- (bool)collectionMoreAtIndexPath:(NSIndexPath *)path
{
    return [self showsHome] && [self collectionTracksInSection:path.section].count > OGMusicHomeTracks && path.row == (NSInteger)OGMusicHomeTracks;
}

- (NSArray *)homeReleasesInSection:(NSInteger)section
{
    if (![self showsHome]) return nil;
    return section == OGMusicHomeRecentSection ? _recentReleases : section == OGMusicHomeAlbumsSection ? _likedReleases : nil;
}

- (bool)heroAtIndexPath:(NSIndexPath *)path
{
    return OGMusicMaterial() && [self showsHome] && path.section == OGMusicHomeRecentSection && path.row == 0;
}

- (bool)homeReleasesAtIndexPath:(NSIndexPath *)path
{
    return [self homeReleasesInSection:path.section] != nil && ![self heroAtIndexPath:path];
}

- (NSArray *)carouselReleasesInSection:(NSInteger)section
{
    NSArray *releases = [self homeReleasesInSection:section];
    if (!OGMusicMaterial() || section != OGMusicHomeRecentSection || !releases.count) return releases;
    return [releases subarrayWithRange:NSMakeRange(1, releases.count - 1)];
}

- (bool)songsHaveMore
{
    return [self showsResults] && _hits.count > OGMusicTopSongs;
}

- (bool)albumsHaveMore
{
    return [self showsResults] && _releases.count > OGMusicTopAlbums;
}

- (bool)sourcesHaveMore
{
    return [self showsResults] && _sources.count > OGMusicTopAlbums;
}

- (OGRuTrackerArtist *)artistAtIndexPath:(NSIndexPath *)path
{
    if (![self showsResults] || path.section != OGMusicArtistsSection) return nil;
    return path.row < (NSInteger)_artists.count ? _artists[path.row] : nil;
}

- (OGRuTrackerTopic *)releaseAtIndexPath:(NSIndexPath *)path
{
    if (_screen == OGMusicAlbums)
        return path.row < (NSInteger)_releases.count ? _releases[path.row] : nil;
    if (![self showsResults]) return nil;
    NSArray *topics = path.section == OGMusicAlbumsSection ? _releases : path.section == OGMusicSourcesSection ? _sources : nil;
    return path.row < (NSInteger)MIN(topics.count, OGMusicTopAlbums) ? topics[path.row] : nil;
}

- (OGRuTrackerHit *)hitAtIndexPath:(NSIndexPath *)path
{
    if (_screen == OGMusicSongs) return path.row < (NSInteger)_hits.count ? _hits[path.row] : nil;
    if (![self showsResults] || path.section != OGMusicSongsSection) return nil;
    return path.row < (NSInteger)MIN(_hits.count, OGMusicTopSongs) ? _hits[path.row] : nil;
}

- (NSInteger)numberOfSectionsInTableView:(UITableView *)table
{
    if ([self showsHome]) return OGMusicHomeSections;
    if ([self showsResults]) return OGMusicResultSections;
    if (_screen == OGMusicLibrary) return 2;
    if (_screen == OGMusicRelease) return MAX((NSInteger)_sections.count, 1);
    return 1;
}

- (NSInteger)tableView:(UITableView *)table numberOfRowsInSection:(NSInteger)section
{
    if ([self showsHome]) {
        if (section == OGMusicHomeShortcutsSection) return [TGPresentation glossyMessagesStyle] ? (NSInteger)[self shortcutTitles].count : 1;
        NSArray *releases = [self homeReleasesInSection:section];
        if (releases) return (releases.count ? 1 : 0) + (OGMusicMaterial() && section == OGMusicHomeRecentSection && releases.count > 1 ? 1 : 0);
        return [self shownCollectionCountInSection:section] + ([self collectionTracksInSection:section].count > OGMusicHomeTracks ? 1 : 0);
    }
    switch (_screen) {
        case OGMusicHome:
            return 0;
        case OGMusicSearch:
        case OGMusicArtist:
            if (section == OGMusicArtistsSection) return _artists.count;
            if (section == OGMusicSongsSection) return MIN(_hits.count, OGMusicTopSongs) + ([self songsHaveMore] ? 1 : 0);
            if (section == OGMusicAlbumsSection) return MIN(_releases.count, OGMusicTopAlbums) + ([self albumsHaveMore] ? 1 : 0);
            return MIN(_sources.count, OGMusicTopAlbums) + ([self sourcesHaveMore] ? 1 : 0);
        case OGMusicSongs:
            return _hits.count;
        case OGMusicAlbums:
            return _releases.count;
        case OGMusicRelease: {
            if (section >= (NSInteger)_sections.count) return 0;
            NSArray *rows = _sections[section][@"rows"];
            return rows.count;
        }
        case OGMusicLibrary:
            if (section == OGMusicLibraryAlbumsSection) return [self showsLibraryAlbums] ? 1 : 0;
            return _shownItems.count;
        case OGMusicSaved:
            return _album.tracks.count;
        case OGMusicLiked:
        case OGMusicHistory:
            return [self shownCollectionCountInSection:section];
    }
    return 0;
}

- (NSString *)titleForSection:(NSInteger)section
{
    if ([self showsHome]) {
        NSArray *releases = [self homeReleasesInSection:section];
        if (releases) return releases.count ? TGLocalized(section == OGMusicHomeRecentSection ? @"OnegramMusic.Recent" : @"OnegramMusic.LikedAlbums") : nil;
        if (![self collectionTracksInSection:section].count) return nil;
        return TGLocalized(section == OGMusicHomeLikedSection ? @"OnegramMusic.Liked" : @"OnegramMusic.History");
    }
    if ([self showsResults]) {
        if (section == OGMusicArtistsSection) return _artists.count ? TGLocalized(@"OnegramMusic.Artists") : nil;
        if (section == OGMusicSongsSection) return _hits.count ? TGLocalized(@"OnegramMusic.Songs") : nil;
        if (section == OGMusicAlbumsSection) return _releases.count ? TGLocalized(@"OnegramMusic.Albums") : nil;
        return _sources.count ? TGLocalized(@"OnegramMusic.Sources") : nil;
    }
    if (_screen == OGMusicLibrary) {
        if (section == OGMusicLibraryAlbumsSection) return [self showsLibraryAlbums] ? TGLocalized(@"OnegramMusic.Albums") : nil;
        return _shownItems.count ? TGLocalized(@"OnegramMusic.Songs") : nil;
    }
    if (_screen == OGMusicRelease && _sections.count > 1 && section < (NSInteger)_sections.count) {
        NSString *title = _sections[section][@"title"];
        return title.length ? title : nil;
    }
    return nil;
}

- (UIView *)listHeaderWithTitle:(NSString *)title width:(CGFloat)width
{
    UIImageView *header = [[UIImageView alloc] initWithImage:[TGGlossyMessagesStyle tableHeaderImage]];
    header.frame = CGRectMake(0, 0, width, header.image.size.height);
    UILabel *label = [[UILabel alloc] initWithFrame:CGRectMake(12, 0, width - 24, header.image.size.height - 1)];
    label.autoresizingMask = UIViewAutoresizingFlexibleWidth;
    label.backgroundColor = [UIColor clearColor];
    label.font = [TGGlossyMessagesStyle tableHeaderFont];
    label.textColor = _presentation.pallete.sectionHeaderTextColor;
    label.shadowColor = UIColorRGBA(0x000000, 0.4f);
    label.shadowOffset = CGSizeMake(0, 1);
    label.text = title;
    [header addSubview:label];
    return header;
}

- (UIView *)tableView:(UITableView *)table viewForHeaderInSection:(NSInteger)section
{
    NSString *title = [self titleForSection:section];
    if (!title) return nil;
    if ([TGPresentation glossyMessagesStyle]) return [self listHeaderWithTitle:title width:table.bounds.size.width];
    TGPresentationPallete *colors = _presentation.pallete;
    UIView *header = [[UIView alloc] initWithFrame:CGRectMake(0, 0, table.bounds.size.width, OGMusicSectionHeaderHeight)];
    header.backgroundColor = OGMusicPageColor(colors);
    CGFloat height = OGMusicMaterial() ? OGMusicMaterialHeaderHeight : OGMusicSectionHeaderHeight;
    UILabel *label = [[UILabel alloc] initWithFrame:CGRectMake(16 + (OGMusicMaterial() ? 4 : 0), 6, header.bounds.size.width - 32, height - 6)];
    label.autoresizingMask = UIViewAutoresizingFlexibleWidth;
    label.backgroundColor = [UIColor clearColor];
    label.textColor = colors.textColor;
    label.font = [self showsResults] || [self showsHome] || _screen == OGMusicLibrary ? TGBoldSystemFontOfSize(20) : TGBoldSystemFontOfSize(15);
    if (OGMusicMaterial()) label.font = TGBoldSystemFontOfSize(OGMusicMaterialCompact() ? 20 : 22);
    label.text = title;
    [header addSubview:label];
    return header;
}

- (CGFloat)tableView:(UITableView *)table heightForHeaderInSection:(NSInteger)section
{
    if (![self titleForSection:section]) return 0;
    return [TGPresentation glossyMessagesStyle] ? [TGGlossyMessagesStyle tableHeaderImage].size.height : (OGMusicMaterial() ? OGMusicMaterialHeaderHeight : OGMusicSectionHeaderHeight);
}

- (CGFloat)tableView:(UITableView *)table heightForRowAtIndexPath:(NSIndexPath *)indexPath
{
    if ([self heroAtIndexPath:indexPath]) return OGMusicMaterialHeroHeight();
    if ([self showsHome] && indexPath.section == OGMusicHomeShortcutsSection) return [TGPresentation glossyMessagesStyle] ? OGMusicListRowHeight : (OGMusicMaterial() ? OGMusicMaterialShortcutsHeight : OGMusicShortcutsHeight);
    if ([self releaseAtIndexPath:indexPath] || [self artistAtIndexPath:indexPath]) return OGMusicAlbumRowHeight + OGMusicRowGap();
    if ((_screen == OGMusicLibrary && indexPath.section == OGMusicLibraryAlbumsSection) || [self homeReleasesAtIndexPath:indexPath]) return OGMusicCarouselHeight;
    if (([self showsResults] && ![self hitAtIndexPath:indexPath]) || [self collectionMoreAtIndexPath:indexPath]) return [TGPresentation glossyMessagesStyle] ? OGMusicListRowHeight : 48;
    return table.rowHeight;
}

- (void)configureTrackCell:(OGMusicTrackCell *)cell atIndexPath:(NSIndexPath *)indexPath
{
    TGPresentationPallete *colors = _presentation.pallete;
    __weak OGMusicBrowserController *weakSelf = self;
    bool playing = false;
    cell.number.text = nil;
    cell.artworkKey = nil;
    cell.more.hidden = false;
    OGRuTrackerHit *hit = [self hitAtIndexPath:indexPath];
    OGMusicCollectionTrack *entry = [self collectionTrackAtIndexPath:indexPath];
    if (hit) {
        OGRuTrackerTopic *topic = hit.topic;
        NSUInteger file = hit.track.file;
        cell.showsArt = true;
        cell.artworkKey = hit.sourceKey;
        [cell setCover:[self thumbnailForTrack:hit.track topic:topic key:cell.artworkKey] placeholderColor:OGMusicSurfaceColor(colors)];
        cell.name.text = hit.track.title;
        cell.detail.text = OGMusicJoined(@[hit.track.performer ?: topic.artist ?: @"", hit.track.album ?: OGMusicAlbumName(topic)]);
        playing = [self playingFile:file ofTopic:topic];
        OGRuTrackerTrack *menuTrack = hit.track;
        cell.morePressed = ^{ [weakSelf showMenuOfTrack:menuTrack topic:topic]; };
    } else if (entry.fromChat) {
        TGMusicPlayerItem *item = entry.chatItem;
        cell.showsArt = true;
        cell.artworkKey = entry.key;
        [cell setCover:[self libraryArtFor:item key:entry.key] placeholderColor:OGMusicSurfaceColor(colors)];
        cell.name.text = item.title;
        cell.detail.text = item.performer;
        playing = [entry.key isEqualToString:_playingTrackKey];
        cell.more.hidden = true;
        cell.morePressed = nil;
    } else if (entry) {
        OGRuTrackerTopic *topic = entry.topic;
        NSUInteger file = entry.track.file;
        cell.showsArt = true;
        cell.artworkKey = entry.key;
        [cell setCover:[self thumbnailForTrack:entry.track topic:topic key:entry.key] placeholderColor:OGMusicSurfaceColor(colors)];
        cell.name.text = entry.track.title;
        cell.detail.text = OGMusicJoined(@[entry.track.performer ?: topic.artist ?: @"", entry.track.album ?: OGMusicAlbumName(topic)]);
        playing = [self playingFile:file ofTopic:topic];
        OGRuTrackerTrack *menuTrack = entry.track;
        cell.morePressed = ^{ [weakSelf showMenuOfTrack:menuTrack topic:topic]; };
    } else if (_screen == OGMusicRelease) {
        OGRuTrackerTrack *track = _sections[indexPath.section][@"rows"][indexPath.row];
        OGRuTrackerTopic *topic = _topic;
        NSUInteger file = track.file;
        cell.showsArt = false;
        cell.number.text = [NSString stringWithFormat:@"%ld", (long)indexPath.row + 1];
        cell.name.text = track.title;
        cell.detail.text = track.performer ?: topic.artist;
        playing = [self playingFile:file ofTopic:topic];
        cell.morePressed = ^{ [weakSelf showMenuOfTrack:track topic:topic]; };
    } else if (_screen == OGMusicLibrary) {
        TGMusicPlayerItem *item = [self libraryItemAtIndexPath:indexPath];
        cell.showsArt = true;
        cell.artworkKey = [OGMusicCollection thumbnailKeyForItem:item];
        [cell setCover:[self libraryArtFor:item key:cell.artworkKey] placeholderColor:OGMusicSurfaceColor(colors)];
        cell.name.text = item.title;
        cell.detail.text = [item.media isKindOfClass:[OGTorrentTrack class]] ? OGMusicJoined(@[[(OGTorrentTrack *)item.media formatLabel], item.performer ?: @""]) : item.performer;
        playing = [item.key isEqual:_playingItemKey];
        cell.more.hidden = true;
        cell.morePressed = nil;
    } else if (_screen == OGMusicSaved) {
        OGTorrentTrack *track = _album.tracks[indexPath.row];
        cell.showsArt = false;
        cell.number.text = [NSString stringWithFormat:@"%ld", (long)indexPath.row + 1];
        cell.name.text = track.title;
        cell.detail.text = OGMusicJoined(@[track.formatLabel, track.performer ?: @""]);
        playing = [track.key isEqualToString:_playingKey];
        cell.more.hidden = true;
        cell.morePressed = nil;
    }
    cell.status.image = [self saveStatusAtIndexPath:indexPath];
    cell.playing = playing;
    [cell.more setImage:_moreIcon forState:UIControlStateNormal];
    cell.name.textColor = playing ? colors.accentColor : colors.textColor;
    cell.number.textColor = playing ? colors.accentColor : colors.secondaryTextColor;
    cell.detail.textColor = colors.secondaryTextColor;
    if (OGMusicMaterial()) [self applyCardToCell:cell atIndexPath:indexPath];
    [cell setNeedsLayout];
}

- (bool)displaysCardForCell:(UITableViewCell *)cell
{
    return [cell isKindOfClass:[OGMusicTrackCell class]] || [cell isKindOfClass:[OGMusicAlbumCell class]];
}

- (NSInteger)cardCountInSection:(NSInteger)section
{
    NSInteger count = [self tableView:_table numberOfRowsInSection:section];
    if ([self showsHome]) return count - ([self collectionTracksInSection:section].count > OGMusicHomeTracks ? 1 : 0);
    if (![self showsResults]) return count;
    bool more = section == OGMusicSongsSection ? [self songsHaveMore] : section == OGMusicAlbumsSection ? [self albumsHaveMore] : section == OGMusicSourcesSection && [self sourcesHaveMore];
    return count - (more ? 1 : 0);
}

- (void)applyCardToCell:(UITableViewCell *)cell atIndexPath:(NSIndexPath *)indexPath
{
    TGPresentationPallete *colors = _presentation.pallete;
    bool playing = [cell isKindOfClass:[OGMusicTrackCell class]] && ((OGMusicTrackCell *)cell).playing;
    bool first = indexPath.row == 0;
    bool last = indexPath.row + 1 >= [self cardCountInSection:indexPath.section];
    UIImage *(^card)(UIColor *) = ^UIImage *(UIColor *color) {
        return [_presentation.images dialogCardImageWithColor:color sideInset:OGMusicMaterialInset() gap:OGMusicMaterialCardGap first:first last:last];
    };
    UIImageView *background = [cell.backgroundView isKindOfClass:[UIImageView class]] ? (UIImageView *)cell.backgroundView : [[UIImageView alloc] init];
    UIImageView *selected = [cell.selectedBackgroundView isKindOfClass:[UIImageView class]] ? (UIImageView *)cell.selectedBackgroundView : [[UIImageView alloc] init];
    background.image = card(playing ? colors.accentContainerColor : colors.collectionMenuCellBackgroundColor);
    selected.image = card(colors.raisedSurfaceColor);
    if (cell.backgroundView != background) cell.backgroundView = background;
    if (cell.selectedBackgroundView != selected) cell.selectedBackgroundView = selected;
}

- (UITableViewCell *)tableView:(UITableView *)table cellForRowAtIndexPath:(NSIndexPath *)indexPath
{
    TGPresentationPallete *colors = _presentation.pallete;
    UITableViewCell *cell;
    OGRuTrackerTopic *release = [self releaseAtIndexPath:indexPath];
    OGRuTrackerArtist *artist = [self artistAtIndexPath:indexPath];
    if ([self showsHome] && indexPath.section == OGMusicHomeShortcutsSection && [TGPresentation glossyMessagesStyle]) {
        cell = [table dequeueReusableCellWithIdentifier:@"shortcut"];
        if (!cell) {
            cell = [[UITableViewCell alloc] initWithStyle:UITableViewCellStyleDefault reuseIdentifier:@"shortcut"];
            cell.accessoryView = [[UIImageView alloc] initWithImage:[TGGlossyMessagesStyle disclosureImageHighlighted:false] highlightedImage:[TGGlossyMessagesStyle disclosureImageHighlighted:true]];
            cell.textLabel.font = [UIFont boldSystemFontOfSize:17];
            cell.textLabel.backgroundColor = [UIColor clearColor];
            OGMusicStyleListLabels(@[cell.textLabel]);
        }
        cell.textLabel.textColor = colors.textColor;
        cell.textLabel.text = [self shortcutTitles][indexPath.row];
        cell.imageView.image = _shortcutIcons[indexPath.row];
        cell.imageView.highlightedImage = _shortcutHighlightedIcons[indexPath.row];
    } else if ([self showsHome] && indexPath.section == OGMusicHomeShortcutsSection) {
        OGMusicShortcutsCell *shortcuts = (OGMusicShortcutsCell *)[table dequeueReusableCellWithIdentifier:@"shortcuts"];
        if (!shortcuts) shortcuts = [[OGMusicShortcutsCell alloc] initWithStyle:UITableViewCellStyleDefault reuseIdentifier:@"shortcuts"];
        [shortcuts setTitles:[self shortcutTitles] icons:_shortcutIcons textColor:colors.textColor background:OGMusicSurfaceColor(colors)];
        __weak OGMusicBrowserController *weakSelf = self;
        shortcuts.shortcutSelected = ^(NSUInteger index) {
            [weakSelf openShortcut:index];
        };
        cell = shortcuts;
    } else if (artist) {
        OGMusicAlbumCell *row = (OGMusicAlbumCell *)[table dequeueReusableCellWithIdentifier:@"album"];
        if (!row) row = [[OGMusicAlbumCell alloc] initWithStyle:UITableViewCellStyleDefault reuseIdentifier:@"album"];
        row.round = true;
        row.name.textColor = colors.textColor;
        row.detail.textColor = colors.secondaryTextColor;
        row.name.text = artist.name;
        row.detail.text = TGLocalized(@"OnegramMusic.Artist");
        row.info.text = nil;
        [row setCover:artist.picture placeholderColor:OGMusicSurfaceColor(colors)];
        [self requestPicture:artist];
        [row setNeedsLayout];
        cell = row;
    } else if (release) {
        OGMusicAlbumCell *album = (OGMusicAlbumCell *)[table dequeueReusableCellWithIdentifier:@"album"];
        if (!album) album = [[OGMusicAlbumCell alloc] initWithStyle:UITableViewCellStyleDefault reuseIdentifier:@"album"];
        album.round = false;
        album.name.textColor = colors.textColor;
        album.detail.textColor = colors.secondaryTextColor;
        album.info.textColor = colors.accentColor;
        album.name.text = OGMusicAlbumName(release);
        album.detail.text = OGMusicReleaseDetail(release);
        album.info.text = OGMusicReleaseInfo(release);
        [album setCover:release.thumbnail ?: release.cover placeholderColor:OGMusicSurfaceColor(colors)];
        [self requestThumbnail:release];
        [album setNeedsLayout];
        cell = album;
    } else if (([self showsResults] && ![self hitAtIndexPath:indexPath]) || [self collectionMoreAtIndexPath:indexPath]) {
        cell = [table dequeueReusableCellWithIdentifier:@"more"];
        if (!cell) cell = [[UITableViewCell alloc] initWithStyle:UITableViewCellStyleDefault reuseIdentifier:@"more"];
        cell.textLabel.font = TGBoldSystemFontOfSize(15);
        cell.textLabel.textColor = OGMusicMaterial() ? colors.accentColor : colors.secondaryTextColor;
        cell.textLabel.textAlignment = OGMusicMaterial() ? NSTextAlignmentCenter : NSTextAlignmentLeft;
        OGMusicStyleListLabels(@[cell.textLabel]);
        cell.textLabel.backgroundColor = [UIColor clearColor];
        cell.textLabel.text = TGLocalized(@"OnegramMusic.ShowAll");
    } else if (_screen == OGMusicLibrary && indexPath.section == OGMusicLibraryAlbumsSection) {
        OGMusicCarouselCell *carousel = (OGMusicCarouselCell *)[table dequeueReusableCellWithIdentifier:@"carousel"];
        if (!carousel) carousel = [[OGMusicCarouselCell alloc] initWithStyle:UITableViewCellStyleDefault reuseIdentifier:@"carousel"];
        NSMutableArray *titles = [NSMutableArray array];
        NSMutableArray *subtitles = [NSMutableArray array];
        for (OGTorrentAlbum *album in _downloads) {
            [titles addObject:album.title ?: @""];
            OGTorrentTrack *first = album.tracks.firstObject;
            [subtitles addObject:OGMusicJoined(@[first.formatLabel ?: @"", OGMusicTrackCount(album.tracks.count)])];
        }
        [carousel setTitles:titles subtitles:subtitles textColor:colors.textColor secondaryColor:colors.secondaryTextColor];
        for (NSUInteger i = 0; i < _downloads.count; i++)
            [carousel setCover:[_downloads[i] cover] atIndex:i placeholderColor:OGMusicSurfaceColor(colors)];
        __weak OGMusicBrowserController *weakSelf = self;
        carousel.cardSelected = ^(NSUInteger index) {
            OGMusicBrowserController *owner = weakSelf;
            if (owner && index < owner->_downloads.count) [owner openSaved:owner->_downloads[index]];
        };
        cell = carousel;
    } else if ([self heroAtIndexPath:indexPath]) {
        OGMusicHeroCell *hero = (OGMusicHeroCell *)[table dequeueReusableCellWithIdentifier:@"hero"];
        if (!hero) hero = [[OGMusicHeroCell alloc] initWithStyle:UITableViewCellStyleDefault reuseIdentifier:@"hero"];
        OGRuTrackerTopic *topic = _recentReleases[0];
        OGMusicCollectionTrack *entry = [self recentEntryForTopic:topic];
        hero.artworkKey = entry.key;
        [hero setTitle:OGMusicAlbumName(topic) subtitle:topic.artist ?: OGMusicReleaseDetail(topic) colors:colors];
        UIImage *image = entry ? [self thumbnailForTrack:entry.track topic:topic key:entry.key] : (topic.thumbnail ?: topic.cover);
        [hero setCover:topic.cover ?: image placeholderColor:OGMusicSurfaceColor(colors)];
        [self requestCover:topic];
        __weak OGMusicBrowserController *weakSelf = self;
        hero.playPressed = ^{ [weakSelf playTopic:topic file:-1 present:true]; };
        cell = hero;
    } else if ([self homeReleasesAtIndexPath:indexPath]) {
        OGMusicCarouselCell *carousel = (OGMusicCarouselCell *)[table dequeueReusableCellWithIdentifier:@"carousel"];
        if (!carousel) carousel = [[OGMusicCarouselCell alloc] initWithStyle:UITableViewCellStyleDefault reuseIdentifier:@"carousel"];
        NSArray *releases = [self carouselReleasesInSection:indexPath.section];
        NSMutableArray *titles = [NSMutableArray array];
        NSMutableArray *subtitles = [NSMutableArray array];
        for (OGRuTrackerTopic *topic in releases) {
            [titles addObject:OGMusicAlbumName(topic) ?: @""];
            [subtitles addObject:topic.artist ?: OGMusicReleaseDetail(topic) ?: @""];
        }
        [carousel setTitles:titles subtitles:subtitles textColor:colors.textColor secondaryColor:colors.secondaryTextColor];
        NSMutableArray *keys = [NSMutableArray arrayWithCapacity:releases.count];
        for (NSUInteger i = 0; i < releases.count; i++) {
            OGRuTrackerTopic *topic = releases[i];
            OGMusicCollectionTrack *entry = [self recentEntryForTopic:topic];
            [keys addObject:entry.key ?: @""];
            UIImage *image = entry ? [self thumbnailForTrack:entry.track topic:topic key:entry.key] : (topic.thumbnail ?: topic.cover);
            [carousel setCover:image atIndex:i placeholderColor:OGMusicSurfaceColor(colors)];
            if (!entry) [self requestThumbnail:topic];
        }
        carousel.artworkKeys = keys;
        __weak OGMusicBrowserController *weakSelf = self;
        carousel.cardSelected = ^(NSUInteger index) {
            OGMusicBrowserController *owner = weakSelf;
            if (owner && index < releases.count) [owner openRelease:releases[index]];
        };
        cell = carousel;
    } else {
        NSString *identifier = _screen == OGMusicLibrary ? @"download" : @"track";
        OGMusicTrackCell *track = (OGMusicTrackCell *)[table dequeueReusableCellWithIdentifier:identifier];
        if (!track) track = [[OGMusicTrackCell alloc] initWithStyle:UITableViewCellStyleDefault reuseIdentifier:identifier];
        [self configureTrackCell:track atIndexPath:indexPath];
        cell = track;
    }
    cell.backgroundColor = OGMusicPageColor(colors);
    if (OGMusicMaterial()) {
        if ([self displaysCardForCell:cell]) [self applyCardToCell:cell atIndexPath:indexPath];
        else {
            cell.selectedBackgroundView = [[UIView alloc] init];
            cell.selectedBackgroundView.backgroundColor = OGMusicPageColor(colors);
        }
    } else if ([TGPresentation glossyMessagesStyle])
        cell.selectedBackgroundView = [[UIImageView alloc] initWithImage:[TGGlossyMessagesStyle conversationSelectionImage]];
    else {
        cell.selectedBackgroundView = [[UIView alloc] init];
        cell.selectedBackgroundView.backgroundColor = colors.selectionColor;
    }
    return cell;
}

- (BOOL)tableView:(UITableView *)table canEditRowAtIndexPath:(NSIndexPath *)indexPath
{
    return [self libraryItemAtIndexPath:indexPath] != nil || ((_screen == OGMusicLiked || _screen == OGMusicHistory) && [self collectionTrackAtIndexPath:indexPath] != nil);
}

- (UITableViewCellEditingStyle)tableView:(UITableView *)table editingStyleForRowAtIndexPath:(NSIndexPath *)path
{
    return [self tableView:table canEditRowAtIndexPath:path] ? UITableViewCellEditingStyleDelete : UITableViewCellEditingStyleNone;
}

- (void)tableView:(UITableView *)__unused table willBeginEditingRowAtIndexPath:(NSIndexPath *)path
{
    if ([self libraryItemAtIndexPath:path]) {
        _libraryEditing = true;
        [_field resignFirstResponder];
    }
}

- (void)tableView:(UITableView *)__unused table didEndEditingRowAtIndexPath:(NSIndexPath *)__unused path
{
    _libraryEditing = false;
    if (_libraryNeedsReload) {
        _libraryNeedsReload = false;
        [self loadDownloads];
    }
}

- (NSString *)tableView:(UITableView *)table titleForDeleteConfirmationButtonForRowAtIndexPath:(NSIndexPath *)indexPath
{
    return TGLocalized(_screen == OGMusicLiked ? @"OnegramMusic.Unlike" : @"Common.Delete");
}

- (void)tableView:(UITableView *)table commitEditingStyle:(UITableViewCellEditingStyle)style forRowAtIndexPath:(NSIndexPath *)indexPath
{
    OGMusicCollectionTrack *entry = _screen == OGMusicLiked || _screen == OGMusicHistory ? [self collectionTrackAtIndexPath:indexPath] : nil;
    if (entry) {
        if (style != UITableViewCellEditingStyleDelete) return;
        bool liked = _screen == OGMusicLiked;
        NSMutableArray *tracks = [(liked ? _likedTracks : _historyTracks) mutableCopy];
        [tracks removeObjectAtIndex:(NSUInteger)indexPath.row];
        if (liked) _likedTracks = tracks;
        else _historyTracks = tracks;
        [table deleteRowsAtIndexPaths:@[indexPath] withRowAnimation:UITableViewRowAnimationAutomatic];
        if (liked) [OGMusicCollection setLiked:false track:entry];
        else [OGMusicCollection forgetRecentTrack:entry];
        return;
    }
    TGMusicPlayerItem *item = [self libraryItemAtIndexPath:indexPath];
    if (style != UITableViewCellEditingStyleDelete || !item) return;
    _libraryGeneration++;
    if ([item.media isKindOfClass:[OGTorrentTrack class]]) [(OGTorrentTrack *)item.media removeSaved];
    else if (_chatTracks[item.key]) [OGMusicChatTrack forget:_chatTracks[item.key]];
    NSMutableArray *library = [_libraryItems mutableCopy];
    [library removeObjectIdenticalTo:item];
    _libraryItems = library;
    NSMutableArray *shown = [_shownItems mutableCopy];
    [shown removeObjectAtIndex:(NSUInteger)indexPath.row];
    _shownItems = shown;
    [table deleteRowsAtIndexPaths:@[indexPath] withRowAnimation:UITableViewRowAnimationAutomatic];
}

- (void)tableView:(UITableView *)table didSelectRowAtIndexPath:(NSIndexPath *)indexPath
{
    [table deselectRowAtIndexPath:indexPath animated:YES];
    [_field resignFirstResponder];
    OGRuTrackerHit *hit = [self hitAtIndexPath:indexPath];
    if (hit) {
        [self openPlayerWithHit:hit];
        return;
    }
    OGRuTrackerTopic *release = [self releaseAtIndexPath:indexPath];
    if (release) {
        [self openRelease:release];
        return;
    }
    OGRuTrackerArtist *artist = [self artistAtIndexPath:indexPath];
    if (artist) {
        [self openArtist:artist];
        return;
    }
    if ([self showsHome] && indexPath.section == OGMusicHomeShortcutsSection) {
        if ([TGPresentation glossyMessagesStyle]) [self openShortcut:(NSUInteger)indexPath.row];
        return;
    }
    if ([self heroAtIndexPath:indexPath]) {
        [self openRelease:_recentReleases[0]];
        return;
    }
    if ([self homeReleasesAtIndexPath:indexPath]) return;
    if ([self collectionMoreAtIndexPath:indexPath]) {
        [self.navigationController pushViewController:[self child:[self likedSection:indexPath.section] ? OGMusicLiked : OGMusicHistory] animated:YES];
        return;
    }
    OGMusicCollectionTrack *entry = [self collectionTrackAtIndexPath:indexPath];
    if (entry.fromChat) {
        if ([entry.key isEqualToString:_playingTrackKey]) [self togglePlayback];
        else [self playChatTrack:entry];
        return;
    }
    if (entry) {
        if ([self playingFile:entry.track.file ofTopic:entry.topic]) [self togglePlayback];
        else if ([self likedSection:indexPath.section]) [self playLiked:entry];
        else [self playTopic:entry.topic file:(NSInteger)entry.track.file present:false];
        return;
    }
    switch (_screen) {
        case OGMusicHome:
            return;
        case OGMusicSearch:
        case OGMusicArtist:
            if (indexPath.section == OGMusicSongsSection) {
                OGMusicBrowserController *songs = [self child:OGMusicSongs];
                songs->_hits = _hits;
                [self.navigationController pushViewController:songs animated:YES];
            } else if (indexPath.section == OGMusicAlbumsSection || indexPath.section == OGMusicSourcesSection) {
                OGMusicBrowserController *albums = [self child:OGMusicAlbums];
                albums->_releases = indexPath.section == OGMusicAlbumsSection ? _releases : _sources;
                if (indexPath.section == OGMusicSourcesSection) albums.title = TGLocalized(@"OnegramMusic.Sources");
                [self.navigationController pushViewController:albums animated:YES];
            }
            break;
        case OGMusicAlbums:
            break;
        case OGMusicRelease: {
            OGRuTrackerTrack *track = _sections[indexPath.section][@"rows"][indexPath.row];
            if ([self playingFile:track.file ofTopic:_topic]) [self togglePlayback];
            else [self playTopic:_topic file:(NSInteger)track.file present:false];
            break;
        }
        case OGMusicLibrary: {
            TGMusicPlayerItem *item = [self libraryItemAtIndexPath:indexPath];
            if (!item) break;
            if ([item.key isEqual:_playingItemKey]) {
                if (_paused) [TGTelegraphInstance.musicPlayer controlPlay];
                else [TGTelegraphInstance.musicPlayer controlPause];
            } else [self playLibraryFrom:item shuffled:false];
            break;
        }
        case OGMusicSaved: {
            OGTorrentTrack *track = _album.tracks[indexPath.row];
            if ([track.key isEqualToString:_playingKey]) [self playPressed];
            else [self play:_album topic:nil file:(NSInteger)track.index];
            break;
        }
        case OGMusicSongs:
        case OGMusicLiked:
        case OGMusicHistory:
            break;
    }
}

@end
