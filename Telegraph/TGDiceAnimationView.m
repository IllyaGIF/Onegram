#import "TGDiceAnimationView.h"

#import "../submodules/LegacyComponents/LegacyComponents/LegacyComponents.h"

#import "TGAnimatedStickerView.h"
#import "TGDiceStore.h"
#import "TGOnegramPowerSaving.h"
#import "TGOnegramSettings.h"

static const NSTimeInterval TGDiceSlotMachineWinDelay = 1.5;

static bool TGDiceAnimationsEnabled(void)
{
    return [TGOnegramSettings boolForKey:TGOnegramSettingMessagesAnimatedStickers] && ![TGOnegramPowerSaving restricts:TGOnegramPowerSavingOptionStickers];
}

@interface TGDiceTrackView : UIView
{
    TGAnimatedStickerView *_currentView;
    TGAnimatedStickerView *_nextView;
    bool _currentLoops;
    bool _currentFinished;
    bool _nextReady;
    bool _nextLoops;
    NSString *_queuedFile;
}

@property (nonatomic, copy) void (^trackStarted)(bool loops);

- (void)showLoop:(NSString *)filePath;
- (void)playOnce:(NSString *)filePath;
- (void)showFinalFrame:(NSString *)filePath;
- (void)showInitialFrame:(NSString *)filePath;
- (void)reset;

@end

@implementation TGDiceTrackView

- (TGAnimatedStickerView *)animationViewForFile:(NSString *)filePath
{
    TGAnimatedStickerView *view = [[TGAnimatedStickerView alloc] initWithFrame:self.bounds];
    view.ignoresPlayingLimit = true;
    view.playing = false;
    [self addSubview:view];
    return view;
}

- (void)loadFile:(NSString *)filePath inView:(TGAnimatedStickerView *)view
{
    [view setAnimationFilePath:filePath key:[@"dice_" stringByAppendingString:[[filePath stringByDeletingLastPathComponent].lastPathComponent stringByAppendingString:filePath.lastPathComponent]] placeholderImage:nil];
}

- (void)reset
{
    _currentView.playbackFinished = nil;
    _nextView.readyBlock = nil;
    [_currentView removeFromSuperview];
    [_nextView removeFromSuperview];
    _currentView = nil;
    _nextView = nil;
    _queuedFile = nil;
    _currentLoops = false;
    _currentFinished = false;
    _nextReady = false;
}

- (void)showStillFile:(NSString *)filePath onLastFrame:(bool)onLastFrame
{
    [self reset];
    _currentFinished = true;
    _currentView = [self animationViewForFile:filePath];
    _currentView.loops = false;
    _currentView.restsOnLastFrame = onLastFrame;
    [self loadFile:filePath inView:_currentView];
}

- (void)showFinalFrame:(NSString *)filePath
{
    [self showStillFile:filePath onLastFrame:true];
}

- (void)showInitialFrame:(NSString *)filePath
{
    [self showStillFile:filePath onLastFrame:false];
}

- (void)showLoop:(NSString *)filePath
{
    [self enqueueFile:filePath loops:true];
}

- (void)playOnce:(NSString *)filePath
{
    bool rollingIsLoading = _currentView == nil && _nextView != nil && _nextLoops;
    if (rollingIsLoading)
        _queuedFile = filePath;
    else
        [self enqueueFile:filePath loops:false];
}

- (void)enqueueFile:(NSString *)filePath loops:(bool)loops
{
    _nextView.readyBlock = nil;
    [_nextView removeFromSuperview];
    _nextReady = false;
    _nextLoops = loops;
    _nextView = [self animationViewForFile:filePath];
    _nextView.alpha = _currentView == nil ? 1.0f : 0.0f;
    
    __weak TGDiceTrackView *weakSelf = self;
    _nextView.readyBlock = ^
    {
        __strong TGDiceTrackView *strongSelf = weakSelf;
        [strongSelf nextTrackBecameReady];
    };
    [self loadFile:filePath inView:_nextView];
}

- (void)nextTrackBecameReady
{
    _nextView.readyBlock = nil;
    _nextReady = true;
    if (_currentView == nil || _currentFinished)
        [self startNextTrack];
    else if (_currentLoops)
        _currentView.loops = false;
}

