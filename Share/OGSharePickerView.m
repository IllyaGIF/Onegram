#import "OGSharePickerView.h"
#import "OGSharePeerCell.h"
#import "OGShareStyle.h"

#import "../OnegramExtensions/OGExtensionPeer.h"

static NSString *const OGSharePeerCellIdentifier = @"OGSharePeerCell";
static const CGFloat OGSharePickerHeaderHeight = 68.0f;
static const CGFloat OGSharePickerMaximumGridHeight = 360.0f;
static const CGFloat OGSharePickerSendButtonHeight = 57.0f;
static const CGFloat OGSharePickerFieldHeight = 40.0f;
static const CGFloat OGSharePickerFieldMargin = 12.0f;
static const CGFloat OGSharePickerSearchMargin = 14.0f;
static const CGFloat OGSharePickerSearchHeight = 36.0f;
static const CGFloat OGSharePickerButtonSide = 52.0f;
static const CGFloat OGSharePickerBadgeHeight = 22.0f;
static const CGFloat OGSharePickerBadgeSpacing = 8.0f;
static const NSUInteger OGSharePickerCommentLines = 3;

@interface OGSharePickerView () <UICollectionViewDataSource, UICollectionViewDelegate, UITextFieldDelegate, UITextViewDelegate>

@end

@implementation OGSharePickerView
{
    NSMutableArray *_dialogs;
    NSArray *_contacts;
    NSArray *_visiblePeers;
    NSMutableArray *_selectedPeers;
    bool _isSearching;

    UIView *_titleContainer;
    UILabel *_titleLabel;
    UILabel *_subtitleLabel;
    UIButton *_searchButton;
    UIView *_searchContainer;
    UITextField *_searchField;
    UIButton *_searchCancelButton;

    UICollectionView *_gridView;
    UILabel *_emptyLabel;

    UIView *_sendContainer;
    UIImageView *_commentBackgroundView;
    UITextView *_commentView;
    UILabel *_commentPlaceholder;
    UIButton *_sendButton;
    UIImageView *_badgeView;
    UILabel *_badgeLabel;
}

- (instancetype)initWithDialogs:(NSArray *)dialogs contacts:(NSArray *)contacts
{
    self = [super initWithFrame:CGRectZero];
    if (self != nil)
    {
        _dialogs = [dialogs mutableCopy];
        _contacts = contacts;
        _visiblePeers = [_dialogs copy];
        _selectedPeers = [[NSMutableArray alloc] init];
        [self createHeader];
        [self createGrid];
        [self createSendRow];
        [self updateSelection];
    }
    return self;
}

- (void)createHeader
{
    _titleContainer = [[UIView alloc] init];
    [self.cardView addSubview:_titleContainer];

    _titleLabel = [[UILabel alloc] init];
    _titleLabel.font = OGShareMediumFont(18.0f);
    _titleLabel.textColor = [UIColor blackColor];
    _titleLabel.textAlignment = NSTextAlignmentCenter;
    _titleLabel.text = NSLocalizedString(@"ShareMenu.ShareTo", nil);
    [_titleContainer addSubview:_titleLabel];

    _subtitleLabel = [[UILabel alloc] init];
    _subtitleLabel.font = [UIFont systemFontOfSize:12.0f];
    _subtitleLabel.textColor = OGShareSecondaryTextColor();
    _subtitleLabel.textAlignment = NSTextAlignmentCenter;
    [_titleContainer addSubview:_subtitleLabel];

    _searchButton = [UIButton buttonWithType:UIButtonTypeCustom];
    [_searchButton setImage:[UIImage imageNamed:@"ShareSearchIcon"] forState:UIControlStateNormal];
    _searchButton.accessibilityLabel = NSLocalizedString(@"Common.Search", nil);
    [_searchButton addTarget:self action:@selector(searchPressed) forControlEvents:UIControlEventTouchUpInside];
    [_titleContainer addSubview:_searchButton];

    _searchContainer = [[UIView alloc] init];
    _searchContainer.alpha = 0.0f;
    [self.cardView addSubview:_searchContainer];

    _searchField = [[UITextField alloc] init];
    _searchField.background = OGShareRoundedImage(16.0f, OGShareFieldColor());
    _searchField.font = [UIFont systemFontOfSize:16.0f];
    _searchField.textColor = [UIColor blackColor];
    _searchField.attributedPlaceholder = [[NSAttributedString alloc] initWithString:NSLocalizedString(@"Common.Search", nil) attributes:@{NSForegroundColorAttributeName: OGShareSecondaryTextColor()}];
    _searchField.leftView = [[UIView alloc] initWithFrame:CGRectMake(0.0f, 0.0f, 10.0f, OGSharePickerSearchHeight)];
    _searchField.leftViewMode = UITextFieldViewModeAlways;
    _searchField.clearButtonMode = UITextFieldViewModeWhileEditing;
    _searchField.autocorrectionType = UITextAutocorrectionTypeNo;
    _searchField.keyboardAppearance = UIKeyboardAppearanceLight;
    _searchField.returnKeyType = UIReturnKeyDone;
    _searchField.delegate = self;
    [_searchField addTarget:self action:@selector(searchTextChanged) forControlEvents:UIControlEventEditingChanged];
    [_searchContainer addSubview:_searchField];

    _searchCancelButton = [UIButton buttonWithType:UIButtonTypeCustom];
    _searchCancelButton.titleLabel.font = [UIFont systemFontOfSize:17.0f];
    [_searchCancelButton setTitle:NSLocalizedString(@"Common.Cancel", nil) forState:UIControlStateNormal];
    [_searchCancelButton setTitleColor:OGShareAccentColor() forState:UIControlStateNormal];
    [_searchCancelButton addTarget:self action:@selector(finishSearch) forControlEvents:UIControlEventTouchUpInside];
    [_searchContainer addSubview:_searchCancelButton];
}

