//
//  LicenseFlowClient.m
//  LicenseFlow Objective-C / C Client SDK v4.2
//

#import "LicenseFlowClient.h"
#import "DeviceIdentifier.h"
#import "Security/LFCryptoUtils.h"
#import "Security/LFAntiTamper.h"
#import "Security/LFMemoryGuard.h"
#import <Security/Security.h>

@interface LicenseFlowClient () <NSURLSessionDelegate>

@property (nonatomic, copy, readwrite) NSString *serverUrl;
@property (nonatomic, copy, readwrite) NSString *appId;
@property (nonatomic, copy, readwrite) NSString *version;
@property (nonatomic, copy, readwrite) NSString *deviceId;
@property (nonatomic, copy, readwrite, nullable) NSString *licenseKey;
@property (nonatomic, copy, nullable) NSString *publicKeyPem;
@property (nonatomic, copy, nullable) NSString *pinnedPublicKeySha256;
@property (nonatomic, strong) LFMemoryGuard *memoryGuard;
@property (nonatomic, strong) NSURLSession *session;

@end

@implementation LicenseFlowClient

- (instancetype)initWithServerUrl:(NSString *)serverUrl
                            appId:(NSString *)appId
                          version:(NSString *)version
                     publicKeyPem:(nullable NSString *)publicKeyPem
            pinnedPublicKeySha256:(nullable NSString *)pinnedPublicKeySha256 {
    self = [super init];
    if (self) {
        _serverUrl = [serverUrl stringByTrimmingCharactersInSet:[NSCharacterSet characterSetWithCharactersInString:@"/"]];
        _appId = [appId copy];
        _version = version.length > 0 ? [version copy] : @"1.0.0";
        _publicKeyPem = [publicKeyPem copy];
        _pinnedPublicKeySha256 = [pinnedPublicKeySha256 uppercaseString];
        _deviceId = [DeviceIdentifier getDeviceId];
        _memoryGuard = [[LFMemoryGuard alloc] init];
        _enforceSignature = YES;

        // Khởi chạy các biện pháp bảo vệ chống Debug / Inject
        [LFAntiTamper applyAntiDebugProtections];
        [LFAntiTamper checkInjectedLibraries];

        NSURLSessionConfiguration *config = [NSURLSessionConfiguration ephemeralSessionConfiguration];
        config.timeoutIntervalForRequest = 15.0;
        config.timeoutIntervalForResource = 30.0;
        _session = [NSURLSession sessionWithConfiguration:config delegate:self delegateQueue:nil];
    }
    return self;
}

- (BOOL)isLoggedIn {
    return [_memoryGuard hasValidSession] && _licenseKey.length > 0;
}

- (nullable NSString *)sessionToken {
    return [_memoryGuard retrieveSessionToken];
}

#pragma mark - API Calls

- (void)initSessionWithCompletion:(void (^)(LFApiResult *result))completion {
    int64_t timestampMs = (int64_t)([[NSDate date] timeIntervalSince1970] * 1000.0);
    NSString *nonce = [LFCryptoUtils generateRandomNonce];

    NSDictionary *body = @{
        @"appId": self.appId,
        @"version": self.version,
        @"deviceId": self.deviceId,
        @"timestamp": @(timestampMs),
        @"nonce": nonce
    };

    __weak typeof(self) weakSelf = self;
    [self sendPostRequest:@"/api/public/v1/app/init" body:body completion:^(NSDictionary *json, NSData *rawData, NSError *error) {
        __strong typeof(weakSelf) strongSelf = weakSelf;
        if (error || !json) {
            completion([LFApiResult failedWithMessage:error.localizedDescription ?: @"Không thể kết nối máy chủ." code:@"NETWORK_ERROR"]);
            return;
        }

        BOOL success = [json[@"success"] boolValue];
        NSString *msg = json[@"message"] ?: @"";

        if (!success) {
            completion([LFApiResult failedWithMessage:msg code:json[@"code"]]);
            return;
        }

        // Tự động lưu server public key nếu server trả về và client chưa được cấu hình sẵn
        NSString *returnedPubKey = json[@"publicKey"];
        if (strongSelf.publicKeyPem.length == 0 && returnedPubKey.length > 0) {
            strongSelf.publicKeyPem = returnedPubKey;
        }

        BOOL sigValid = [strongSelf verifyResponseSignature:json rawData:rawData requestNonce:nonce];
        if (!sigValid && strongSelf.enforceSignature) {
            completion([LFApiResult failedWithMessage:@"Xác thực chữ ký phản hồi thất bại (Init)." code:@"INVALID_SIGNATURE"]);
            return;
        }

        LFApiResult *res = [LFApiResult successWithMessage:msg.length > 0 ? msg : @"Khởi tạo phiên thành công."];
        res.valid = YES;
        res.updateAvailable = [json[@"update_available"] boolValue] || [json[@"updateAvailable"] boolValue];
        res.latestVersion = json[@"version"] ?: json[@"latest_version"];
        res.isSignatureVerified = sigValid;
        res.rawData = json;
        completion(res);
    }];
}