- (void)startNextTrack
{
    if (!_nextReady)
        return;
    TGAnimatedStickerView *previousView = _currentView;
    previousView.playbackFinished = nil;
    _currentView = _nextView;
    _nextView = nil;
    _nextReady = false;
    _currentLoops = _nextLoops;
    _currentFinished = false;
    
    __weak TGDiceTrackView *weakSelf = self;
    _currentView.playbackFinished = ^
    {
        __strong TGDiceTrackView *strongSelf = weakSelf;
        [strongSelf currentTrackFinished];
    };
    _currentView.alpha = 1.0f;
    [previousView removeFromSuperview];
    _currentView.loops = _currentLoops;
    [_currentView restart];
    if (_trackStarted)
        _trackStarted(_currentLoops);
    
    NSString *queuedFile = _queuedFile;
    _queuedFile = nil;
    if (queuedFile != nil)
        [self enqueueFile:queuedFile loops:false];
}

- (void)currentTrackFinished
{
    _currentFinished = true;
    [self startNextTrack];
}

- (void)layoutSubviews
{
    [super layoutSubviews];
    _currentView.frame = self.bounds;
    _nextView.frame = self.bounds;
}

@end

@interface TGDiceAnimationView ()
{
    NSString *_emoji;
    int32_t _value;
    bool _configured;
    bool _rolling;
    NSUInteger _generation;
    NSMutableArray *_tracks;
    UILabel *_emojiLabel;
}

@property (nonatomic, strong) NSString *viewIdentifier;
@property (nonatomic, strong) NSString *viewStateIdentifier;

@end

@implementation TGDiceAnimationView

- (instancetype)initWithFrame:(CGRect)frame
{
    self = [super initWithFrame:frame];
    if (self != nil)
    {
        self.backgroundColor = [UIColor clearColor];
        self.userInteractionEnabled = false;
        _tracks = [[NSMutableArray alloc] init];
        
        _emojiLabel = [[UILabel alloc] initWithFrame:self.bounds];
        _emojiLabel.backgroundColor = [UIColor clearColor];
        _emojiLabel.textAlignment = NSTextAlignmentCenter;
        _emojiLabel.font = TGEmojiFontOfSize(68.0f);
        [self addSubview:_emojiLabel];
    }
    return self;
}

- (void)willBecomeRecycled
{
    [self reset];
}

- (void)reset
{
    _generation++;
    for (TGDiceTrackView *track in _tracks)
    {
        track.trackStarted = nil;
        [track reset];
        [track removeFromSuperview];
    }
    [_tracks removeAllObjects];
    _emoji = nil;
    _value = 0;
    _configured = false;
    _rolling = false;
    _succeeded = nil;
}

- (bool)animatesPlayback
{
#if defined(ONEGRAM_ARMV6)
    if ([self isSlotMachine])
        return false;
#endif
    return TGDiceAnimationsEnabled();
}

- (bool)isSlotMachine
{
    return [_emoji isEqualToString:@"🎰"];
}

+ (NSString *)bundledAnimationNamed:(NSString *)name
{
    return [[NSBundle mainBundle] pathForResource:name ofType:@"tgs"];
}

+ (NSString *)bundledRollingAnimationForEmoji:(NSString *)emoji
{
    NSString *name = @{@"🎲": @"Dice_Rolling", @"🎯": @"Darts_Aiming", @"🏀": @"Basketball_Bouncing", @"⚽": @"Football_Bouncing", @"🎳": @"Bowling_Aiming"}[emoji];
    return name == nil ? nil : [self bundledAnimationNamed:name];
}

- (void)createTracksWithCount:(NSUInteger)count
{
    while (_tracks.count < count)
    {
        TGDiceTrackView *track = [[TGDiceTrackView alloc] initWithFrame:self.bounds];
        [_tracks addObject:track];
        [self addSubview:track];
    }
}

