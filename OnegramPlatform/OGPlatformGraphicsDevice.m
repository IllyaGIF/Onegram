#import "OGPlatformGraphicsDevice.h"
#import "OGPlatformVersion.h"
#import <OpenGLES/EAGL.h>

void OGPlatformKeepGraphicsDeviceAlive(void)
{
    if (OGPlatformMajorVersion() < 7)
        return;
    static EAGLContext *permanentContext = nil;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^
    {
        permanentContext = [[EAGLContext alloc] initWithAPI:kEAGLRenderingAPIOpenGLES2];
    });
}