- (void)activateWithKey:(NSString *)licenseKey completion:(void (^)(LFApiResult *result))completion {
    NSString *cleanKey = [licenseKey stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]];
    if (cleanKey.length == 0) {
        completion([LFApiResult failedWithMessage:@"License key không được để trống." code:@"EMPTY_KEY"]);
        return;
    }

    int64_t timestampMs = (int64_t)([[NSDate date] timeIntervalSince1970] * 1000.0);
    NSString *nonce = [LFCryptoUtils generateRandomNonce];

    NSDictionary *body = @{
        @"appId": self.appId,
        @"key": cleanKey,
        @"deviceId": self.deviceId,
        @"deviceName": [DeviceIdentifier getDeviceName],
        @"timestamp": @(timestampMs),
        @"nonce": nonce
    };

    __weak typeof(self) weakSelf = self;
    [self sendPostRequest:@"/api/public/v1/license/activate" body:body completion:^(NSDictionary *json, NSData *rawData, NSError *error) {
        __strong typeof(weakSelf) strongSelf = weakSelf;
        if (error || !json) {
            completion([LFApiResult failedWithMessage:error.localizedDescription ?: @"Kích hoạt thất bại." code:@"NETWORK_ERROR"]);
            return;
        }

        BOOL success = [json[@"success"] boolValue];
        if (!success) {
            completion([LFApiResult failedWithMessage:json[@"message"] ?: @"Key không hợp lệ." code:json[@"code"]]);
            return;
        }

        BOOL sigValid = [strongSelf verifyResponseSignature:json rawData:rawData requestNonce:nonce];
        if (!sigValid && strongSelf.enforceSignature) {
            completion([LFApiResult failedWithMessage:@"Lỗi xác thực chữ ký máy chủ. Gói phản hồi có thể đã bị can thiệp." code:@"INVALID_SIGNATURE"]);
            return;
        }

        strongSelf.licenseKey = cleanKey;
        NSString *sessionToken = json[@"sessionToken"] ?: json[@"session_token"];
        if (sessionToken.length > 0) {
            [strongSelf.memoryGuard storeSessionToken:sessionToken];
        }

        LFApiResult *res = [LFApiResult successWithMessage:json[@"message"] ?: @"Kích hoạt thành công."];
        res.valid = YES;
        res.licenseKey = cleanKey;
        res.status = json[@"status"] ?: @"ACTIVE";
        res.expiresAt = json[@"expiresAt"] ?: json[@"expires_at"];
        res.firstActivatedAt = json[@"firstActivatedAt"] ?: json[@"first_activated_at"];
        res.durationSeconds = [json[@"durationSeconds"] ?: json[@"duration_seconds"] integerValue];
        res.maxDevices = [json[@"maxDevices"] ?: json[@"max_devices"] integerValue];
        res.devicesUsed = [json[@"devicesUsed"] ?: json[@"devices_used"] integerValue];
        res.sessionToken = sessionToken;
        res.isSignatureVerified = sigValid;
        res.rawData = json;
        completion(res);
    }];
}

