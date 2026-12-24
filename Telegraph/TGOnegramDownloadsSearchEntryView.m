#import "TGOnegramDownloadsSearchEntryView.h"

#import "../submodules/LegacyComponents/LegacyComponents/LegacyComponents.h"

#import "TGPresentation.h"
#import "TGOnegramDownloads.h"

static const CGFloat TGOnegramDownloadsSearchEntryHeight = 44.0f;

@interface TGOnegramDownloadsSearchEntryView ()
{
    __weak UITableView *_tableView;
    TGPresentation *_presentation;
    void (^_pressed)(void);
    id<SDisposable> _snapshotDisposable;

    UIButton *_button;
    UILabel *_titleLabel;
    UILabel *_statusLabel;
    UIImageView *_disclosureView;
    UIView *_separatorView;
}

@end

@implementation TGOnegramDownloadsSearchEntryView

- (instancetype)initWithTableView:(UITableView *)tableView presentation:(TGPresentation *)presentation pressed:(void (^)(void))pressed
{
    self = [super initWithFrame:CGRectMake(0.0f, 0.0f, tableView.frame.size.width, 0.0f)];
    if (self != nil)
    {
        _tableView = tableView;
        _presentation = presentation;
        _pressed = [pressed copy];

        self.autoresizingMask = UIViewAutoresizingFlexibleWidth;
        self.clipsToBounds = true;
        self.hidden = true;
        self.backgroundColor = presentation.pallete.backgroundColor;

        _button = [[UIButton alloc] init];
        _button.exclusiveTouch = true;
        _button.accessibilityLabel = TGLocalized(@"OnegramDownloads.Title");
        [_button addTarget:self action:@selector(buttonPressed) forControlEvents:UIControlEventTouchUpInside];
        [_button addTarget:self action:@selector(buttonHighlighted) forControlEvents:UIControlEventTouchDown | UIControlEventTouchDragEnter];
        [_button addTarget:self action:@selector(buttonUnhighlighted) forControlEvents:UIControlEventTouchUpInside | UIControlEventTouchUpOutside | UIControlEventTouchCancel | UIControlEventTouchDragExit];
        [self addSubview:_button];

        _titleLabel = [[UILabel alloc] init];
        _titleLabel.backgroundColor = [UIColor clearColor];
        _titleLabel.font = TGSystemFontOfSize(17.0f);
        _titleLabel.textColor = presentation.pallete.textColor;
        _titleLabel.text = TGLocalized(@"OnegramDownloads.Title");
        _titleLabel.userInteractionEnabled = false;
        [self addSubview:_titleLabel];

        _statusLabel = [[UILabel alloc] init];
        _statusLabel.backgroundColor = [UIColor clearColor];
        _statusLabel.font = TGSystemFontOfSize(15.0f);
        _statusLabel.textColor = presentation.pallete.secondaryTextColor;
        _statusLabel.textAlignment = NSTextAlignmentRight;
        _statusLabel.userInteractionEnabled = false;
        [self addSubview:_statusLabel];

        _disclosureView = [[UIImageView alloc] initWithImage:presentation.images.collectionMenuDisclosureIcon];
        [self addSubview:_disclosureView];

        _separatorView = [[UIView alloc] init];
        _separatorView.backgroundColor = presentation.pallete.separatorColor;
        [self addSubview:_separatorView];

        __weak TGOnegramDownloadsSearchEntryView *weakSelf = self;
        _snapshotDisposable = [[[[TGOnegramDownloads instance] snapshots] deliverOn:[SQueue mainQueue]] startWithNext:^(TGOnegramDownloadsSnapshot *snapshot)
        {
            __strong TGOnegramDownloadsSearchEntryView *strongSelf = weakSelf;
            if (strongSelf != nil)
                [strongSelf setSnapshot:snapshot];
        }];
    }
    return self;
}

- (void)dealloc
{
    [_snapshotDisposable dispose];
}

- (void)setSnapshot:(TGOnegramDownloadsSnapshot *)snapshot
{
    NSString *status = [snapshot hasRunningItems] ? TGLocalized(@"OnegramDownloads.Downloading") : nil;
    if (!TGStringCompare(status, _statusLabel.text))
    {
        _statusLabel.text = status;
        [self setNeedsLayout];
    }

    CGFloat height = [snapshot isEmpty] ? 0.0f : TGOnegramDownloadsSearchEntryHeight;
    CGRect frame = self.frame;
    if (ABS(frame.size.height - height) < FLT_EPSILON)
        return;
    frame.size.height = height;
    self.frame = frame;
    self.hidden = height < FLT_EPSILON;

    UITableView *tableView = _tableView;
    if (tableView.tableHeaderView == self)
        tableView.tableHeaderView = self;
}

- (void)buttonPressed
{
    if (_pressed != nil)
        _pressed();
}

- (void)buttonHighlighted
{
    _button.backgroundColor = _presentation.pallete.selectionColor;
}

- (void)buttonUnhighlighted
{
    _button.backgroundColor = [UIColor clearColor];
}

- (void)layoutSubviews
{
    [super layoutSubviews];

    CGSize size = self.bounds.size;
    UIEdgeInsets safeAreaInset = [TGViewController safeAreaInsetForOrientation:[[UIApplication sharedApplication] statusBarOrientation]];
    CGFloat height = TGOnegramDownloadsSearchEntryHeight;
    CGFloat originX = 15.0f + safeAreaInset.left;
    CGFloat maxX = size.width - 15.0f - safeAreaInset.right;

    _button.frame = CGRectMake(0.0f, 0.0f, size.width, height);

    CGSize disclosureSize = _disclosureView.image.size;
    _disclosureView.frame = CGRectMake(maxX - disclosureSize.width, CGFloor((height - disclosureSize.height) / 2.0f), disclosureSize.width, disclosureSize.height);
    maxX -= disclosureSize.width + 8.0f;

    CGFloat availableWidth = MAX(0.0f, maxX - originX);
    CGFloat titleWidth = MIN(availableWidth, CGCeil([_titleLabel sizeThatFits:CGSizeMake(availableWidth, height)].width));
    _titleLabel.frame = CGRectMake(originX, 0.0f, titleWidth, height);
    _statusLabel.frame = CGRectMake(originX + titleWidth + 8.0f, 0.0f, MAX(0.0f, availableWidth - titleWidth - 8.0f), height);

    CGFloat separatorHeight = TGScreenPixel;
    _separatorView.frame = CGRectMake(0.0f, height - separatorHeight, size.width, separatorHeight);
}

@end
