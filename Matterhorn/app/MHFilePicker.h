#import <UIKit/UIKit.h>

#import "MHChoiceView.h"

@class MHFilePicker;

@interface MHPickedFile : NSObject {
    NSString* _path;
    NSString* _name;
    NSString* _type;
    NSDate* _modified;
    BOOL _temporary;
}

@property (nonatomic, readonly) NSString* path;
@property (nonatomic, readonly) NSString* name;
@property (nonatomic, readonly) NSString* type;
@property (nonatomic, readonly) NSDate* modified;
@property (nonatomic, readonly) BOOL temporary;

+ (MHPickedFile*)fileWithPath:(NSString*)path name:(NSString*)name;
+ (MHPickedFile*)temporaryFileWithPath:(NSString*)path name:(NSString*)name type:(NSString*)type;

@end

@protocol MHFilePickerDelegate <NSObject>

- (void)filePicker:(MHFilePicker*)picker didChooseFiles:(NSArray*)files;
- (void)filePicker:(MHFilePicker*)picker offerFiles:(NSArray*)files;

@end

@interface MHFilePicker : NSObject <MHChoiceViewDelegate, UINavigationControllerDelegate, UIImagePickerControllerDelegate, UIPopoverControllerDelegate> {
    id<MHFilePickerDelegate> _delegate;
    UIViewController* _controller;
    MHChoiceView* _sourceView;
    BOOL _light;
    UIImagePickerController* _camera;
    UIPopoverController* _popover;
    NSArray* _files;
    NSMutableArray* _sources;
    NSMutableArray* _mediaTypes;
    CGRect _anchor;
    BOOL _frontCamera;
    BOOL _presented;
    BOOL _finished;
}

@property (nonatomic, assign) id<MHFilePickerDelegate> delegate;

- (id)initWithAccept:(NSString*)accept files:(NSArray*)files light:(BOOL)light;
- (void)presentFromController:(UIViewController*)controller anchor:(CGRect)anchor capture:(BOOL)capture frontCamera:(BOOL)frontCamera;
- (void)dismiss;

@end