- (void)checkWithCompletion:(void (^)(LFApiResult *result))completion {
    if (!self.isLoggedIn) {
        completion([LFApiResult failedWithMessage:@"Chưa đăng nhập." code:@"NOT_LOGGED_IN"]);
        return;
    }

    int64_t timestampMs = (int64_t)([[NSDate date] timeIntervalSince1970] * 1000.0);
    NSString *nonce = [LFCryptoUtils generateRandomNonce];
    NSString *token = [self.memoryGuard retrieveSessionToken];

    NSMutableDictionary *body = [@{
        @"appId": self.appId,
        @"key": self.licenseKey ?: @"",
        @"deviceId": self.deviceId,
        @"timestamp": @(timestampMs),
        @"nonce": nonce
    } mutableCopy];

    if (token.length > 0) {
        body[@"sessionToken"] = token;
    }

    __weak typeof(self) weakSelf = self;
    [self sendPostRequest:@"/api/public/v1/license/check" body:body completion:^(NSDictionary *json, NSData *rawData, NSError *error) {
        __strong typeof(weakSelf) strongSelf = weakSelf;
        if (error || !json) {
            completion([LFApiResult failedWithMessage:@"Kiểm tra trạng thái thất bại." code:@"NETWORK_ERROR"]);
            return;
        }

        BOOL success = [json[@"success"] boolValue];
        if (success) {
            BOOL sigValid = [strongSelf verifyResponseSignature:json rawData:rawData requestNonce:nonce];
            if (!sigValid && strongSelf.enforceSignature) {
                [strongSelf wipeSession];
                completion([LFApiResult failedWithMessage:@"Chữ ký phản hồi không hợp lệ." code:@"INVALID_SIGNATURE"]);
                return;
            }

            NSString *newToken = json[@"sessionToken"] ?: json[@"session_token"];
            if (newToken.length > 0) {
                [strongSelf.memoryGuard storeSessionToken:newToken];
            }

            LFApiResult *res = [LFApiResult successWithMessage:@"Bản quyền hợp lệ."];
            res.valid = YES;
            res.status = json[@"status"] ?: @"ACTIVE";
            res.expiresAt = json[@"expiresAt"] ?: json[@"expires_at"];
            res.maxDevices = [json[@"maxDevices"] ?: json[@"max_devices"] integerValue];
            res.devicesUsed = [json[@"devicesUsed"] ?: json[@"devices_used"] integerValue];
            res.sessionToken = newToken ?: token;
            res.isSignatureVerified = sigValid;
            res.rawData = json;
            completion(res);
        } else {
            [strongSelf wipeSession];
            completion([LFApiResult failedWithMessage:json[@"message"] ?: @"Bản quyền đã hết hạn hoặc bị thu hồi." code:json[@"code"]]);
        }
    }];
}

- (void)heartbeatWithCompletion:(void (^)(LFApiResult *result))completion {
    if (!self.isLoggedIn) {
        completion([LFApiResult failedWithMessage:@"Chưa kích hoạt bản quyền." code:@"NOT_LOGGED_IN"]);
        return;
    }

    int64_t timestampMs = (int64_t)([[NSDate date] timeIntervalSince1970] * 1000.0);
    NSString *nonce = [LFCryptoUtils generateRandomNonce];
    NSString *token = [self.memoryGuard retrieveSessionToken];

    NSMutableDictionary *body = [@{
        @"appId": self.appId,
        @"key": self.licenseKey ?: @"",
        @"deviceId": self.deviceId,
        @"timestamp": @(timestampMs),
        @"nonce": nonce
    } mutableCopy];

    if (token.length > 0) {
        body[@"sessionToken"] = token;
    }

    __weak typeof(self) weakSelf = self;
    [self sendPostRequest:@"/api/public/v1/license/heartbeat" body:body completion:^(NSDictionary *json, NSData *rawData, NSError *error) {
        __strong typeof(weakSelf) strongSelf = weakSelf;
        if (error || !json) {
            completion([LFApiResult failedWithMessage:@"Heartbeat timeout." code:@"NETWORK_ERROR"]);
            return;
        }

        BOOL success = [json[@"success"] boolValue];
        if (success) {
            BOOL sigValid = [strongSelf verifyResponseSignature:json rawData:rawData requestNonce:nonce];
            NSString *newToken = json[@"sessionToken"] ?: json[@"session_token"];
            if (newToken.length > 0) {
                [strongSelf.memoryGuard storeSessionToken:newToken];
            }

            LFApiResult *res = [LFApiResult successWithMessage:json[@"message"] ?: @"Heartbeat OK."];
            res.valid = YES;
            res.isSignatureVerified = sigValid;
            res.sessionToken = newToken ?: token;
            res.rawData = json;
            completion(res);
        } else {
            [strongSelf wipeSession];
            completion([LFApiResult failedWithMessage:json[@"message"] ?: @"Phiên làm việc đã bị hủy." code:json[@"code"]]);
        }
    }];
}

