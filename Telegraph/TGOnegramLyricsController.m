#import "TGOnegramLyricsController.h"

#import <QuartzCore/QuartzCore.h>

#import "../submodules/LegacyComponents/LegacyComponents/LegacyComponents.h"

#import "TGOnegramLyrics.h"
#import "TGMusicPlayer.h"
#import "TGMusicPlayerItem.h"
#import "TGTelegraph.h"
#import "TGPresentation.h"
#import "TGCustomActionSheet.h"

static const CGFloat TGOnegramLyricsVerticalPadding = 9.0f;
static const NSTimeInterval TGOnegramLyricsManualScrollPause = 3.0;

@interface TGOnegramLyricsCell : UITableViewCell

@property (nonatomic) CGFloat horizontalInset;

@end

@implementation TGOnegramLyricsCell

- (void)layoutSubviews
{
    [super layoutSubviews];
    self.textLabel.frame = CGRectInset(self.contentView.bounds, _horizontalInset, 0.0f);
}

@end

@interface TGOnegramLyricsView () <UITableViewDataSource, UITableViewDelegate>
{
    UITableView *_tableView;
    UILabel *_statusLabel;
    UIActivityIndicatorView *_activityIndicator;

    TGMusicPlayerStatus *_status;
    TGMusicPlayerItem *_item;
    TGOnegramLyricsResult *_result;
    int32_t _lookupDuration;
    bool _geniusOnly;
    NSUInteger _lyricsRequest;
    NSInteger _currentLine;
    CFAbsoluteTime _lastManualScroll;
    NSTimer *_timer;

    id<SDisposable> _statusDisposable;
    SMetaDisposable *_lyricsDisposable;
}

@end

@implementation TGOnegramLyricsView

- (instancetype)initWithFrame:(CGRect)frame darkBackground:(bool)darkBackground
{
    self = [super initWithFrame:frame];
    if (self != nil)
    {
        _currentLine = -1;
        _horizontalInset = 20.0f;
        _lineFont = TGBoldSystemFontOfSize(19.0f);
        _lyricsDisposable = [[SMetaDisposable alloc] init];

        _tableView = [[UITableView alloc] initWithFrame:self.bounds style:UITableViewStylePlain];
        _tableView.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
        _tableView.dataSource = self;
        _tableView.delegate = self;
        _tableView.separatorStyle = UITableViewCellSeparatorStyleNone;
        _tableView.backgroundColor = [UIColor clearColor];
        _tableView.showsVerticalScrollIndicator = false;
        [self addSubview:_tableView];

        _statusLabel = [[UILabel alloc] initWithFrame:CGRectInset(self.bounds, 30.0f, 0.0f)];
        _statusLabel.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
        _statusLabel.backgroundColor = [UIColor clearColor];
        _statusLabel.font = TGSystemFontOfSize(16.0f);
        _statusLabel.textAlignment = NSTextAlignmentCenter;
        _statusLabel.numberOfLines = 0;
        _statusLabel.hidden = true;
        [self addSubview:_statusLabel];

        _activityIndicator = [[UIActivityIndicatorView alloc] initWithActivityIndicatorStyle:darkBackground ? UIActivityIndicatorViewStyleWhite : UIActivityIndicatorViewStyleGray];
        _activityIndicator.autoresizingMask = UIViewAutoresizingFlexibleLeftMargin | UIViewAutoresizingFlexibleRightMargin | UIViewAutoresizingFlexibleTopMargin | UIViewAutoresizingFlexibleBottomMargin;
        _activityIndicator.center = CGPointMake(CGRectGetMidX(self.bounds), CGRectGetMidY(self.bounds));
        [self addSubview:_activityIndicator];

        __weak TGOnegramLyricsView *weakSelf = self;
        _statusDisposable = [[[TGTelegraphInstance.musicPlayer playingStatus] deliverOn:[SQueue mainQueue]] startWithNext:^(TGMusicPlayerStatus *status)
        {
            __strong TGOnegramLyricsView *strongSelf = weakSelf;
            if (strongSelf != nil)
                [strongSelf setStatus:status];
        }];
    }
    return self;
}

- (void)dealloc
{
    [_timer invalidate];
    [_statusDisposable dispose];
    [_lyricsDisposable dispose];
}

- (void)setStatusColor:(UIColor *)statusColor
{
    _statusColor = statusColor;
    _statusLabel.textColor = statusColor;
}

- (void)setContentInset:(UIEdgeInsets)contentInset
{
    _contentInset = contentInset;
    _tableView.contentInset = contentInset;
}

- (void)setLineFont:(UIFont *)lineFont
{
    _lineFont = lineFont;
    [_tableView reloadData];
}

