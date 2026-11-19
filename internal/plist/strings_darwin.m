#import <Foundation/Foundation.h>
#include <stdlib.h>
#include <string.h>
#include "strings_darwin.h"

static BOOL is_key_alias(NSString *key, NSString *expected) {
 return ![key isEqualToString:expected] && [key caseInsensitiveCompare:expected] == NSOrderedSame;
}

static char *copy_json(NSDictionary *fields) {
 NSData *json = [NSJSONSerialization dataWithJSONObject:fields options:0 error:nil];
 if (!json) return NULL;
 char *out = malloc(json.length + 1);
 if (!out) return NULL;
 memcpy(out, json.bytes, json.length);
 out[json.length] = 0;
 return out;
}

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
  return copy_json(result);
 }
}

char *ebb_plist_binary_launch_agent(const void *bytes, size_t length) {
 @autoreleasepool {
  NSData *data = [NSData dataWithBytesNoCopy:(void *)bytes length:length freeWhenDone:NO];
  NSPropertyListFormat format = 0;
  id plist = [NSPropertyListSerialization propertyListWithData:data options:NSPropertyListImmutable format:&format error:nil];
  if (format != NSPropertyListBinaryFormat_v1_0 || ![plist isKindOfClass:[NSDictionary class]]) return NULL;
  NSMutableDictionary *result = [NSMutableDictionary dictionary];
  for (NSString *key in @[@"Label", @"Program", @"BundleProgram"]) {
   id value = plist[key];
   if ([value isKindOfClass:[NSString class]]) result[key] = value;
  }
  // These directives can change the meaning of an absolute program path.
  for (NSString *key in plist) {
   if (![key isKindOfClass:[NSString class]]) return NULL;
   if ([key caseInsensitiveCompare:@"RootDirectory"] == NSOrderedSame ||
       [key caseInsensitiveCompare:@"BundleProgram"] == NSOrderedSame ||
       is_key_alias(key, @"Label") || is_key_alias(key, @"Program") || is_key_alias(key, @"ProgramArguments")) {
    return copy_json(result);
   }
  }
  id program = plist[@"Program"];
  if (program && (![program isKindOfClass:[NSString class]] || [program length] == 0)) return copy_json(result);
  id arguments = plist[@"ProgramArguments"];
  if (arguments) {
   if (![arguments isKindOfClass:[NSArray class]] || [arguments count] == 0) return copy_json(result);
   for (id argument in arguments) {
    if (![argument isKindOfClass:[NSString class]]) return copy_json(result);
   }
   NSString *first = [arguments firstObject];
   if (first.length == 0 || (program && ![program isEqualToString:first])) return copy_json(result);
   program = first;
  }
  if (program) result[@"ReferencedProgram"] = program;
  return copy_json(result);
 }
}
