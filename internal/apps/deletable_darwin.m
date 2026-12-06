#import <Foundation/Foundation.h>
int ebb_app_deletable(const char *path) {
 @autoreleasepool {
  NSString *name = [NSString stringWithUTF8String:path];
  return name && [[NSFileManager defaultManager] isDeletableFileAtPath:name];
 }
}