- (void)setHorizontalInset:(CGFloat)horizontalInset
{
    _horizontalInset = horizontalInset;
    [_tableView reloadData];
}

- (void)setActive:(bool)active
{
    if (_active == active)
        return;
    _active = active;
    [_timer invalidate];
    _timer = nil;
    if (active)
    {
        _lastManualScroll = 0.0;
        _currentLine = -1;
        [_tableView reloadData];
        [self tick];
    }
}

- (void)showActionsInView:(UIView *)view
{
    NSMutableArray *actions = [[NSMutableArray alloc] init];
    if (_result.lines.count != 0)
        [actions addObject:[[TGActionSheetAction alloc] initWithTitle:TGLocalized(@"OnegramLyrics.Copy") action:@"copy"]];
    if (_item != nil)
    {
        [actions addObject:[[TGActionSheetAction alloc] initWithTitle:TGLocalized(@"OnegramLyrics.Genius") action:@"genius"]];
        [actions addObject:[[TGActionSheetAction alloc] initWithTitle:TGLocalized(@"OnegramLyrics.Reload") action:@"reload"]];
    }
    [actions addObject:[[TGActionSheetAction alloc] initWithTitle:TGLocalized(@"Common.Cancel") action:@"cancel" type:TGActionSheetActionTypeCancel]];
    [[[TGCustomActionSheet alloc] initWithTitle:_result.source.length != 0 ? [[NSString alloc] initWithFormat:TGLocalized(@"OnegramLyrics.Source"), _result.source] : nil actions:actions actionBlock:^(TGOnegramLyricsView *lyricsView, NSString *action)
    {
        if ([action isEqualToString:@"copy"])
            [[UIPasteboard generalPasteboard] setString:[lyricsView->_result plainText]];
        else if ([action isEqualToString:@"genius"])
            [lyricsView loadLyricsFromGenius:true];
        else if ([action isEqualToString:@"reload"])
        {
            [TGOnegramLyrics forgetLyricsForItem:lyricsView->_item duration:lyricsView->_lookupDuration];
            [lyricsView loadLyrics];
        }
    } target:self] showInView:view];
}

- (void)setStatus:(TGMusicPlayerStatus *)status
{
    _status = status;
    TGMusicPlayerItem *item = status.isVoice ? nil : status.item;
    double seconds = status.duration;
    int32_t duration = item != nil && isfinite(seconds) && seconds >= 1.0 && seconds < INT32_MAX ? (int32_t)round(seconds) : 0;
    if (!TGObjectCompare(item.key, _item.key) || item.peerId != _item.peerId || item.conversationId != _item.conversationId || (item == nil) != (_item == nil) || !TGObjectCompare(item.title, _item.title) || !TGObjectCompare(item.performer, _item.performer) || item.duration != _item.duration)
    {
        _item = item;
        _lookupDuration = duration > 0 ? duration : MAX(0, item.duration);
        if (_itemChanged != nil)
            _itemChanged(item);
        [self loadLyrics];
    }
    else if (item != nil && duration > 0 && (_lookupDuration == 0 || abs(duration - _lookupDuration) >= 2))
    {
        _lookupDuration = duration;
        if (!_geniusOnly)
            [self loadLyrics];
    }
    [self tick];
}

- (void)showStatusText:(NSString *)text
{
    _statusLabel.text = text;
    _statusLabel.hidden = text.length == 0;
    _tableView.hidden = text.length != 0;
}

- (void)loadLyrics
{
    [self loadLyricsFromGenius:false];
}

