//
//  LFAntiTamper.h
//  LicenseFlow Objective-C / C Client SDK v4.2
//

#import <Foundation/Foundation.h>

NS_ASSUME_NONNULL_BEGIN

@interface LFAntiTamper : NSObject

/// Kích hoạt cờ chống gỡ lỗi (PT_DENY_ATTACH)
+ (void)applyAntiDebugProtections;

/// Kiểm tra tiến trình có đang bị gỡ lỗi qua sysctl P_TRACED
+ (BOOL)isDebuggerAttached;

/// Quét danh sách Dynamic Libraries để phát hiện Frida, Substrate, Cycript
+ (BOOL)checkInjectedLibraries;

/// Kiểm tra sai lệch thời gian thực thi (Mach Time Anomaly)
+ (BOOL)checkTimingAnomaly;

@end

NS_ASSUME_NONNULL_END
