// One process per viewer. A byte means "inspect again"; no paths cross stdout.
// The viewer owns stdin. EOF ends the process and releases all native watches.
#include <stdint.h>
#include <stdlib.h>
#include <string.h>

enum { ROOTS = 3, QUIET = 650, DEADLINE = 15000 };

#ifdef _WIN32
#define WIN32_LEAN_AND_MEAN
#include <windows.h>
#include <wchar.h>
typedef wchar_t Path;
#define MAIN wmain
#define now_ms GetTickCount64

static struct {
    HANDLE dir;
    OVERLAPPED io;
    DWORD buffer[8192];
} watches[ROOTS];
static HANDLE events[ROOTS + 1];

static DWORD WINAPI owner(void *arg) {
    char byte;
    DWORD n;
    while (ReadFile(arg, &byte, 1, &n, NULL) && n) {}
    return 0;
}

static void arm(int i) {
    DWORD mask = FILE_NOTIFY_CHANGE_FILE_NAME | FILE_NOTIFY_CHANGE_DIR_NAME |
                 FILE_NOTIFY_CHANGE_SIZE | FILE_NOTIFY_CHANGE_LAST_WRITE |
                 FILE_NOTIFY_CHANGE_ATTRIBUTES;
    watches[i].io = (OVERLAPPED){ .hEvent = events[i + 1] };
    if (!ReadDirectoryChangesW(watches[i].dir, watches[i].buffer, sizeof watches[i].buffer,
                               TRUE, mask, NULL, &watches[i].io, NULL)) exit(1);
}

static void start(int count, Path **roots) {
    events[0] = CreateThread(NULL, 0, owner, GetStdHandle(STD_INPUT_HANDLE), 0, NULL);
    if (!events[0]) exit(1);
    for (int i = 0; i < count; i++) {
        events[i + 1] = CreateEventW(NULL, TRUE, FALSE, NULL);
        watches[i].dir = CreateFileW(roots[i], FILE_LIST_DIRECTORY,
            FILE_SHARE_READ | FILE_SHARE_WRITE | FILE_SHARE_DELETE, NULL,
            OPEN_EXISTING, FILE_FLAG_BACKUP_SEMANTICS | FILE_FLAG_OVERLAPPED, NULL);
        if (!events[i + 1] || watches[i].dir == INVALID_HANDLE_VALUE) exit(1);
        arm(i);
    }
}

static int changed(int count, int delay) {
    DWORD id = WaitForMultipleObjects(count + 1, events, FALSE, (DWORD)delay);
    if (id == WAIT_TIMEOUT) return 0;
    if (id == WAIT_OBJECT_0) exit(0);
    if (id > (DWORD)count) exit(1);
    int i = (int)id - 1;
    DWORD bytes;
    if (!GetOverlappedResult(watches[i].dir, &watches[i].io, &bytes, FALSE)) {
        if (GetLastError() != ERROR_NOTIFY_ENUM_DIR) exit(1);
        bytes = 0;
    }
    int relevant = !bytes; // Overflow requires a full rescan.
    for (DWORD off = 0; off < bytes;) {
        FILE_NOTIFY_INFORMATION *e = (void *)((char *)watches[i].buffer + off);
        const wchar_t *objects = i ? L"objects\\" : L".git\\objects\\";
        const wchar_t *logs = i ? L"logs\\" : L".git\\logs\\";
        size_t n = e->FileNameLength / sizeof(wchar_t);
        if (!(n >= wcslen(objects) && !wmemcmp(e->FileName, objects, wcslen(objects))) &&
            !(n >= wcslen(logs) && !wmemcmp(e->FileName, logs, wcslen(logs)))) {
            relevant = 1;
            break;
        }
        if (!e->NextEntryOffset) break;
        off += e->NextEntryOffset;
    }
    arm(i);
    return relevant;
}

static void notify(void) {
    DWORD n;
    if (!WriteFile(GetStdHandle(STD_OUTPUT_HANDLE), "!", 1, &n, NULL)) exit(0);
}
#else
#include "events.h"
#include <fcntl.h>
#include <poll.h>
#include <time.h>
#include <unistd.h>
typedef char Path;
#define MAIN main
static int wake[2];
static char **paths;
static int path_count;

static uint64_t now_ms(void) {
    return clock_gettime_nsec_np(CLOCK_MONOTONIC) / 1000000;
}

static int noise(const char *path) {
    for (int i = 0; i < path_count; i++) {
        size_t n = strlen(paths[i]);
        if (strncmp(paths[i], path, n) || path[n] != '/') continue;
        const char *name = path + n + 1;
        if (!i) {
            if (strncmp(name, ".git/", 5)) return 0;
            name += 5;
        }
        return !strncmp(name, "objects/", 8) || !strncmp(name, "logs/", 5);
    }
    return 0;
}

static void receive(ConstFSEventStreamRef stream, void *ctx, size_t count, void *names,
                    const FSEventStreamEventFlags flags[], const FSEventStreamEventId ids[]) {
    (void)stream; (void)ctx; (void)ids;
    for (size_t i = 0; i < count; i++) {
        if ((flags[i] & kFSEventStreamEventFlagMustScanSubDirs) || !noise(((char **)names)[i])) {
            // A full nonblocking pipe already has an outstanding invalidation.
            (void)write(wake[1], "!", 1);
            break;
        }
    }
}

static void start(int count, Path **roots) {
    paths = roots;
    path_count = count;
    if (pipe(wake) || fcntl(wake[1], F_SETFL, O_NONBLOCK) < 0) exit(1);
    const void *dirs[ROOTS];
    for (int i = 0; i < count; i++) {
        dirs[i] = CFStringCreateWithFileSystemRepresentation(NULL, roots[i]);
        if (!dirs[i]) exit(1);
    }
    CFArrayRef array = CFArrayCreate(NULL, dirs, count, NULL);
    FSEventStreamRef stream = FSEventStreamCreate(NULL, receive, NULL, array,
        kFSEventStreamEventIdSinceNow, 0.1,
        kFSEventStreamCreateFlagFileEvents | kFSEventStreamCreateFlagNoDefer);
    if (!stream) exit(1);
    FSEventStreamSetDispatchQueue(stream, dispatch_queue_create("gitpal.watch", NULL));
    if (!FSEventStreamStart(stream)) exit(1);
}

static int changed(int count, int delay) {
    (void)count;
    struct pollfd fds[] = {{0, POLLIN, 0}, {wake[0], POLLIN, 0}};
    char buf[512];
    int ready = poll(fds, 2, delay);
    if (ready < 0) exit(1);
    if (fds[0].revents) exit(0);
    return ready && read(wake[0], buf, sizeof buf) > 0;
}

static void notify(void) {
    if (write(1, "!", 1) != 1) exit(0);
}
#endif

int MAIN(int argc, Path **argv) {
    if (argc < 2 || argc > ROOTS + 1) return 1;
    start(argc - 1, argv + 1);
    notify();
    uint64_t deadline = 0, due = 0;
    for (;;) {
        uint64_t now = now_ms();
        if (due && now >= due) {
            notify();
            deadline = due = 0;
        }
        if (changed(argc - 1, due ? (int)(due - now) : -1)) {
            now = now_ms();
            if (!deadline) deadline = now + DEADLINE;
            due = now + QUIET < deadline ? now + QUIET : deadline;
        }
    }
}
