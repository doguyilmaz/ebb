#import <Foundation/Foundation.h>
#include <stdlib.h>
#include <string.h>
#include "strings_darwin.h"

char *ebb_plist_strings(const void *bytes, size_t length, const char *keys_json) {
 @autoreleasepool {
  NSData *data = [NSData dataWithBytesNoCopy:(void *)bytes length:length freeWhenDone:NO];
  id plist = [NSPropertyListSerialization propertyListWithData:data options:NSPropertyListImmutable format:nil error:nil];
  if (![plist isKindOfClass:[NSDictionary class]]) return NULL;
  NSData *keyData = [[NSString stringWithUTF8String:keys_json] dataUsingEncoding:NSUTF8StringEncoding];
  id keys = [NSJSONSerialization JSONObjectWithData:keyData options:0 error:nil];
  if (![keys isKindOfClass:[NSArray class]]) return NULL;
  NSMutableDictionary *result = [NSMutableDictionary dictionary];
  for (NSString *key in keys) {
   id value = plist[key];
   if ([value isKindOfClass:[NSString class]]) result[key] = value;
  }
  NSData *json = [NSJSONSerialization dataWithJSONObject:result options:0 error:nil];
  if (!json) return NULL;
  char *out = malloc(json.length + 1);
  if (!out) return NULL;
  memcpy(out, json.bytes, json.length);
  out[json.length] = 0;
  return out;
 }
}
