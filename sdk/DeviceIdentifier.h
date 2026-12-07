//
//  DeviceIdentifier.h
//  LicenseFlow Objective-C / C Client SDK v4.2
//

#import <Foundation/Foundation.h>

NS_ASSUME_NONNULL_BEGIN

@interface DeviceIdentifier : NSObject

/// Lấy HWID 32 ký tự duy nhất của thiết bị (Keychain bền vững trên iOS, IOPlatformUUID trên macOS)
+ (NSString *)getDeviceId;

/// Lấy tên thiết bị hiển thị
+ (NSString *)getDeviceName;

@end

NS_ASSUME_NONNULL_END