- (void)loadLyricsFromGenius:(bool)geniusOnly
{
    NSUInteger request = ++_lyricsRequest;
    _geniusOnly = geniusOnly;
    TGOnegramLyricsResult *previous = geniusOnly ? _result : nil;
    _result = nil;
    _currentLine = -1;
    [_tableView reloadData];
    [_lyricsDisposable setDisposable:nil];

    if (_item == nil)
    {
        [_activityIndicator stopAnimating];
        [self showStatusText:TGLocalized(@"OnegramLyrics.NothingPlaying")];
        return;
    }

    [self showStatusText:nil];
    [_activityIndicator startAnimating];
    __weak TGOnegramLyricsView *weakSelf = self;
    int32_t duration = _lookupDuration;
    [_lyricsDisposable setDisposable:[[[TGOnegramLyrics lyricsForItem:_item geniusOnly:geniusOnly duration:duration] deliverOn:[SQueue mainQueue]] startWithNext:^(TGOnegramLyricsResult *result)
    {
        __strong TGOnegramLyricsView *strongSelf = weakSelf;
        if (strongSelf == nil || strongSelf->_lyricsRequest != request)
            return;
        [strongSelf->_activityIndicator stopAnimating];
        strongSelf->_result = result;
        if (result.instrumental)
            [strongSelf showStatusText:TGLocalized(@"OnegramLyrics.Instrumental")];
        else
        {
            [strongSelf showStatusText:nil];
            [strongSelf->_tableView reloadData];
            [strongSelf->_tableView setContentOffset:CGPointMake(0.0f, -strongSelf->_tableView.contentInset.top) animated:false];
            [strongSelf tick];
        }
    } error:^(id error)
    {
        __strong TGOnegramLyricsView *strongSelf = weakSelf;
        if (strongSelf == nil || strongSelf->_lyricsRequest != request)
            return;
        [strongSelf->_activityIndicator stopAnimating];
        strongSelf->_geniusOnly = false;
        if (geniusOnly && duration != strongSelf->_lookupDuration)
        {
            [strongSelf loadLyrics];
            return;
        }
        NSString *key = [error isKindOfClass:[NSString class]] ? error : @"OnegramLyrics.NotFound";
        if (previous.lines.count != 0)
        {
            strongSelf->_result = previous;
            [strongSelf->_tableView reloadData];
            [strongSelf tick];
            [[[UIAlertView alloc] initWithTitle:@"Genius" message:TGLocalized(key) delegate:nil cancelButtonTitle:TGLocalized(@"Common.OK") otherButtonTitles:nil] show];
        }
        else
            [strongSelf showStatusText:TGLocalized(key)];
    } completed:nil]];
}

- (void)tick
{
    [_timer invalidate];
    _timer = nil;
    if (!_active || !_result.synced || _result.lines.count == 0)
        return;

    NSTimeInterval delay;
    NSInteger line = [_result lineForStatus:_status nextDelay:&delay];
    if (delay > 0)
        _timer = [TGTimerTarget scheduledMainThreadTimerWithTarget:self action:@selector(tick) interval:delay repeat:false];
    if (line == _currentLine)
        return;

    _currentLine = line;
    for (NSIndexPath *path in _tableView.indexPathsForVisibleRows)
        [self styleCell:[_tableView cellForRowAtIndexPath:path] atIndex:path.row];
    if (line >= 0 && !_tableView.dragging && !_tableView.decelerating && CFAbsoluteTimeGetCurrent() - _lastManualScroll > TGOnegramLyricsManualScrollPause)
        [_tableView scrollToRowAtIndexPath:[NSIndexPath indexPathForRow:line inSection:0] atScrollPosition:UITableViewScrollPositionMiddle animated:true];
}

- (void)styleCell:(UITableViewCell *)cell atIndex:(NSInteger)index
{
    if (!_result.synced)
        cell.textLabel.textColor = _lineColor;
    else if (index == _currentLine)
        cell.textLabel.textColor = _currentLineColor;
    else
        cell.textLabel.textColor = index < _currentLine ? _passedLineColor : _lineColor;
}

- (NSString *)textAtIndex:(NSInteger)index
{
    NSString *text = ((TGOnegramLyricsLine *)_result.lines[(NSUInteger)index]).text;
    return text.length != 0 ? text : (_result.synced ? @"♪" : @" ");
}

- (NSInteger)tableView:(UITableView *)__unused tableView numberOfRowsInSection:(NSInteger)__unused section
{
    return (NSInteger)_result.lines.count;
}

- (CGFloat)tableView:(UITableView *)tableView heightForRowAtIndexPath:(NSIndexPath *)indexPath
{
    CGFloat width = tableView.bounds.size.width - _horizontalInset * 2.0f;
    CGSize size = [[self textAtIndex:indexPath.row] sizeWithFont:_lineFont constrainedToSize:CGSizeMake(width, CGFLOAT_MAX) lineBreakMode:NSLineBreakByWordWrapping];
    return (CGFloat)ceil(size.height) + TGOnegramLyricsVerticalPadding * 2.0f;
}

- (UITableViewCell *)tableView:(UITableView *)tableView cellForRowAtIndexPath:(NSIndexPath *)indexPath
{
    TGOnegramLyricsCell *cell = (TGOnegramLyricsCell *)[tableView dequeueReusableCellWithIdentifier:@"line"];
    if (cell == nil)
    {
        cell = [[TGOnegramLyricsCell alloc] initWithStyle:UITableViewCellStyleDefault reuseIdentifier:@"line"];
        cell.backgroundColor = [UIColor clearColor];
        cell.contentView.backgroundColor = [UIColor clearColor];
        cell.textLabel.backgroundColor = [UIColor clearColor];
        cell.textLabel.numberOfLines = 0;
        cell.textLabel.lineBreakMode = NSLineBreakByWordWrapping;
        cell.selectionStyle = UITableViewCellSelectionStyleNone;
        cell.indentationWidth = 0.0f;
    }
    cell.horizontalInset = _horizontalInset;
    cell.textLabel.font = _lineFont;
    cell.textLabel.text = [self textAtIndex:indexPath.row];
    [self styleCell:cell atIndex:indexPath.row];
    return cell;
}