- (void)setEmoji:(NSString *)emoji value:(int32_t)value rolls:(bool)rolls
{
    NSString *strippedEmoji = [TGDiceStore strippedEmoji:emoji];
    if (_configured && [_emoji isEqualToString:strippedEmoji] && _value == value)
        return;
    
    bool wasRolling = _configured && _rolling && [_emoji isEqualToString:strippedEmoji];
    if (_configured && !wasRolling)
    {
        void (^succeeded)(bool) = _succeeded;
        [self reset];
        _succeeded = succeeded;
    }
    _configured = true;
    _emoji = strippedEmoji;
    _value = value;
    _emojiLabel.text = strippedEmoji;
    _emojiLabel.hidden = [self isSlotMachine];
    
    bool animated = [self animatesPlayback];
    bool startsRolling = !wasRolling && (value == 0 || rolls);
    _rolling = value == 0;
    if ([self isSlotMachine])
        [self updateSlotMachineStartingRoll:startsRolling finishing:value != 0 && (wasRolling || rolls) animated:animated];
    else
        [self updateDiceStartingRoll:startsRolling finishing:value != 0 && (wasRolling || rolls) animated:animated];
}

- (void)updateDiceStartingRoll:(bool)startsRolling finishing:(bool)finishing animated:(bool)animated
{
    [self createTracksWithCount:1];
    TGDiceTrackView *track = _tracks[0];
    NSString *rollingFile = [TGDiceAnimationView bundledRollingAnimationForEmoji:_emoji];
    if (startsRolling && rollingFile != nil)
    {
        _emojiLabel.hidden = true;
        if (animated)
            [track showLoop:rollingFile];
        else
            [track showInitialFrame:rollingFile];
    }
    if (_value == 0 && rollingFile != nil)
        return;
    
    NSUInteger generation = _generation;
    int32_t value = _value;
    __weak TGDiceAnimationView *weakSelf = self;
    [TGDiceStore loadDocumentsForEmoji:_emoji completion:^(NSArray *documents)
    {
        if (value < 0 || (NSUInteger)value >= documents.count)
            return;
        [TGAnimatedStickerView ensureFileForDocument:documents[(NSUInteger)value] completion:^(NSString *filePath)
        {
            __strong TGDiceAnimationView *strongSelf = weakSelf;
            if (strongSelf == nil || filePath == nil || strongSelf->_generation != generation || strongSelf->_value != value)
                return;
            strongSelf->_emojiLabel.hidden = true;
            if (value == 0)
            {
                if (animated)
                    [track showLoop:filePath];
                else
                    [track showInitialFrame:filePath];
            }
            else if (finishing && animated)
            {
                track.trackStarted = ^(bool loops)
                {
                    __strong TGDiceAnimationView *trackOwner = weakSelf;
                    if (!loops)
                        [trackOwner scheduleDiceSuccess];
                };
                [track playOnce:filePath];
            }
            else
                [track showFinalFrame:filePath];
        }];
    }];
}

- (void)scheduleDiceSuccess
{
    NSTimeInterval delay = 0.0;
    if ([TGDiceStore successForEmoji:_emoji value:_value delay:&delay])
        [self notifySuccessAfterDelay:delay showsConfetti:true];
}

- (void)notifySuccessAfterDelay:(NSTimeInterval)delay showsConfetti:(bool)showsConfetti
{
    if (_succeeded == nil)
        return;
    NSUInteger generation = _generation;
    __weak TGDiceAnimationView *weakSelf = self;
    TGDispatchAfter(delay, dispatch_get_main_queue(), ^
    {
        __strong TGDiceAnimationView *strongSelf = weakSelf;
        if (strongSelf != nil && strongSelf->_generation == generation && strongSelf->_succeeded != nil)
            strongSelf->_succeeded(showsConfetti);
    });
}

