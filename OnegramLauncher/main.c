#include <errno.h>
#include <limits.h>
#include <mach-o/dyld.h>
#include <pwd.h>
#include <stdbool.h>
#include <stdint.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <sys/stat.h>
#include <unistd.h>

#include "OGSystemApplication.h"

static bool OGFormatPath(char *buffer, const char *format, const char *first, const char *second)
{
    int length = snprintf(buffer, PATH_MAX, format, first, second);
    return length > 0 && length < PATH_MAX;
}

static bool OGCreateDirectoryTree(const char *path)
{
    char buffer[PATH_MAX];
    if (strlcpy(buffer, path, sizeof(buffer)) >= sizeof(buffer))
        return false;
    for (char *cursor = buffer + 1; *cursor != '\0'; cursor++)
    {
        if (*cursor != '/')
            continue;
        *cursor = '\0';
        if (mkdir(buffer, 0755) != 0 && errno != EEXIST)
            return false;
        *cursor = '/';
    }
    return mkdir(buffer, 0755) == 0 || errno == EEXIST;
}

static const char *OGUserHomePath(void)
{
    struct passwd *entry = getpwuid(getuid());
    if (entry != NULL && entry->pw_dir != NULL && entry->pw_dir[0] == '/')
        return entry->pw_dir;
    return OGSystemApplicationMobileHomePath;
}

static bool OGLinkGlobalPreferences(const char *userHome, const char *preferences)
{
    char source[PATH_MAX];
    char destination[PATH_MAX];
    char staging[PATH_MAX];
    if (!OGFormatPath(source, "%s/%s", userHome, "Library/Preferences/.GlobalPreferences.plist") ||
        !OGFormatPath(destination, "%s/%s", preferences, ".GlobalPreferences.plist") ||
        !OGFormatPath(staging, "%s/%s", preferences, ".GlobalPreferences.plist.link"))
    {
        errno = ENAMETOOLONG;
        return false;
    }

    struct stat sourceInfo;
    if (stat(source, &sourceInfo) != 0)
        return errno == ENOENT;

    char current[PATH_MAX];
    ssize_t length = readlink(destination, current, sizeof(current) - 1);
    if (length >= 0)
    {
        current[length] = '\0';
        if (strcmp(current, source) == 0)
            return true;
    }

    if (unlink(staging) != 0 && errno != ENOENT)
        return false;
    if (symlink(source, staging) != 0)
        return false;
    if (rename(staging, destination) != 0)
    {
        int error = errno;
        unlink(staging);
        errno = error;
        return false;
    }
    return true;
}

int main(int argc, char *argv[])
{
    (void)argc;

    char executable[PATH_MAX];
    uint32_t executableSize = sizeof(executable);
    if (_NSGetExecutablePath(executable, &executableSize) != 0)
    {
        fprintf(stderr, "Onegram: executable path is too long\n");
        return EXIT_FAILURE;
    }

    const char *userHome = OGUserHomePath();
    char target[PATH_MAX];
    char home[PATH_MAX];
    char documents[PATH_MAX];
    char caches[PATH_MAX];
    char preferences[PATH_MAX];
    char temporary[PATH_MAX];
    if (!OGFormatPath(target, "%s%s", executable, OGSystemApplicationBinarySuffix) ||
        !OGFormatPath(home, "%s/%s", userHome, OGSystemApplicationHomeRelativePath) ||
        !OGFormatPath(documents, "%s/%s", home, "Documents") ||
        !OGFormatPath(caches, "%s/%s", home, "Library/Caches") ||
        !OGFormatPath(preferences, "%s/%s", home, "Library/Preferences") ||
        !OGFormatPath(temporary, "%s/%s", home, "tmp/"))
    {
        fprintf(stderr, "Onegram: application paths are too long\n");
        return EXIT_FAILURE;
    }

    const char *directories[] = { documents, caches, preferences, temporary };
    for (size_t index = 0; index < sizeof(directories) / sizeof(directories[0]); index++)
    {
        if (!OGCreateDirectoryTree(directories[index]))
        {
            fprintf(stderr, "Onegram: cannot create %s: %s\n", directories[index], strerror(errno));
            return EXIT_FAILURE;
        }
    }

    if (!OGLinkGlobalPreferences(userHome, preferences))
        fprintf(stderr, "Onegram: cannot link global preferences into %s: %s\n", preferences, strerror(errno));

    if (setenv("CFFIXED_USER_HOME", home, 1) != 0 || setenv("HOME", home, 1) != 0 || setenv("TMPDIR", temporary, 1) != 0)
    {
        fprintf(stderr, "Onegram: cannot configure environment: %s\n", strerror(errno));
        return EXIT_FAILURE;
    }

    argv[0] = target;
    execv(target, argv);
    fprintf(stderr, "Onegram: cannot execute %s: %s\n", target, strerror(errno));
    return EXIT_FAILURE;
}
