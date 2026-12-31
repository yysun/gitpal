// Use Apple's SDK when present. Zig ships libSystem but no framework headers
// on Windows, so expose only the C ABI used by the cross-build.
#include <dispatch/dispatch.h>
#if __has_include(<CoreServices/CoreServices.h>)
#include <CoreServices/CoreServices.h>
#else
typedef const void *CFArrayRef, *ConstFSEventStreamRef;
typedef void *FSEventStreamRef;
typedef uint32_t FSEventStreamEventFlags;
typedef uint64_t FSEventStreamEventId;
#define kFSEventStreamEventIdSinceNow UINT64_MAX
#define kFSEventStreamEventFlagMustScanSubDirs 1
#define kFSEventStreamCreateFlagNoDefer 2
#define kFSEventStreamCreateFlagFileEvents 16
typedef void (*Callback)(ConstFSEventStreamRef, void *, size_t, void *, const uint32_t *, const uint64_t *);
extern const void *CFStringCreateWithFileSystemRepresentation(const void *, const char *);
extern CFArrayRef CFArrayCreate(const void *, const void **, long, const void *);
extern FSEventStreamRef FSEventStreamCreate(const void *, Callback, void *, CFArrayRef, uint64_t, double, uint32_t);
extern void FSEventStreamSetDispatchQueue(FSEventStreamRef, dispatch_queue_t);
extern unsigned char FSEventStreamStart(FSEventStreamRef);
#endif
