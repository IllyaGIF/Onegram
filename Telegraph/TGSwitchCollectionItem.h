/*
 * This is the source code of Telegram for iOS v. 1.1
 * It is licensed under GNU GPL v. 2 or later.
 * You should have received a copy of the license in this archive (see LICENSE).
 *
 * Copyright Peter Iakovlev, 2013.
 */

#import "TGCollectionItem.h"

@class ASHandle;

@interface TGSwitchCollectionItem : TGCollectionItem

@property (nonatomic, strong) ASHandle *interfaceHandle;
@property (nonatomic, copy) void (^toggled)(bool value, TGSwitchCollectionItem *item);
@property (nonatomic, copy) void (^restrictedPressed)(TGSwitchCollectionItem *item);
@property (nonatomic, copy) void (^selected)(TGSwitchCollectionItem *item);

@property (nonatomic, strong) NSString *title;
@property (nonatomic, strong) NSString *descriptionText;
@property (nonatomic, strong) NSString *counterText;
@property (nonatomic) bool isExpanded;
@property (nonatomic) bool isOn;
@property (nonatomic) bool isEnabled;
@property (nonatomic) bool isRestricted;
@property (nonatomic) bool isPermission;
@property (nonatomic) bool fullSeparator;
@property (nonatomic, strong) NSString *iconName;
@property (nonatomic) bool brandedUserInfoStyle;

- (instancetype)initWithTitle:(NSString *)title isOn:(bool)isOn;

- (void)setIsOn:(bool)isOn animated:(bool)animated;

@end
