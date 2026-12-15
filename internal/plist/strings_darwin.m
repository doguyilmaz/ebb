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

char *ebb_plist_dictionary_json(const void *bytes, size_t length) {
 @autoreleasepool {
  NSData *data = [NSData dataWithBytesNoCopy:(void *)bytes length:length freeWhenDone:NO];
  id plist = [NSPropertyListSerialization propertyListWithData:data options:NSPropertyListImmutable format:NULL error:nil];
  if (![plist isKindOfClass:[NSDictionary class]] || ![NSJSONSerialization isValidJSONObject:plist]) return NULL;
  return copy_json(plist);
 }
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

char *ebb_plist_binary_launch_agent(const void *bytes, size_t length, bool *simple_invocation, size_t *key_count) {
 *simple_invocation = false;
 @autoreleasepool {
  NSData *data = [NSData dataWithBytesNoCopy:(void *)bytes length:length freeWhenDone:NO];
  NSPropertyListFormat format = 0;
  id plist = [NSPropertyListSerialization propertyListWithData:data options:NSPropertyListImmutable format:&format error:nil];
  if (format != NSPropertyListBinaryFormat_v1_0 || ![plist isKindOfClass:[NSDictionary class]]) return NULL;
  *key_count = [plist count];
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
  BOOL plainArguments = YES;
  if (arguments) {
   if (![arguments isKindOfClass:[NSArray class]] || [arguments count] == 0) return copy_json(result);
   for (id argument in arguments) {
    if (![argument isKindOfClass:[NSString class]]) return copy_json(result);
    plainArguments = plainArguments && [argument rangeOfCharacterFromSet:NSCharacterSet.controlCharacterSet].location == NSNotFound;
   }
   NSString *first = [arguments firstObject];
   if (first.length == 0 || (program && ![program isEqualToString:first])) return copy_json(result);
   program = first;
  }
  if (program) {
   result[@"ReferencedProgram"] = program;
   id session = plist[@"LimitLoadToSessionType"];
   *simple_invocation = plainArguments && (!session || ([session isKindOfClass:[NSString class]] && [session isEqualToString:@"Aqua"]));
  }
  return copy_json(result);
 }
}