- (void)createGrid
{
    UICollectionViewFlowLayout *layout = [[UICollectionViewFlowLayout alloc] init];
    layout.itemSize = CGSizeMake(70.0f, 90.0f);
    layout.minimumInteritemSpacing = 0.0f;
    layout.minimumLineSpacing = 17.0f;
    layout.sectionInset = UIEdgeInsetsMake(0.0f, 16.0f, 14.0f, 16.0f);

    _gridView = [[UICollectionView alloc] initWithFrame:CGRectZero collectionViewLayout:layout];
    _gridView.backgroundColor = [UIColor clearColor];
    _gridView.alwaysBounceVertical = true;
    _gridView.keyboardDismissMode = UIScrollViewKeyboardDismissModeOnDrag;
    _gridView.dataSource = self;
    _gridView.delegate = self;
    [_gridView registerClass:[OGSharePeerCell class] forCellWithReuseIdentifier:OGSharePeerCellIdentifier];
    [self.cardView addSubview:_gridView];

    _emptyLabel = [[UILabel alloc] init];
    _emptyLabel.font = [UIFont systemFontOfSize:16.0f];
    _emptyLabel.textColor = OGShareSecondaryTextColor();
    _emptyLabel.textAlignment = NSTextAlignmentCenter;
    _emptyLabel.text = NSLocalizedString(@"OnegramDownloads.NoResults", nil);
    _emptyLabel.hidden = true;
    [self.cardView addSubview:_emptyLabel];
}

