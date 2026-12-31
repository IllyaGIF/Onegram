#import "OGRelauncher.h"

#include <dlfcn.h>
#include <errno.h>
#include <fcntl.h>
#include <signal.h>
#include <spawn.h>
#include <string.h>
#include <sys/socket.h>
#include <sys/stat.h>
#include <sys/wait.h>
#include <unistd.h>

extern char **environ;

static const char *const OGRelauncherMode = "--onegram-relaunch";
static const char *const OGRelauncherAfterReplacement = "replacement";
static const char *const OGRelauncherAfterExit = "exit";
static const char *const OGRelauncherSpringBoardPath = "/System/Library/PrivateFrameworks/SpringBoardServices.framework/SpringBoardServices";
static const useconds_t OGRelauncherInterval = 500000;

enum {
    OGRelauncherArgumentCount = 4,
    OGRelauncherReplacementAttempts = 180,
    OGRelauncherLaunchAttempts = 60
};

typedef enum {
    OGRelauncherMessageInactive = 0,
    OGRelauncherMessageActive,
    OGRelauncherMessageCancel
} OGRelauncherMessage;

static int OGRelauncherChannel = -1;
static pid_t OGRelauncherProcess = 0;

static bool OGRelauncherLaunch(NSString *identifier)
{
    void *springBoard = dlopen(OGRelauncherSpringBoardPath, RTLD_LAZY);
    int (*launch)(CFStringRef, Boolean) = springBoard == NULL ? NULL : (int (*)(CFStringRef, Boolean))dlsym(springBoard, "SBSLaunchApplicationWithIdentifier");
    if (launch != NULL && launch((__bridge CFStringRef)identifier, false) == 0)
        return true;

    Class workspaceClass = NSClassFromString(@"LSApplicationWorkspace");
    SEL defaultSelector = NSSelectorFromString(@"defaultWorkspace");
    SEL openSelector = NSSelectorFromString(@"openApplicationWithBundleID:");
    if (![workspaceClass respondsToSelector:defaultSelector] || ![workspaceClass instancesRespondToSelector:openSelector])
        return false;
    id (*defaultWorkspace)(id, SEL) = (id (*)(id, SEL))[workspaceClass methodForSelector:defaultSelector];
    id workspace = defaultWorkspace(workspaceClass, defaultSelector);
    if (workspace == nil)
        return false;
    BOOL (*open)(id, SEL, NSString *) = (BOOL (*)(id, SEL, NSString *))[workspace methodForSelector:openSelector];
    return open(workspace, openSelector, identifier);
}

static bool OGRelauncherWaitForExit(void)
{
    uint8_t message = OGRelauncherMessageInactive;
    for (;;)
    {
        uint8_t received = 0;
        ssize_t count = read(STDIN_FILENO, &received, sizeof(received));
        if (count < 0 && errno == EINTR)
            continue;
        if (count != (ssize_t)sizeof(received))
            return message == OGRelauncherMessageActive;
        if (received == OGRelauncherMessageCancel)
            return false;
        message = received;
    }
}

static void OGRelauncherWaitForReplacement(const char *path, const struct stat *original)
{
    for (int attempt = 0; attempt < OGRelauncherReplacementAttempts; attempt++)
    {
        struct stat current;
        if (stat(path, &current) != 0 || current.st_ino != original->st_ino || current.st_mtime != original->st_mtime)
            return;
        usleep(OGRelauncherInterval);
    }
}

@implementation OGRelauncher

+ (bool)isRequestedByArguments:(char **)arguments count:(int)count
{
    return count == OGRelauncherArgumentCount && strcmp(arguments[1], OGRelauncherMode) == 0;
}

+ (int)runWithArguments:(char **)arguments
{
    signal(SIGHUP, SIG_IGN);
    signal(SIGPIPE, SIG_IGN);
    setsid();
    for (int descriptor = getdtablesize() - 1; descriptor > STDERR_FILENO; descriptor--)
        close(descriptor);

    NSString *identifier = [NSString stringWithUTF8String:arguments[2]];
    NSString *infoPath = [[[NSBundle mainBundle] bundlePath] stringByAppendingPathComponent:@"Info.plist"];
    struct stat original;
    bool waitsForReplacement = strcmp(arguments[3], OGRelauncherAfterReplacement) == 0 && stat([infoPath fileSystemRepresentation], &original) == 0;
    if (identifier.length == 0 || !OGRelauncherWaitForExit())
        return 0;
    if (waitsForReplacement)
        OGRelauncherWaitForReplacement([infoPath fileSystemRepresentation], &original);
    for (int attempt = 0; attempt < OGRelauncherLaunchAttempts; attempt++)
    {
        usleep(OGRelauncherInterval);
        if (OGRelauncherLaunch(identifier))
            return 0;
    }
    return 1;
}

+ (void)send:(OGRelauncherMessage)message
{
    uint8_t byte = (uint8_t)message;
    if (OGRelauncherChannel >= 0 && send(OGRelauncherChannel, &byte, sizeof(byte), 0) != (ssize_t)sizeof(byte))
        [self close];
}

+ (void)close
{
    if (OGRelauncherChannel < 0)
        return;
    close(OGRelauncherChannel);
    OGRelauncherChannel = -1;
    while (waitpid(OGRelauncherProcess, NULL, 0) < 0 && errno == EINTR)
        continue;
    OGRelauncherProcess = 0;
}

+ (bool)prepareWaitingForReplacement:(bool)waitsForReplacement
{
    [self cancel];
    const char *executable = [[[NSBundle mainBundle] executablePath] fileSystemRepresentation];
    const char *identifier = [[[NSBundle mainBundle] bundleIdentifier] UTF8String];
    int channel[2];
    if (executable == NULL || identifier == NULL || socketpair(AF_UNIX, SOCK_STREAM, 0, channel) != 0)
        return false;

    int enabled = 1;
    setsockopt(channel[1], SOL_SOCKET, SO_NOSIGPIPE, &enabled, sizeof(enabled));
    fcntl(channel[1], F_SETFD, FD_CLOEXEC);
    posix_spawn_file_actions_t actions;
    int status = posix_spawn_file_actions_init(&actions);
    if (status == 0)
    {
        const char *const arguments[] = {executable, OGRelauncherMode, identifier, waitsForReplacement ? OGRelauncherAfterReplacement : OGRelauncherAfterExit, NULL};
        status = posix_spawn_file_actions_adddup2(&actions, channel[0], STDIN_FILENO);
        if (status == 0)
            status = posix_spawn(&OGRelauncherProcess, executable, &actions, NULL, (char *const *)arguments, environ);
        posix_spawn_file_actions_destroy(&actions);
    }
    close(channel[0]);
    if (status != 0)
    {
        close(channel[1]);
        return false;
    }
    OGRelauncherChannel = channel[1];
    return true;
}

+ (bool)isPrepared
{
    return OGRelauncherChannel >= 0;
}

+ (void)setApplicationActive:(bool)active
{
    [self send:active ? OGRelauncherMessageActive : OGRelauncherMessageInactive];
}

+ (void)cancel
{
    [self send:OGRelauncherMessageCancel];
    [self close];
}

@end
