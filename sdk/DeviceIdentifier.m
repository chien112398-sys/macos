//
//  DeviceIdentifier.m
//  LicenseFlow Objective-C / C Client SDK v4.2
//

#import "DeviceIdentifier.h"
#import <CommonCrypto/CommonDigest.h>
#include <TargetConditionals.h>

#if TARGET_OS_IPHONE || TARGET_OS_IOS || TARGET_OS_TV || TARGET_OS_WATCH
#import <UIKit/UIKit.h>
#import <Security/Security.h>
#else
#import <IOKit/IOKitLib.h>
#endif

@implementation DeviceIdentifier

+ (NSString *)getDeviceId {
    static NSString *cachedHwid = nil;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{
        NSString *rawId = nil;

#if TARGET_OS_IPHONE || TARGET_OS_IOS || TARGET_OS_TV || TARGET_OS_WATCH
        // 1. iOS: Kiểm tra UUID đã lưu trong Keychain để bảo toàn HWID khi gỡ/cài lại app
        rawId = [self readKeychainUUID];
        if (!rawId || rawId.length == 0) {
            rawId = [[[UIDevice currentDevice] identifierForVendor] UUIDString];
            if (!rawId || rawId.length == 0) {
                rawId = [[NSUUID UUID] UUIDString];
            }
            [self saveKeychainUUID:rawId];
        }
#else
        // 2. macOS: Đọc IOPlatformUUID từ phần cứng
        io_service_t platformExpert = IOServiceGetMatchingService(0, IOServiceMatching("IOPlatformExpertDevice"));
        if (platformExpert) {
            CFTypeRef uuidRef = IORegistryEntryCreateCFProperty(platformExpert, CFSTR(kIOPlatformUUIDKey), kCFAllocatorDefault, 0);
            if (uuidRef) {
                rawId = [(__bridge NSString *)uuidRef copy];
                CFRelease(uuidRef);
            }
            IOObjectRelease(platformExpert);
        }
        if (!rawId || rawId.length == 0) {
            rawId = [[NSHost currentHost] localizedName] ?: @"Mac-Device";
        }
#endif

        // Chuẩn hóa thành SHA-256 32 ký tự hex viết hoa
        const char *cStr = [rawId UTF8String];
        unsigned char digest[CC_SHA256_DIGEST_LENGTH];
        CC_SHA256(cStr, (CC_LONG)strlen(cStr), digest);

        NSMutableString *output = [NSMutableString stringWithCapacity:32];
        for (int i = 0; i < 16; i++) {
            [output appendFormat:@"%02X", digest[i]];
        }
        cachedHwid = [output copy];
    });

    return cachedHwid;
}

+ (NSString *)getDeviceName {
#if TARGET_OS_IPHONE || TARGET_OS_IOS || TARGET_OS_TV || TARGET_OS_WATCH
    return [[UIDevice currentDevice] name] ?: @"Apple-Device";
#else
    return [[NSHost currentHost] localizedName] ?: @"Mac-Device";
#endif
}

#if TARGET_OS_IPHONE || TARGET_OS_IOS || TARGET_OS_TV || TARGET_OS_WATCH
+ (nullable NSString *)readKeychainUUID {
    NSDictionary *query = @{
        (__bridge id)kSecClass: (__bridge id)kSecClassGenericPassword,
        (__bridge id)kSecAttrService: @"com.licenseflow.deviceid",
        (__bridge id)kSecAttrAccount: @"hwid",
        (__bridge id)kSecReturnData: @YES,
        (__bridge id)kSecMatchLimit: (__bridge id)kSecMatchLimitOne
    };

    CFTypeRef result = NULL;
    OSStatus status = SecItemCopyMatching((__bridge CFDictionaryRef)query, &result);
    if (status == errSecSuccess && result) {
        NSData *data = (__bridge_transfer NSData *)result;
        return [[NSString alloc] initWithData:data encoding:NSUTF8StringEncoding];
    }
    return nil;
}

+ (void)saveKeychainUUID:(NSString *)uuid {
    NSData *data = [uuid dataUsingEncoding:NSUTF8StringEncoding];
    NSDictionary *query = @{
        (__bridge id)kSecClass: (__bridge id)kSecClassGenericPassword,
        (__bridge id)kSecAttrService: @"com.licenseflow.deviceid",
        (__bridge id)kSecAttrAccount: @"hwid",
        (__bridge id)kSecValueData: data,
        (__bridge id)kSecAttrAccessible: (__bridge id)kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly
    };

    SecItemDelete((__bridge CFDictionaryRef)query);
    SecItemAdd((__bridge CFDictionaryRef)query, NULL);
}
#endif

@end