- (void)createSendRow
{
    _sendContainer = [[UIView alloc] init];
    _sendContainer.backgroundColor = [UIColor whiteColor];
    [self.cardView addSubview:_sendContainer];

    _commentBackgroundView = [[UIImageView alloc] initWithImage:OGShareRoundedImage(16.0f, OGShareFieldColor())];
    [_sendContainer addSubview:_commentBackgroundView];

    _commentView = [[UITextView alloc] init];
    _commentView.backgroundColor = [UIColor clearColor];
    _commentView.font = [UIFont systemFontOfSize:15.0f];
    _commentView.textColor = [UIColor blackColor];
    _commentView.textContainerInset = UIEdgeInsetsMake(11.0f, 5.0f, 11.0f, 5.0f);
    _commentView.keyboardAppearance = UIKeyboardAppearanceLight;
    _commentView.delegate = self;
    _commentView.accessibilityLabel = NSLocalizedString(@"ShareMenu.Comment", nil);
    [_sendContainer addSubview:_commentView];

    _commentPlaceholder = [[UILabel alloc] init];
    _commentPlaceholder.font = _commentView.font;
    _commentPlaceholder.textColor = OGShareSecondaryTextColor();
    _commentPlaceholder.text = NSLocalizedString(@"ShareMenu.Comment", nil);
    _commentPlaceholder.isAccessibilityElement = false;
    [_commentPlaceholder sizeToFit];
    [_sendContainer addSubview:_commentPlaceholder];

    _sendButton = [UIButton buttonWithType:UIButtonTypeCustom];
    _sendButton.titleLabel.font = OGShareMediumFont(20.0f);
    [_sendButton setTitle:NSLocalizedString(@"ShareMenu.Send", nil) forState:UIControlStateNormal];
    [_sendButton setTitleColor:OGShareAccentColor() forState:UIControlStateNormal];
    [_sendButton setTitleColor:[OGShareAccentColor() colorWithAlphaComponent:0.5f] forState:UIControlStateHighlighted];
    [_sendButton addTarget:self action:@selector(sendPressed) forControlEvents:UIControlEventTouchUpInside];
    [_sendContainer addSubview:_sendButton];

    _badgeView = [[UIImageView alloc] initWithImage:OGShareRoundedImage(OGSharePickerBadgeHeight, OGShareAccentColor())];
    [_sendContainer addSubview:_badgeView];

    _badgeLabel = [[UILabel alloc] init];
    _badgeLabel.font = [UIFont systemFontOfSize:15.0f];
    _badgeLabel.textColor = [UIColor whiteColor];
    _badgeLabel.textAlignment = NSTextAlignmentCenter;
    [_badgeView addSubview:_badgeLabel];
}

- (OGExtensionPeer *)peerWithId:(int64_t)peerId inPeers:(NSArray *)peers
{
    for (OGExtensionPeer *peer in peers)
    {
        if (peer.peerId == peerId)
            return peer;
    }
    return nil;
}

- (void)sendPressed
{
    if (_selectedPeers.count != 0 && _send != nil)
        _send([_selectedPeers copy], _commentView.text);
}

- (bool)showsSendRow
{
    return _selectedPeers.count != 0 && !_isSearching;
}

- (void)updateSelection
{
    _subtitleLabel.text = [[_selectedPeers valueForKey:@"title"] componentsJoinedByString:@", "];
    _badgeLabel.text = [NSString stringWithFormat:@"%lu", (unsigned long)_selectedPeers.count];
    _sendContainer.alpha = [self showsSendRow] ? 1.0f : 0.0f;
    if (_selectedPeers.count == 0)
        [_commentView resignFirstResponder];
}

- (void)searchPressed
{
    _isSearching = true;
    _searchField.text = @"";
    [_searchField becomeFirstResponder];
    [self updateVisiblePeers];
    [self updateHeaderAnimated];
}

- (void)finishSearch
{
    if (!_isSearching)
        return;
    _isSearching = false;
    [_searchField resignFirstResponder];
    [self updateVisiblePeers];
    [self updateHeaderAnimated];
}

- (void)updateHeaderAnimated
{
    [UIView animateWithDuration:0.15 animations:^
    {
        self->_searchContainer.alpha = self->_isSearching ? 1.0f : 0.0f;
        self->_titleContainer.alpha = self->_isSearching ? 0.0f : 1.0f;
        self->_sendContainer.alpha = [self showsSendRow] ? 1.0f : 0.0f;
    }];
    [self updateLayoutAnimated:true];
}

- (void)searchTextChanged
{
    if (_isSearching)
        [self updateVisiblePeers];
}

- (NSArray *)peersMatchingQuery:(NSString *)query
{
    NSMutableArray *peers = [[NSMutableArray alloc] init];
    NSMutableSet *identifiers = [[NSMutableSet alloc] init];
    for (NSArray *section in @[_dialogs, _contacts])
    {
        for (OGExtensionPeer *peer in section)
        {
            if ([identifiers containsObject:@(peer.peerId)] || ![peer matchesQuery:query])
                continue;
            [identifiers addObject:@(peer.peerId)];
            [peers addObject:peer];
        }
    }
    return peers;
}

- (void)updateVisiblePeers
{
    NSString *query = [_searchField.text stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]];
    _visiblePeers = _isSearching && query.length != 0 ? [self peersMatchingQuery:query] : [_dialogs copy];
    _emptyLabel.hidden = _visiblePeers.count != 0;
    [_gridView reloadData];
    [_gridView setContentOffset:CGPointZero animated:false];
}