- (void)fetchPayloadWithCompletion:(void (^)(NSData * _Nullable payloadData, NSError * _Nullable error))completion {
    if (!self.isLoggedIn) {
        completion(nil, [NSError errorWithDomain:@"LicenseFlow" code:401 userInfo:@{NSLocalizedDescriptionKey: @"Chưa đăng nhập."}]);
        return;
    }

    int64_t timestampMs = (int64_t)([[NSDate date] timeIntervalSince1970] * 1000.0);
    NSString *nonce = [LFCryptoUtils generateRandomNonce];
    NSString *token = [self.memoryGuard retrieveSessionToken];

    NSMutableDictionary *body = [@{
        @"appId": self.appId,
        @"deviceId": self.deviceId,
        @"timestamp": @(timestampMs),
        @"nonce": nonce
    } mutableCopy];

    if (token.length > 0) {
        body[@"sessionToken"] = token;
    }
    if (self.licenseKey.length > 0) {
        body[@"key"] = self.licenseKey;
    }

    __weak typeof(self) weakSelf = self;
    [self sendPostRequest:@"/api/public/v1/license/payload" body:body completion:^(NSDictionary *json, NSData *rawData, NSError *error) {
        __strong typeof(weakSelf) strongSelf = weakSelf;
        if (error || !json) {
            completion(nil, error ?: [NSError errorWithDomain:@"LicenseFlow" code:500 userInfo:@{NSLocalizedDescriptionKey: @"Lỗi tải payload."}]);
            return;
        }

        BOOL sigValid = [strongSelf verifyResponseSignature:json rawData:rawData requestNonce:nonce];
        if (!sigValid && strongSelf.enforceSignature) {
            completion(nil, [NSError errorWithDomain:@"LicenseFlow" code:403 userInfo:@{NSLocalizedDescriptionKey: @"Xác thực chữ ký payload thất bại."}]);
            return;
        }

        NSString *encryptedBase64 = json[@"encryptedPayload"] ?: json[@"encrypted_payload"] ?: json[@"payload"];
        if (encryptedBase64.length == 0) {
            completion(nil, [NSError errorWithDomain:@"LicenseFlow" code:404 userInfo:@{NSLocalizedDescriptionKey: @"Không có payload cấu hình."}]);
            return;
        }

        NSData *cipherData = [[NSData alloc] initWithBase64EncodedString:encryptedBase64 options:NSDataBase64DecodingIgnoreUnknownCharacters];
        completion(cipherData, nil);
    }];
}

- (void)deactivateWithCompletion:(nullable void (^)(BOOL success))completion {
    if (!self.isLoggedIn) {
        if (completion) completion(YES);
        return;
    }

    int64_t timestampMs = (int64_t)([[NSDate date] timeIntervalSince1970] * 1000.0);
    NSString *nonce = [LFCryptoUtils generateRandomNonce];

    NSDictionary *body = @{
        @"appId": self.appId,
        @"key": self.licenseKey ?: @"",
        @"deviceId": self.deviceId,
        @"timestamp": @(timestampMs),
        @"nonce": nonce
    };

    __weak typeof(self) weakSelf = self;
    [self sendPostRequest:@"/api/public/v1/license/deactivate" body:body completion:^(NSDictionary *json, NSData *rawData, NSError *error) {
        [weakSelf wipeSession];
        if (completion) {
            completion(!error && [json[@"success"] boolValue]);
        }
    }];
}

- (void)wipeSession {
    self.licenseKey = nil;
    [self.memoryGuard wipe];
}

#pragma mark - Signature Verification & Networking

