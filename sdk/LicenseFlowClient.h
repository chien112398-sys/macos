//
//  LicenseFlowClient.h
//  LicenseFlow Objective-C / C Client SDK v4.2
//  Compatible with iOS 13+ / macOS 10.15+ (Xcode & Theos / Clang)
//

#import <Foundation/Foundation.h>
#import "Models/LFApiResult.h"

NS_ASSUME_NONNULL_BEGIN

@interface LicenseFlowClient : NSObject

@property (nonatomic, copy, readonly) NSString *serverUrl;
@property (nonatomic, copy, readonly) NSString *appId;
@property (nonatomic, copy, readonly) NSString *version;
@property (nonatomic, copy, readonly) NSString *deviceId;
@property (nonatomic, copy, readonly, nullable) NSString *licenseKey;
@property (nonatomic, copy, readonly, nullable) NSString *sessionToken;
@property (nonatomic, assign, readonly) BOOL isLoggedIn;
@property (nonatomic, assign) BOOL enforceSignature;

/// Khởi tạo LicenseFlowClient với cấu hình máy chủ
- (instancetype)initWithServerUrl:(NSString *)serverUrl
                            appId:(NSString *)appId
                          version:(NSString *)version
                     publicKeyPem:(nullable NSString *)publicKeyPem
            pinnedPublicKeySha256:(nullable NSString *)pinnedPublicKeySha256;

/// Khởi tạo phiên kết nối máy chủ (/api/public/v1/app/init)
- (void)initSessionWithCompletion:(void (^)(LFApiResult *result))completion;

/// Kích hoạt bản quyền với license key (/api/public/v1/license/activate)
- (void)activateWithKey:(NSString *)licenseKey
             completion:(void (^)(LFApiResult *result))completion;

/// Kiểm tra trạng thái bản quyền hiện tại (/api/public/v1/license/check)
- (void)checkWithCompletion:(void (^)(LFApiResult *result))completion;

/// Duy trì phiên làm việc định kỳ (/api/public/v1/license/heartbeat)
- (void)heartbeatWithCompletion:(void (^)(LFApiResult *result))completion;

/// Tải dynamic payload được mã hóa từ server (/api/public/v1/license/payload)
- (void)fetchPayloadWithCompletion:(void (^)(NSData * _Nullable payloadData, NSError * _Nullable error))completion;

/// Hủy kích hoạt thiết bị khỏi license (/api/public/v1/license/deactivate)
- (void)deactivateWithCompletion:(nullable void (^)(BOOL success))completion;

/// Xóa trắng vùng nhớ RAM chứa session token và key
- (void)wipeSession;

@end

NS_ASSUME_NONNULL_END