- (void)togglePeer:(OGExtensionPeer *)peer
{
    OGExtensionPeer *selected = [self peerWithId:peer.peerId inPeers:_selectedPeers];
    if (selected != nil)
        [_selectedPeers removeObject:selected];
    else
        [_selectedPeers addObject:peer];
    [self updateSelection];
    [self updateLayoutAnimated:true];
}

- (void)movePeerAfterSavedMessages:(OGExtensionPeer *)peer
{
    if (peer.isSelf)
        return;
    OGExtensionPeer *existing = [self peerWithId:peer.peerId inPeers:_dialogs];
    if (existing != nil)
        [_dialogs removeObject:existing];
    [_dialogs insertObject:peer atIndex:MIN((NSUInteger)1, _dialogs.count)];
}

- (NSInteger)collectionView:(UICollectionView *)__unused collectionView numberOfItemsInSection:(NSInteger)__unused section
{
    return (NSInteger)_visiblePeers.count;
}

- (UICollectionViewCell *)collectionView:(UICollectionView *)collectionView cellForItemAtIndexPath:(NSIndexPath *)indexPath
{
    OGSharePeerCell *cell = [collectionView dequeueReusableCellWithReuseIdentifier:OGSharePeerCellIdentifier forIndexPath:indexPath];
    OGExtensionPeer *peer = _visiblePeers[(NSUInteger)indexPath.item];
    cell.peer = peer;
    [cell setChecked:[self peerWithId:peer.peerId inPeers:_selectedPeers] != nil animated:false];
    return cell;
}

- (void)collectionView:(UICollectionView *)collectionView didSelectItemAtIndexPath:(NSIndexPath *)indexPath
{
    OGExtensionPeer *peer = _visiblePeers[(NSUInteger)indexPath.item];
    [self togglePeer:peer];
    bool isSelected = [self peerWithId:peer.peerId inPeers:_selectedPeers] != nil;
    if (_isSearching)
    {
        if (isSelected)
            [self movePeerAfterSavedMessages:peer];
        [self finishSearch];
        return;
    }
    [(OGSharePeerCell *)[collectionView cellForItemAtIndexPath:indexPath] setChecked:isSelected animated:true];
}

- (BOOL)textFieldShouldReturn:(UITextField *)textField
{
    [textField resignFirstResponder];
    return false;
}

- (void)textViewDidChange:(UITextView *)textView
{
    _commentPlaceholder.hidden = textView.text.length != 0;
    [self updateLayoutAnimated:false];
}

- (void)textViewDidBeginEditing:(UITextView *)__unused textView
{
    [self updateLayoutAnimated:true];
}

- (void)textViewDidEndEditing:(UITextView *)__unused textView
{
    [self updateLayoutAnimated:true];
}

- (CGFloat)commentHeightForWidth:(CGFloat)width
{
    UIEdgeInsets insets = _commentView.textContainerInset;
    CGFloat maximumHeight = (CGFloat)ceil(_commentView.font.lineHeight * OGSharePickerCommentLines + insets.top + insets.bottom);
    CGFloat height = (CGFloat)ceil([_commentView sizeThatFits:CGSizeMake(width - OGSharePickerFieldMargin * 2.0f, CGFLOAT_MAX)].height);
    return MAX(OGSharePickerFieldHeight, MIN(maximumHeight, height));
}

- (CGFloat)sendRowHeightForWidth:(CGFloat)width
{
    return ![self showsSendRow] ? 0.0f : OGSharePickerFieldMargin + [self commentHeightForWidth:width] + OGSharePickerSendButtonHeight;
}

- (CGFloat)cardHeightForWidth:(CGFloat)width
{
    return OGSharePickerHeaderHeight + OGSharePickerMaximumGridHeight + [self sendRowHeightForWidth:width];
}