- (BOOL)verifyResponseSignature:(NSDictionary *)json rawData:(NSData *)rawData requestNonce:(NSString *)reqNonce {
    NSString *signature = json[@"signature"];
    if (signature.length == 0) return NO;

    if (self.publicKeyPem.length == 0) return NO;

    NSString *respNonce = json[@"nonce"];
    NSNumber *respTimestamp = json[@"timestamp"];

    return [LFCryptoUtils verifyCanonicalResponseJson:json
                                             rawData:rawData
                                           signature:signature
                                               nonce:respNonce ?: reqNonce
                                           timestamp:respTimestamp
                                        publicKeyPem:self.publicKeyPem];
}

- (void)sendPostRequest:(NSString *)endpoint body:(NSDictionary *)body completion:(void (^)(NSDictionary * _Nullable json, NSData * _Nullable rawData, NSError * _Nullable error))completion {
    NSString *urlString = [NSString stringWithFormat:@"%@%@", self.serverUrl, endpoint];
    NSURL *url = [NSURL URLWithString:urlString];
    if (!url) {
        completion(nil, nil, [NSError errorWithDomain:@"LicenseFlow" code:400 userInfo:@{NSLocalizedDescriptionKey: @"URL máy chủ không hợp lệ."}]);
        return;
    }

    NSMutableURLRequest *req = [NSMutableURLRequest requestWithURL:url];
    req.HTTPMethod = @"POST";
    [req setValue:@"application/json; charset=utf-8" forHTTPHeaderField:@"Content-Type"];
    [req setValue:@"LicenseFlow-ObjC-SDK/4.2" forHTTPHeaderField:@"User-Agent"];

    NSString *token = [self.memoryGuard retrieveSessionToken];
    if (token.length > 0) {
        [req setValue:token forHTTPHeaderField:@"x-lf-session-token"];
        [req setValue:[NSString stringWithFormat:@"Bearer %@", token] forHTTPHeaderField:@"Authorization"];
    }

    NSError *jsonError;
    req.HTTPBody = [NSJSONSerialization dataWithJSONObject:body options:0 error:&jsonError];
    if (jsonError) {
        completion(nil, nil, jsonError);
        return;
    }

    [[self.session dataTaskWithRequest:req completionHandler:^(NSData * _Nullable data, NSURLResponse * _Nullable response, NSError * _Nullable error) {
        if (error) {
            dispatch_async(dispatch_get_main_queue(), ^{
                completion(nil, data, error);
            });
            return;
        }

        NSError *parseError;
        NSDictionary *json = [NSJSONSerialization JSONObjectWithData:data ?: [NSData data] options:0 error:&parseError];
        dispatch_async(dispatch_get_main_queue(), ^{
            completion(json, data, parseError);
        });
    }] resume];
}

- (void)URLSession:(NSURLSession *)session
didReceiveChallenge:(NSURLAuthenticationChallenge *)challenge
 completionHandler:(void (^)(NSURLSessionAuthChallengeDisposition disposition, NSURLCredential * _Nullable credential))completionHandler {
    if (![challenge.protectionSpace.authenticationMethod isEqualToString:NSURLAuthenticationMethodServerTrust]) {
        completionHandler(NSURLSessionAuthChallengePerformDefaultHandling, nil);
        return;
    }

    SecTrustRef serverTrust = challenge.protectionSpace.serverTrust;
    if (!serverTrust) {
        completionHandler(NSURLSessionAuthChallengeCancelAuthenticationChallenge, nil);
        return;
    }

    // SPKI SSL Pinning: Kiểm tra SHA-256 Public Key của chứng chỉ máy chủ
    if (self.pinnedPublicKeySha256.length == 64) {
        BOOL pinMatches = [LFCryptoUtils verifyServerTrust:serverTrust expectedSha256:self.pinnedPublicKeySha256];
        if (!pinMatches) {
            NSLog(@"[LicenseFlow] CẢNH BÁO: SSL Pinning không khớp! Có thể đang bị tấn công MITM / Proxy.");
            completionHandler(NSURLSessionAuthChallengeCancelAuthenticationChallenge, nil);
            return;
        }
    }

    completionHandler(NSURLSessionAuthChallengePerformDefaultHandling, nil);
}

@end
