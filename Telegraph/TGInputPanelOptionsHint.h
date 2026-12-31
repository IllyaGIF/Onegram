#import <UIKit/UIKit.h>

typedef enum {
    TGInputPanelOptionsHintForward,
    TGInputPanelOptionsHintReply
} TGInputPanelOptionsHintKind;

@interface TGInputPanelOptionsHint : NSObject

+ (NSString *)textForKind:(TGInputPanelOptionsHintKind)kind;
+ (void)scheduleForKind:(TGInputPanelOptionsHintKind)kind present:(bool (^)(void))present;
+ (void)fadeLabel:(UILabel *)label changes:(void (^)(void))changes;

@end
