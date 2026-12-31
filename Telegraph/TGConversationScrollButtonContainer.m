#import "TGConversationScrollButtonContainer.h"

#import "../submodules/LegacyComponents/LegacyComponents/TGAnimationUtils.h"

@implementation TGConversationScrollButtonContainer

- (instancetype)initWithFrame:(CGRect)__unused frame {
    CGSize buttonSize = CGSizeMake(38.0f, 38.0f);
    self = [super initWithFrame:CGRectMake(0.0f, 0.0f, buttonSize.width, buttonSize.height * 3.0 + 24.0)];
    if (self != nil) {
        _downButton = [[TGConversationScrollButton alloc] initWithKind:TGConversationScrollButtonKindDown];
        _downButton.modernHighlight = false;
        
        _mentionsButton = [[TGConversationScrollButton alloc] initWithKind:TGConversationScrollButtonKindMentions];
        _mentionsButton.modernHighlight = false;
        
        _reactionsButton = [[TGConversationScrollButton alloc] initWithKind:TGConversationScrollButtonKindReactions];
        _reactionsButton.modernHighlight = false;
        
        _downButton.alpha = 0.0f;
        _reactionsButton.alpha = 0.0f;
        _mentionsButton.alpha = 0.0f;
        
        [self addSubview:_downButton];
        [self addSubview:_mentionsButton];
        [self addSubview:_reactionsButton];
        
        [_downButton addTarget:self action:@selector(downPressed) forControlEvents:UIControlEventTouchUpInside];
        [_mentionsButton addTarget:self action:@selector(mentionsPressed) forControlEvents:UIControlEventTouchUpInside];
        [_mentionsButton addGestureRecognizer:[[UILongPressGestureRecognizer alloc] initWithTarget:self action:@selector(mentionsLongPressed:)]];
        [_reactionsButton addTarget:self action:@selector(reactionsPressed) forControlEvents:UIControlEventTouchUpInside];
        [_reactionsButton addGestureRecognizer:[[UILongPressGestureRecognizer alloc] initWithTarget:self action:@selector(reactionsLongPressed:)]];
        [_downButton addGestureRecognizer:[[UILongPressGestureRecognizer alloc] initWithTarget:self action:@selector(downLongPressed:)]];
        
        [self updateLayoutAnimated:false];
    }
    return self;
}

- (void)setPresentation:(TGPresentation *)presentation
{
    _presentation = presentation;
    
    _downButton.presentation = presentation;
    _mentionsButton.presentation = presentation;
    _reactionsButton.presentation = presentation;
}

- (void)setDisplayDownButton:(bool)displayDownButton {
    if (displayDownButton != _displayDownButton) {
        _displayDownButton = displayDownButton;
        [self updateLayoutAnimated:true];
    }
}

- (void)setUnseenMentionCount:(int32_t)unseenMentionCount {
    if (_unseenMentionCount != unseenMentionCount) {
        _unseenMentionCount = unseenMentionCount;
        [_mentionsButton setBadgeCount:unseenMentionCount];
        [self updateLayoutAnimated:true];
    }
}

- (void)setUnseenReactionCount:(int32_t)unseenReactionCount {
    if (_unseenReactionCount != unseenReactionCount) {
        _unseenReactionCount = unseenReactionCount;
        [_reactionsButton setBadgeCount:unseenReactionCount];
        [self updateLayoutAnimated:true];
    }
}

- (void)setUnreadMessageCount:(int32_t)unreadMessageCount {
    if (_unreadMessageCount != unreadMessageCount) {
        _unreadMessageCount = unreadMessageCount;
        [_downButton setBadgeCount:unreadMessageCount];
        [self updateLayoutAnimated:true];
    }
}

- (void)setButton:(TGConversationScrollButton *)button visible:(bool)visible animated:(bool)animated {
    bool isVisible = button.alpha > FLT_EPSILON;
    if (isVisible == visible)
        return;
    button.alpha = visible ? 1.0f : 0.0f;
    if (animated)
        [button.layer animateAlphaFrom:visible ? 0.0f : 1.0f to:visible ? 1.0f : 0.0f duration:0.2 timingFunction:kCAMediaTimingFunctionEaseInEaseOut removeOnCompletion:true completion:nil];
}

- (void)moveButton:(TGConversationScrollButton *)button toOffset:(CGFloat)offset animated:(bool)animated {
    CGSize buttonSize = CGSizeMake(38.0f, 38.0f);
    CGPoint position = CGPointMake(buttonSize.width / 2.0f, buttonSize.height * 3.0f + 24.0f - buttonSize.height / 2.0f - offset);
    CGPoint previousPosition = button.center;
    if (CGPointEqualToPoint(previousPosition, position))
        return;
    button.center = position;
    if (animated)
        [button.layer animatePositionFrom:previousPosition to:position duration:0.2 timingFunction:kCAMediaTimingFunctionEaseInEaseOut removeOnCompletion:true completion:nil];
}

- (void)updateLayoutAnimated:(bool)animated {
    CGFloat buttonStep = 38.0f + 14.0f;
    CGFloat badgeOverlap = 4.0f;
    CGFloat mentionsOffset = _displayDownButton ? buttonStep + (_unreadMessageCount > 0 ? badgeOverlap : 0.0f) : 0.0f;
    CGFloat reactionsOffset = mentionsOffset + (_unseenMentionCount != 0 ? buttonStep + badgeOverlap : 0.0f);
    
    [self setButton:_downButton visible:_displayDownButton animated:animated];
    [self setButton:_mentionsButton visible:_unseenMentionCount != 0 animated:animated];
    [self setButton:_reactionsButton visible:_unseenReactionCount != 0 animated:animated];
    
    [self moveButton:_downButton toOffset:0.0f animated:animated];
    [self moveButton:_mentionsButton toOffset:mentionsOffset animated:animated];
    [self moveButton:_reactionsButton toOffset:reactionsOffset animated:animated];
}

- (void)downPressed {
    if (_onDown) {
        _onDown();
    }
}

- (void)mentionsPressed {
    if (_onMentions) {
        _onMentions();
    }
}

- (void)reactionsPressed {
    if (_onReactions) {
        _onReactions();
    }
}

- (void)reactionsLongPressed:(UILongPressGestureRecognizer *)recognizer {
    if (recognizer.state == UIGestureRecognizerStateBegan && _onReactionsMenu) {
        _onReactionsMenu();
    }
}

- (UIView *)hitTest:(CGPoint)point withEvent:(UIEvent *)event {
    UIView *result = [super hitTest:point withEvent:event];
    if (result == _downButton || result == _mentionsButton || result == _reactionsButton) {
        return result;
    }
    return nil;
}

- (void)downLongPressed:(UILongPressGestureRecognizer *)recognizer {
    if (recognizer.state == UIGestureRecognizerStateBegan && _onDownMenu) {
        _onDownMenu();
    }
}

- (void)mentionsLongPressed:(UILongPressGestureRecognizer *)recognizer {
    if (recognizer.state == UIGestureRecognizerStateBegan) {
        if (_onMentionsMenu) {
            _onMentionsMenu();
        }
    }
}

@end
