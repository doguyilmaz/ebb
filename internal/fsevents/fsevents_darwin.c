#include "fsevents_darwin.h"

#include <CoreServices/CoreServices.h>
#include <dispatch/dispatch.h>
#include <stdlib.h>
#include <sys/stat.h>

extern void ebbFSEvents(uintptr_t handle, size_t n, char **paths, uint32_t *flags, uint64_t *ids);

struct ebb_watch {
	FSEventStreamRef stream;
	dispatch_queue_t queue;
	uintptr_t handle;
};

uint64_t ebb_fse_current(void) { return FSEventsGetCurrentEventId(); }

int ebb_fse_uuid(const char *path, char *out, int cap) {
	struct stat st;
	if (stat(path, &st) != 0) return -1;
	return ebb_fse_device_uuid(st.st_dev, out, cap);
}

int ebb_fse_device_uuid(int32_t device, char *out, int cap) {
	CFUUIDRef uuid = FSEventsCopyUUIDForDevice(device);
	if (!uuid) return -1;
	CFStringRef s = CFUUIDCreateString(NULL, uuid);
	Boolean ok = CFStringGetCString(s, out, cap, kCFStringEncodingUTF8);
	CFRelease(s);
	CFRelease(uuid);
	return ok ? 0 : -1;
}

static void callback(ConstFSEventStreamRef stream, void *info, size_t n, void *paths, const FSEventStreamEventFlags flags[],
                     const FSEventStreamEventId ids[]) {
	ebb_watch *w = info;
	/* Go copies the batch before this callback returns. */
	_Static_assert(sizeof(FSEventStreamEventFlags) == sizeof(uint32_t), "event flag width");
	_Static_assert(sizeof(FSEventStreamEventId) == sizeof(uint64_t), "event ID width");
	ebbFSEvents(w->handle, n, paths, (uint32_t *)flags, (uint64_t *)ids);
}

ebb_watch *ebb_watch_start(const char *root, const char *fence, uint64_t since, double latency, uintptr_t handle) {
	ebb_watch *w = calloc(1, sizeof *w);
	if (!w) return NULL;
	w->handle = handle;
	CFStringRef path = CFStringCreateWithCString(NULL, root, kCFStringEncodingUTF8);
	CFStringRef marker = CFStringCreateWithCString(NULL, fence, kCFStringEncodingUTF8);
	if (!path || !marker) {
		if (path) CFRelease(path);
		if (marker) CFRelease(marker);
		free(w);
		return NULL;
	}
	const void *watched[] = { path, marker };
	CFArrayRef paths = CFArrayCreate(NULL, watched, 2, &kCFTypeArrayCallBacks);
	if (!paths) {
		CFRelease(path);
		CFRelease(marker);
		free(w);
		return NULL;
	}
	FSEventStreamContext ctx = {0, w, NULL, NULL, NULL};
	/* Include the entire history chunk containing since. Its coalesced paths
	 * can carry IDs at/before the cursor and would otherwise be skipped. The
	 * consumer deduplicates paths and never moves its cursor backwards. */
	w->stream = FSEventStreamCreate(NULL, callback, &ctx, paths, since ? since : kFSEventStreamEventIdSinceNow, latency,
	                                kFSEventStreamCreateFlagNoDefer | kFSEventStreamCreateFlagFileEvents |
	                                kFSEventStreamCreateFlagWatchRoot | kFSEventStreamCreateFlagFullHistory);
	CFRelease(paths);
	CFRelease(path);
	CFRelease(marker);
	if (!w->stream) {
		free(w);
		return NULL;
	}
	w->queue = dispatch_queue_create("ebb.fsevents", DISPATCH_QUEUE_SERIAL);
	if (!w->queue) {
		FSEventStreamRelease(w->stream);
		free(w);
		return NULL;
	}
	FSEventStreamSetDispatchQueue(w->stream, w->queue);
	if (!FSEventStreamStart(w->stream)) {
		FSEventStreamInvalidate(w->stream);
		FSEventStreamRelease(w->stream);
		dispatch_release(w->queue);
		free(w);
		return NULL;
	}
	return w;
}

void ebb_watch_flush(ebb_watch *w) { FSEventStreamFlushSync(w->stream); }

void ebb_watch_stop(ebb_watch *w) {
	/* On the stream's own queue, so a callback already running finishes first. */
	dispatch_sync(w->queue, ^{
		FSEventStreamStop(w->stream);
		FSEventStreamInvalidate(w->stream);
	});
	FSEventStreamRelease(w->stream);
	dispatch_release(w->queue);
	free(w);
}