- (void)updateSlotMachineStartingRoll:(bool)startsRolling finishing:(bool)finishing animated:(bool)animated
{
    [self createTracksWithCount:5];
    TGDiceTrackView *backTrack = _tracks[0];
    TGDiceTrackView *frontTrack = _tracks[4];
    NSString *backFile = [TGDiceAnimationView bundledAnimationNamed:@"Slot_Back_Win"];
    NSString *frontFile = [TGDiceAnimationView bundledAnimationNamed:@"Slot_Front_Pull"];
    NSArray *reelPrefixes = @[@"Slot_L_", @"Slot_M_", @"Slot_R_"];
    
    if (startsRolling)
    {
        [backTrack showInitialFrame:backFile];
        if (animated)
            [frontTrack playOnce:frontFile];
        else
            [frontTrack showFinalFrame:frontFile];
        for (NSUInteger reel = 0; reel < 3; reel++)
        {
            NSString *spinningFile = [TGDiceAnimationView bundledAnimationNamed:[reelPrefixes[reel] stringByAppendingString:@"Spinning"]];
            if (animated)
                [(TGDiceTrackView *)_tracks[reel + 1] showLoop:spinningFile];
            else
                [(TGDiceTrackView *)_tracks[reel + 1] showInitialFrame:spinningFile];
        }
    }
    if (_value == 0)
        return;
    
    int32_t combination = _value - 1;
    int32_t symbols[3] = {combination & 3, (combination >> 2) & 3, (combination >> 4) & 3};
    bool sameSymbols = symbols[0] == symbols[1] && symbols[1] == symbols[2];
    bool jackpot = sameSymbols && symbols[0] == 3;
    NSArray *symbolNames = @[@"Bar", @"Berries", @"Lemon", jackpot ? @"7_Win" : @"7"];
    
    if (!finishing || !animated)
    {
        [backTrack showInitialFrame:backFile];
        [frontTrack showFinalFrame:frontFile];
    }
    for (NSUInteger reel = 0; reel < 3; reel++)
    {
        NSString *symbolFile = [TGDiceAnimationView bundledAnimationNamed:[reelPrefixes[reel] stringByAppendingString:symbolNames[(NSUInteger)symbols[reel]]]];
        if (finishing && animated)
            [(TGDiceTrackView *)_tracks[reel + 1] playOnce:symbolFile];
        else
            [(TGDiceTrackView *)_tracks[reel + 1] showFinalFrame:symbolFile];
    }
    
    if (finishing && animated && sameSymbols)
    {
        NSUInteger generation = _generation;
        __weak TGDiceAnimationView *weakSelf = self;
        TGDispatchAfter(TGDiceSlotMachineWinDelay, dispatch_get_main_queue(), ^
        {
            __strong TGDiceAnimationView *strongSelf = weakSelf;
            if (strongSelf != nil && strongSelf->_generation == generation)
                [backTrack playOnce:backFile];
        });
        [self notifySuccessAfterDelay:TGDiceSlotMachineWinDelay showsConfetti:jackpot];
    }
}

- (void)layoutSubviews
{
    [super layoutSubviews];
    _emojiLabel.frame = self.bounds;
    for (TGDiceTrackView *track in _tracks)
        track.frame = self.bounds;
}

@end

@interface TGDiceAnimationViewModel ()
{
    NSString *_emoji;
    int32_t _value;
    bool _rollsOnAppearance;
}

@end

@implementation TGDiceAnimationViewModel

- (instancetype)initWithEmoji:(NSString *)emoji value:(int32_t)value rollsOnAppearance:(bool)rollsOnAppearance
{
    self = [super init];
    if (self != nil)
    {
        _emoji = emoji;
        _value = value;
        _rollsOnAppearance = rollsOnAppearance;
        self.skipDrawInContext = true;
        self.viewUserInteractionDisabled = true;
    }
    return self;
}

- (Class)viewClass
{
    return [TGDiceAnimationView class];
}

- (void)bindViewToContainer:(UIView *)container viewStorage:(TGModernViewStorage *)viewStorage
{
    [super bindViewToContainer:container viewStorage:viewStorage];
    TGDiceAnimationView *view = (TGDiceAnimationView *)[self boundView];
    view.succeeded = _succeeded;
    [view setEmoji:_emoji value:_value rolls:_rollsOnAppearance];
    _rollsOnAppearance = false;
}

- (void)setValue:(int32_t)value
{
    if (_value == value)
        return;
    _value = value;
    [(TGDiceAnimationView *)[self boundView] setEmoji:_emoji value:value rolls:false];
}

- (void)unbindView:(TGModernViewStorage *)viewStorage
{
    ((TGDiceAnimationView *)[self boundView]).succeeded = nil;
    [super unbindView:viewStorage];
}

@end
