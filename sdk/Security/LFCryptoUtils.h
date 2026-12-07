//
//  LFCryptoUtils.h
//  LicenseFlow Objective-C / C Client SDK v4.2
//

#import <Foundation/Foundation.h>
#import <Security/Security.h>

NS_ASSUME_NONNULL_BEGIN

@interface LFCryptoUtils : NSObject

/// Tạo chuỗi ngẫu nhiên cryptographically secure 16-byte hex dùng cho Nonce
+ (NSString *)generateRandomNonce;

/// Tính mã băm SHA-256 của NSData
+ (NSData *)sha256ForData:(NSData *)data;

/// Đối soát chữ ký RSA-2048 canonical format: nonce|timestamp|<canonical_json>
+ (BOOL)verifyCanonicalResponseJson:(NSDictionary *)json
                            rawData:(nullable NSData *)rawData
                          signature:(NSString *)base64Signature
                              nonce:(NSString *)nonce
                          timestamp:(NSNumber *)timestamp
                       publicKeyPem:(NSString *)pemString;

/// Xác thực chữ ký số RSA-2048 (PKCS#1 v1.5 / SHA256) trên chuỗi thông điệp
+ (BOOL)verifyRsaSignature:(NSString *)base64Signature
                forMessage:(NSString *)message
              publicKeyPem:(NSString *)pemString;

/// Kiểm tra SSL Public Key SHA-256 Pin
+ (BOOL)verifyServerTrust:(SecTrustRef)serverTrust expectedSha256:(NSString *)expectedHex;

/// Tạo chuỗi JSON canonical loại trừ signature, nonce, timestamp
+ (NSString *)extractCanonicalJsonString:(NSDictionary *)json rawData:(nullable NSData *)rawData;

@end

NS_ASSUME_NONNULL_END
