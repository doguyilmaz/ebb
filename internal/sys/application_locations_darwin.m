//go:build darwin && cgo

#import <AppKit/AppKit.h>
#import <CoreServices/CoreServices.h>
#include <stdatomic.h>
#include <stdlib.h>
#include <string.h>
#include <time.h>
#include <libproc.h>
#include <sys/proc.h>
#include <unistd.h>
#include "application_locations_darwin.h"

struct ebb_locations_cancel { atomic_bool cancelled; };
ebb_locations_cancel *ebb_locations_cancel_new(void) {
 ebb_locations_cancel *state = calloc(1, sizeof(*state));
 if (state) atomic_init(&state->cancelled, false);
 return state;
}
void ebb_locations_cancel_set(ebb_locations_cancel *state) { atomic_store(&state->cancelled, true); }
void ebb_locations_cancel_free(ebb_locations_cancel *state) { free(state); }
void ebb_locations_result_free(ebb_locations_result result) { free(result.paths); }

static bool ebb_same_process(int pid,uint64_t started,uint32_t uid) {
 struct proc_bsdinfo info;
 int size = proc_pidinfo(pid, PROC_PIDTBSDINFO, 0, &info, sizeof(info));
 return size == sizeof(info) && uid == geteuid() && info.pbi_uid == uid &&
  (uint64_t)info.pbi_start_tvsec * 1000000 + info.pbi_start_tvusec == started;
}

char *ebb_running_application_identifier(int pid,uint64_t started,uint32_t uid) {
 @autoreleasepool {
  @try {
   if (!ebb_same_process(pid,started,uid)) return NULL;
   NSRunningApplication *app = [NSRunningApplication runningApplicationWithProcessIdentifier:pid];
   NSString *identifier = app.bundleIdentifier;
   if (!app || app.terminated || !identifier) return NULL;
   NSData *data = [identifier dataUsingEncoding:NSUTF8StringEncoding];
   if (!data || !data.length || data.length > 255 || memchr(data.bytes,0,data.length) || !ebb_same_process(pid,started,uid)) return NULL;
   char *copy = malloc(data.length+1);
   if (!copy) return NULL;
   memcpy(copy,data.bytes,data.length); copy[data.length]=0;
   return copy;
  } @catch (NSException *exception) { return NULL; }
 }
}

static double ebb_locations_now(void) {
 struct timespec value;
 if (clock_gettime(CLOCK_MONOTONIC, &value) != 0) return -1;
 return (double)value.tv_sec + (double)value.tv_nsec / 1000000000.0;
}

static int ebb_locations_append(ebb_locations_result *result, CFStringRef path) {
 if (!path || CFGetTypeID(path) != CFStringGetTypeID()) return 1;
 char bytes[4097];
 CFIndex used = 0;
 CFIndex converted = CFStringGetBytes(path, CFRangeMake(0, CFStringGetLength(path)), kCFStringEncodingUTF8, 0, false, (UInt8 *)bytes, 4096, &used);
 if (converted != CFStringGetLength(path) || used <= 0 || used > 4096 || memchr(bytes, 0, (size_t)used)) return 2;
 bytes[used] = 0;
 if (bytes[0] != '/') return 2;
 size_t length = (size_t)used;
 if (!length || length > 4096) return 2;
 for (uint32_t offset = 0; offset < result->bytes; offset += (uint32_t)strlen(result->paths + offset) + 1) {
  if (strcmp(result->paths + offset, bytes) == 0) return 0;
 }
 if (result->count >= 256 || length + 1 > (1u << 20) - result->bytes) return 2;
 char *grown = realloc(result->paths, result->bytes + length + 1);
 if (!grown) return 1;
 result->paths = grown;
 memcpy(result->paths + result->bytes, bytes, length + 1);
 result->bytes += (uint32_t)length + 1;
 result->count++;
 return 0;
}

ebb_locations_result ebb_known_application_locations(const char *identifier, ebb_locations_cancel *state) {
 ebb_locations_result result = {0};
 @autoreleasepool {
  MDQueryRef query = NULL;
  CFArrayRef scope = NULL;
  @try {
   NSString *name = [NSString stringWithUTF8String:identifier];
   if (!name || name.length > 255 || atomic_load(&state->cancelled)) { result.status = 3; return result; }
   if (@available(macOS 12.0, *)) {
    NSArray<NSURL *> *registered = [[NSWorkspace sharedWorkspace] URLsForApplicationsWithBundleIdentifier:name];
    if (![registered isKindOfClass:[NSArray class]]) { result.status = 1; return result; }
    if (registered.count > 256) { result.status = 2; return result; }
    for (NSURL *url in registered) {
     if (atomic_load(&state->cancelled)) { result.status = 3; return result; }
     if (![url isKindOfClass:[NSURL class]] || !url.isFileURL) { result.status = 1; return result; }
     result.status = ebb_locations_append(&result, (__bridge CFStringRef)url.path);
     if (result.status) return result;
    }
   } else { result.status = 1; return result; }
   // The Go seam accepts only plain ASCII identifier characters, never query
   // syntax. Include sub-identifiers used by helpers/extensions. This searches
   // metadata only, not executable contents or an unindexed whole filesystem.
   if (atomic_load(&state->cancelled)) { result.status = 3; return result; }
   NSString *expression = [NSString stringWithFormat:@"(kMDItemCFBundleIdentifier == \"%@\"c) || (kMDItemCFBundleIdentifier == \"%@.*\"c)", name, name];
   query = MDQueryCreate(kCFAllocatorDefault, (__bridge CFStringRef)expression, NULL, NULL);
   if (!query) { result.status = 1; return result; }
   const void *scopeValue = kMDQueryScopeComputerIndexed;
   scope = CFArrayCreate(kCFAllocatorDefault, &scopeValue, 1, &kCFTypeArrayCallBacks);
   if (!scope) { result.status = 1; return result; }
   MDQuerySetSearchScope(query, scope, 0);
   CFRelease(scope); scope = NULL;
   MDQuerySetMaxCount(query, 257);
   double start = ebb_locations_now();
   if (start < 0 || !MDQueryExecute(query, 0)) { result.status = 1; return result; }
   while (!MDQueryIsGatheringComplete(query)) {
    double now = ebb_locations_now();
    if (atomic_load(&state->cancelled)) { result.status = 3; break; }
    if (now < 0 || now - start >= 5.0) { result.status = 4; break; }
    SInt32 outcome = CFRunLoopRunInMode(kCFRunLoopDefaultMode, 0.02, true);
    if (outcome == kCFRunLoopRunFinished && !MDQueryIsGatheringComplete(query)) { result.status = 1; break; }
   }
   MDQueryDisableUpdates(query);
   if (!result.status) {
    CFIndex count = MDQueryGetResultCount(query);
    if (count < 0 || count > 256) result.status = 2;
    for (CFIndex i = 0; !result.status && i < count; i++) {
     if (atomic_load(&state->cancelled)) { result.status = 3; break; }
     CFTypeRef path = MDQueryGetAttributeValueOfResultAtIndex(query, kMDItemPath, i);
     result.status = ebb_locations_append(&result, path);
    }
   }
  } @catch (NSException *exception) {
   result.status = 1;
  } @finally {
   if (scope) CFRelease(scope);
   if (query) { MDQueryStop(query); CFRelease(query); }
  }
 }
 return result;
}
