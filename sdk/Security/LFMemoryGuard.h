//
//  LFMemoryGuard.h
//  LicenseFlow Objective-C / C Client SDK v4.2
//

#import <Foundation/Foundation.h>

NS_ASSUME_NONNULL_BEGIN

@interface LFMemoryGuard : NSObject

/// Lưu trữ Session Token dưới dạng byte mã hóa XOR xoay vòng trên RAM
- (void)storeSessionToken:(NSString *)token;

/// Lấy lại Session Token giải mã tạm thời
- (nullable NSString *)retrieveSessionToken;

/// Kiểm tra còn phiên hợp lệ không
- (BOOL)hasValidSession;

/// Xóa trắng vùng nhớ RAM chứa dữ liệu nhạy cảm bằng memset_s
- (void)wipe;

@end

NS_ASSUME_NONNULL_END