- (void)layoutCard
{
    CGSize size = self.cardView.bounds.size;
    CGFloat sendRowHeight = [self sendRowHeightForWidth:size.width];
    CGFloat headerHeight = size.height < OGSharePickerHeaderHeight + sendRowHeight ? 0.0f : OGSharePickerHeaderHeight;
    _titleContainer.hidden = headerHeight == 0.0f;
    [self layoutHeaderWithWidth:size.width];

    CGRect gridFrame = CGRectMake(0.0f, headerHeight, size.width, MAX(0.0f, size.height - headerHeight - sendRowHeight));
    _gridView.frame = gridFrame;
    _emptyLabel.frame = CGRectMake(0.0f, gridFrame.origin.y, size.width, MIN(gridFrame.size.height, 90.0f));
    [self layoutSendRowWithFrame:CGRectMake(0.0f, CGRectGetMaxY(gridFrame), size.width, sendRowHeight)];
}

- (void)layoutHeaderWithWidth:(CGFloat)width
{
    CGRect headerFrame = CGRectMake(0.0f, 0.0f, width, OGSharePickerHeaderHeight);
    _titleContainer.frame = headerFrame;
    _searchContainer.frame = headerFrame;

    bool hasSubtitle = _selectedPeers.count != 0;
    CGFloat titleInset = OGSharePickerButtonSide + 8.0f;
    _searchButton.frame = CGRectMake(8.0f, 8.0f, OGSharePickerButtonSide, OGSharePickerButtonSide);
    _titleLabel.frame = CGRectMake(titleInset, hasSubtitle ? 14.0f : 22.0f, width - titleInset * 2.0f, 24.0f);
    _subtitleLabel.frame = CGRectMake(titleInset, 38.0f, width - titleInset * 2.0f, 16.0f);

    CGFloat cancelWidth = (CGFloat)ceil([_searchCancelButton sizeThatFits:CGSizeMake(width, OGSharePickerSearchHeight)].width);
    CGFloat searchY = (OGSharePickerHeaderHeight - OGSharePickerSearchHeight) / 2.0f;
    _searchCancelButton.frame = CGRectMake(width - OGSharePickerSearchMargin - cancelWidth, searchY, cancelWidth, OGSharePickerSearchHeight);
    _searchField.frame = CGRectMake(OGSharePickerSearchMargin, searchY, CGRectGetMinX(_searchCancelButton.frame) - OGSharePickerSearchMargin - 10.0f, OGSharePickerSearchHeight);
}

- (void)layoutSendRowWithFrame:(CGRect)frame
{
    _sendContainer.frame = frame;
    CGFloat width = frame.size.width;
    CGRect commentFrame = CGRectMake(OGSharePickerFieldMargin, OGSharePickerFieldMargin, width - OGSharePickerFieldMargin * 2.0f, [self commentHeightForWidth:width]);
    _commentBackgroundView.frame = commentFrame;
    _commentView.frame = commentFrame;

    CGSize placeholderSize = _commentPlaceholder.bounds.size;
    CGFloat placeholderX = _commentView.isFirstResponder ? commentFrame.origin.x + 10.0f : (CGFloat)floor((width - placeholderSize.width) / 2.0f);
    _commentPlaceholder.frame = CGRectMake(placeholderX, commentFrame.origin.y + (CGFloat)floor((OGSharePickerFieldHeight - placeholderSize.height) / 2.0f), placeholderSize.width, placeholderSize.height);

    CGFloat buttonY = CGRectGetMaxY(commentFrame);
    CGFloat titleWidth = (CGFloat)ceil([_sendButton.titleLabel sizeThatFits:CGSizeMake(width, OGSharePickerSendButtonHeight)].width);
    CGFloat badgeWidth = MAX(OGSharePickerBadgeHeight, (CGFloat)ceil([_badgeLabel sizeThatFits:CGSizeMake(width, OGSharePickerBadgeHeight)].width) + 12.0f);
    CGFloat titleX = (CGFloat)floor((width - titleWidth - OGSharePickerBadgeSpacing - badgeWidth) / 2.0f);
    _sendButton.frame = CGRectMake(0.0f, buttonY, width, OGSharePickerSendButtonHeight);
    _sendButton.titleEdgeInsets = UIEdgeInsetsMake(0.0f, 0.0f, 0.0f, OGSharePickerBadgeSpacing + badgeWidth);
    _badgeView.frame = CGRectMake(titleX + titleWidth + OGSharePickerBadgeSpacing, buttonY + (CGFloat)floor((OGSharePickerSendButtonHeight - OGSharePickerBadgeHeight) / 2.0f), badgeWidth, OGSharePickerBadgeHeight);
    _badgeLabel.frame = _badgeView.bounds;
}

@end
