#import "TGNonContactInfo.h"

#import "../submodules/LegacyComponents/LegacyComponents/LegacyComponents.h"

#import "TGBotVerification.h"
#import "TGLoginCountriesController.h"

static NSString *const TGNonContactInfoCollectibleNumberCountry = @"FT";
static const NSUInteger TGNonContactInfoDisplayedGroupsLimit = 3;

@implementation TGNonContactInfo

- (instancetype)initWithName:(NSString *)name phoneCountry:(NSString *)phoneCountry registrationMonth:(NSString *)registrationMonth groupsInCommonCount:(int32_t)groupsInCommonCount groupsInCommon:(NSArray *)groupsInCommon verification:(TGBotVerification *)verification
{
    self = [super init];
    if (self != nil)
    {
        _name = name;
        _phoneCountry = [phoneCountry uppercaseString];
        _registrationMonth = registrationMonth;
        _groupsInCommonCount = groupsInCommonCount;
        _groupsInCommon = [groupsInCommon subarrayWithRange:NSMakeRange(0, MIN(groupsInCommon.count, TGNonContactInfoDisplayedGroupsLimit))];
        _verification = verification;
    }
    return self;
}

- (bool)hasCollectibleNumber
{
    return [_phoneCountry isEqualToString:TGNonContactInfoCollectibleNumberCountry];
}

- (NSString *)phoneCountryName
{
    if (_phoneCountry.length == 0)
        return nil;
    if ([self hasCollectibleNumber])
        return TGLocalized(@"Chat.NonContactUser.AnonymousNumber");
    return [TGLoginCountriesController localizedCountryNameByCountryId:_phoneCountry] ?: _phoneCountry;
}

- (NSString *)phoneCountryFlag
{
    return [self hasCollectibleNumber] ? nil : [TGLoginCountriesController emojiFlagByCountryId:_phoneCountry];
}

- (NSString *)registrationDateText
{
    NSArray *components = [_registrationMonth componentsSeparatedByString:@"."];
    if (components.count != 2)
        return nil;
    int month = [components[0] intValue];
    int year = [components[1] intValue];
    if (month < 1 || month > 12 || year <= 0)
        return nil;
    NSString *monthFormat = TGLocalized(([[NSString alloc] initWithFormat:@"Time.MonthOfYear_m%d", month]));
    NSString *monthOfYear = [[NSString alloc] initWithFormat:monthFormat, [[NSString alloc] initWithFormat:@"%d", year]];
    return [[NSString alloc] initWithFormat:TGLocalized(@"Chat.NonContactUser.RegistrationDate"), monthOfYear];
}

- (bool)displaysSameGroupsAsInfo:(TGNonContactInfo *)info
{
    if (_groupsInCommon.count != info->_groupsInCommon.count)
        return false;
    for (NSUInteger index = 0; index < _groupsInCommon.count; index++)
    {
        TGConversation *group = _groupsInCommon[index];
        TGConversation *otherGroup = info->_groupsInCommon[index];
        if (group.conversationId != otherGroup.conversationId || !TGStringCompare(group.chatTitle, otherGroup.chatTitle) || !TGStringCompare(group.chatPhotoSmall, otherGroup.chatPhotoSmall))
            return false;
    }
    return true;
}

- (BOOL)isEqual:(id)object
{
    if (object == self)
        return YES;
    if (![object isKindOfClass:[TGNonContactInfo class]])
        return NO;
    TGNonContactInfo *other = object;
    return TGStringCompare(_name, other->_name)
        && TGStringCompare(_phoneCountry, other->_phoneCountry)
        && TGStringCompare(_registrationMonth, other->_registrationMonth)
        && _groupsInCommonCount == other->_groupsInCommonCount
        && (_verification == other->_verification || [_verification isEqual:other->_verification])
        && [self displaysSameGroupsAsInfo:other];
}

- (NSUInteger)hash
{
    return _name.hash ^ _phoneCountry.hash ^ _registrationMonth.hash ^ (NSUInteger)_groupsInCommonCount;
}

@end
