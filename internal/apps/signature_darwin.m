#import <Foundation/Foundation.h>
#import <Security/Security.h>
#include <stdlib.h>
#include <string.h>

static NSString *ebb_bounded_signature_string(id value) {
 if (![value isKindOfClass:[NSString class]] || [value length] > 4096) return nil;
 NSData *bytes = [value dataUsingEncoding:NSUTF8StringEncoding];
 return bytes && bytes.length <= 4096 ? value : nil;
}

// The information getter can implicitly inspect its CodeDirectory. Establish
// an offline metadata-only validation policy first. No executable/resource walk,
// app launch or containerURL call is requested; this is not full code validation.
char *ebb_app_signature(const char *path) {
 @autoreleasepool {
  NSString *name = [NSString stringWithUTF8String:path];
  if (!name) return NULL;
  SecStaticCodeRef code = NULL;
  OSStatus status = SecStaticCodeCreateWithPath((__bridge CFURLRef)[NSURL fileURLWithPath:name], kSecCSDefaultFlags, &code);
  if (status != errSecSuccess || !code) { if (code) CFRelease(code); return NULL; }
  OSStatus metadataStatus = SecStaticCodeCheckValidity(code, kSecCSBasicValidateOnly | kSecCSNoNetworkAccess, NULL);
  CFDictionaryRef raw = NULL;
  status = SecCodeCopySigningInformation(code, kSecCSSigningInformation | kSecCSSkipResourceDirectory, &raw);
  CFRelease(code);
  NSDictionary *information = CFBridgingRelease(raw);
  NSMutableDictionary *result = [@{@"groups":@[], @"complete":@YES} mutableCopy];
  if (metadataStatus == errSecCSUnsigned || status == errSecCSUnsigned) result[@"state"] = @"unsigned";
  else {
   if (status != errSecSuccess || ![information isKindOfClass:[NSDictionary class]]) return NULL;
   result[@"state"] = @"recorded";
   result[@"metadataChecked"] = metadataStatus == errSecSuccess ? @YES : @NO;
   id flags = information[(__bridge NSString *)kSecCodeInfoFlags];
   if (![flags isKindOfClass:[NSNumber class]]) return NULL;
   result[@"adHoc"] = ([flags unsignedIntValue] & kSecCodeSignatureAdhoc) != 0 ? @YES : @NO;
   for (NSArray *pair in @[@[@"identifier",(__bridge NSString *)kSecCodeInfoIdentifier],@[@"team",(__bridge NSString *)kSecCodeInfoTeamIdentifier]]) {
    id value = information[pair[1]];
    if (value) { NSString *text = ebb_bounded_signature_string(value); if (!text) return NULL; result[pair[0]] = text; }
   }
   id hash = information[(__bridge NSString *)kSecCodeInfoUnique];
   if ([hash isKindOfClass:[NSData class]] && [hash length] <= 64) {
    NSMutableString *text = [NSMutableString string];
    const unsigned char *bytes = [hash bytes];
    for (NSUInteger index=0; index<[hash length]; index++) [text appendFormat:@"%02x",bytes[index]];
    result[@"codeHash"] = text;
   }
   id certificates = information[(__bridge NSString *)kSecCodeInfoCertificates];
   if ([certificates isKindOfClass:[NSArray class]] && [certificates count] > 0 && [certificates count] <= 16) {
    CFTypeRef first = (__bridge CFTypeRef)certificates[0];
    if (CFGetTypeID(first) == SecCertificateGetTypeID()) {
     NSString *summary = CFBridgingRelease(SecCertificateCopySubjectSummary((SecCertificateRef)first));
     NSString *text = ebb_bounded_signature_string(summary); if (text) result[@"signer"] = text;
    }
   }
   id entitlements = information[(__bridge NSString *)kSecCodeInfoEntitlementsDict];
   id blob = information[(__bridge NSString *)kSecCodeInfoEntitlements];
   if (!entitlements && [blob isKindOfClass:[NSData class]] && [blob length] > 0) result[@"complete"] = @NO;
   if (entitlements && ![entitlements isKindOfClass:[NSDictionary class]]) result[@"complete"] = @NO;
   else {
    id groups = entitlements[@"com.apple.security.application-groups"];
    if (groups) {
     if (![groups isKindOfClass:[NSArray class]]) result[@"complete"] = @NO;
     else {
      NSMutableArray *names = [NSMutableArray array];
      if ([groups count] > 64) result[@"complete"] = @NO;
      for (NSUInteger index=0;index<MIN((NSUInteger)64,[groups count]);index++) {
       NSString *text = ebb_bounded_signature_string(groups[index]);
       if (!text) result[@"complete"] = @NO; else [names addObject:text];
      }
      result[@"groups"] = names;
     }
    }
   }
  }
  NSData *json = [NSJSONSerialization dataWithJSONObject:result options:0 error:nil];
  if (!json || json.length > 32768) return NULL;
  char *output = malloc(json.length + 1); if (!output) return NULL;
  memcpy(output,json.bytes,json.length);output[json.length]=0;return output;
 }
}
