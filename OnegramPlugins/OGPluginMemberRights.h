#import "../OnegramRuntime/OGPluginAvailability.h"

#if OG_PLUGINS_AVAILABLE

#import <UIKit/UIKit.h>

FOUNDATION_EXPORT bool OGPluginPresentMemberRights(UIViewController *presenter, int64_t peerId, int64_t userId, bool banned);

#endif