- (void)tableView:(UITableView *)__unused tableView didSelectRowAtIndexPath:(NSIndexPath *)indexPath
{
    if (!_active || !_result.synced || !_item || (NSUInteger)indexPath.row >= _result.lines.count)
        return;
    TGOnegramLyricsLine *line = _result.lines[(NSUInteger)indexPath.row];
    _lastManualScroll = 0.0;
    [TGTelegraphInstance.musicPlayer controlSeekToSeconds:line.time forItem:_item];
}

- (void)scrollViewWillBeginDragging:(UIScrollView *)__unused scrollView
{
    _lastManualScroll = CFAbsoluteTimeGetCurrent();
}

- (void)scrollViewDidEndDragging:(UIScrollView *)__unused scrollView willDecelerate:(BOOL)__unused decelerate
{
    _lastManualScroll = CFAbsoluteTimeGetCurrent();
}

@end

@interface TGOnegramLyricsController ()
{
    TGOnegramLyricsView *_lyricsView;
}

@end

@implementation TGOnegramLyricsController

+ (void)presentFromController:(UIViewController *)controller presentation:(TGPresentation *)presentation
{
    TGOnegramLyricsController *lyricsController = [[TGOnegramLyricsController alloc] init];
    lyricsController.presentation = presentation ?: [TGPresentation current];
    TGNavigationController *navigationController = [TGNavigationController navigationControllerWithControllers:@[lyricsController]];
    if (iosMajorVersion() <= 4)
        [controller presentModalViewController:navigationController animated:true];
    else
        [controller presentViewController:navigationController animated:true completion:nil];
}

- (instancetype)init
{
    self = [super init];
    if (self != nil)
    {
        self.title = TGLocalized(@"OnegramLyrics.Title");
        [self setLeftBarButtonItem:[[UIBarButtonItem alloc] initWithTitle:TGLocalized(@"Common.Done") style:UIBarButtonItemStyleDone target:self action:@selector(donePressed)]];
        [self setRightBarButtonItem:[[UIBarButtonItem alloc] initWithBarButtonSystemItem:UIBarButtonSystemItemAction target:self action:@selector(actionsPressed)]];
    }
    return self;
}

- (void)loadView
{
    [super loadView];

    TGPresentationPallete *pallete = _presentation.pallete;
    self.view.backgroundColor = pallete.backgroundColor;

    _lyricsView = [[TGOnegramLyricsView alloc] initWithFrame:self.view.bounds darkBackground:pallete.isDark];
    _lyricsView.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
    _lyricsView.lineColor = pallete.textColor;
    _lyricsView.currentLineColor = pallete.accentColor;
    _lyricsView.passedLineColor = pallete.secondaryTextColor;
    _lyricsView.statusColor = pallete.secondaryTextColor;
    _lyricsView.contentInset = UIEdgeInsetsMake(self.controllerInset.top + 12.0f, 0.0f, self.controllerInset.bottom + 40.0f, 0.0f);
    __weak TGOnegramLyricsController *weakSelf = self;
    _lyricsView.itemChanged = ^(TGMusicPlayerItem *item)
    {
        __strong TGOnegramLyricsController *strongSelf = weakSelf;
        if (strongSelf != nil)
            strongSelf.title = item.title.length != 0 ? item.title : TGLocalized(@"OnegramLyrics.Title");
    };
    [self.view addSubview:_lyricsView];
}

- (void)controllerInsetUpdated:(UIEdgeInsets)previousInset
{
    [super controllerInsetUpdated:previousInset];
    _lyricsView.contentInset = UIEdgeInsetsMake(self.controllerInset.top + 12.0f, 0.0f, self.controllerInset.bottom + 40.0f, 0.0f);
}

- (void)viewWillAppear:(BOOL)animated
{
    [super viewWillAppear:animated];
    _lyricsView.active = true;
}

- (void)viewDidDisappear:(BOOL)animated
{
    [super viewDidDisappear:animated];
    _lyricsView.active = false;
}

- (void)donePressed
{
    if (iosMajorVersion() <= 4)
        [self.navigationController dismissModalViewControllerAnimated:true];
    else
        [self.navigationController dismissViewControllerAnimated:true completion:nil];
}

- (void)actionsPressed
{
    [_lyricsView showActionsInView:self.view];
}

@end
