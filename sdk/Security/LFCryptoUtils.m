//
//  LFCryptoUtils.m
//  LicenseFlow Objective-C / C Client SDK v4.2
//

#import "LFCryptoUtils.h"
#import <CommonCrypto/CommonDigest.h>
#import <CommonCrypto/CommonCryptor.h>

@implementation LFCryptoUtils

+ (NSString *)generateRandomNonce {
    uint8_t bytes[16];
    int err = SecRandomCopyBytes(kSecRandomDefault, sizeof(bytes), bytes);
    if (err != errSecSuccess) {
        return [NSString stringWithFormat:@"%08x%08x", arc4random(), arc4random()];
    }
    NSMutableString *hex = [NSMutableString stringWithCapacity:32];
    for (int i = 0; i < 16; i++) {
        [hex appendFormat:@"%02X", bytes[i]];
    }
    return [hex copy];
}

+ (NSData *)sha256ForData:(NSData *)data {
    unsigned char digest[CC_SHA256_DIGEST_LENGTH];
    CC_SHA256(data.bytes, (CC_LONG)data.length, digest);
    return [NSData dataWithBytes:digest length:CC_SHA256_DIGEST_LENGTH];
}

+ (NSString *)extractCanonicalJsonString:(NSDictionary *)json rawData:(nullable NSData *)rawData {
    // 1. Thử trích xuất tuần tự từ rawData để giữ nguyên thứ tự và format JSON gốc từ server (giống C# KeyAuthClient)
    if (rawData.length > 0) {
        NSString *rawStr = [[NSString alloc] initWithData:rawData encoding:NSUTF8StringEncoding];
        if (rawStr.length > 2 && [rawStr hasPrefix:@"{"] && [rawStr hasSuffix:@"}"]) {
            // Duyệt các thuộc tính cấp 1 của JSON object
            NSMutableArray<NSString *> *pairs = [NSMutableArray array];
            NSUInteger len = rawStr.length;
            NSUInteger i = 1;
            int depth = 1;
            BOOL inString = NO;
            NSUInteger propStart = 1;

            while (i < len - 1) {
                unichar c = [rawStr characterAtIndex:i];
                if (c == '\\' && inString) {
                    i += 2;
                    continue;
                }
                if (c == '"') {
                    inString = !inString;
                } else if (!inString) {
                    if (c == '{' || c == '[') {
                        depth++;
                    } else if (c == '}' || c == ']') {
                        depth--;
                    } else if (c == ',' && depth == 1) {
                        NSString *prop = [[rawStr substringWithRange:NSMakeRange(propStart, i - propStart)] stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]];
                        if (![prop hasPrefix:@"\"signature\""] && ![prop hasPrefix:@"\"nonce\""] && ![prop hasPrefix:@"\"timestamp\""]) {
                            [pairs addObject:prop];
                        }
                        propStart = i + 1;
                    }
                }
                i++;
            }

            if (propStart < len - 1) {
                NSString *prop = [[rawStr substringWithRange:NSMakeRange(propStart, (len - 1) - propStart)] stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]];
                if (![prop hasPrefix:@"\"signature\""] && ![prop hasPrefix:@"\"nonce\""] && ![prop hasPrefix:@"\"timestamp\""]) {
                    [pairs addObject:prop];
                }
            }

            if (pairs.count > 0) {
                return [NSString stringWithFormat:@"{%@}", [pairs componentsJoinedByString:@","]];
            }
        }
    }

    // 2. Fallback: Serialized dictionary loại trừ signature, nonce, timestamp
    NSMutableDictionary *dict = [json mutableCopy];
    [dict removeObjectForKey:@"signature"];
    [dict removeObjectForKey:@"nonce"];
    [dict removeObjectForKey:@"timestamp"];

    NSError *err;
    NSData *data = [NSJSONSerialization dataWithJSONObject:dict options:0 error:&err];
    if (data) {
        return [[NSString alloc] initWithData:data encoding:NSUTF8StringEncoding] ?: @"{}";
    }
    return @"{}";
}

+ (BOOL)verifyCanonicalResponseJson:(NSDictionary *)json
                            rawData:(nullable NSData *)rawData
                          signature:(NSString *)base64Signature
                              nonce:(NSString *)nonce
                          timestamp:(NSNumber *)timestamp
                       publicKeyPem:(NSString *)pemString {
    if (base64Signature.length == 0 || pemString.length == 0) return NO;

    NSString *canonicalJson = [self extractCanonicalJsonString:json rawData:rawData];
    NSString *canonicalMessage = [NSString stringWithFormat:@"%@|%@|%@", nonce, timestamp, canonicalJson];

    BOOL ok = [self verifyRsaSignature:base64Signature forMessage:canonicalMessage publicKeyPem:pemString];
    if (ok) return YES;

    // Fallback: Thử với JSON sort keys (NSJSONWritingSortedKeys)
    NSMutableDictionary *dict = [json mutableCopy];
    [dict removeObjectForKey:@"signature"];
    [dict removeObjectForKey:@"nonce"];
    [dict removeObjectForKey:@"timestamp"];

    NSData *sortedData = [NSJSONSerialization dataWithJSONObject:dict options:1024 /* NSJSONWritingSortedKeys */ error:nil];
    if (sortedData) {
        NSString *sortedJson = [[NSString alloc] initWithData:sortedData encoding:NSUTF8StringEncoding];
        NSString *sortedMsg = [NSString stringWithFormat:@"%@|%@|%@", nonce, timestamp, sortedJson];
        if ([self verifyRsaSignature:base64Signature forMessage:sortedMsg publicKeyPem:pemString]) {
            return YES;
        }
    }

    return NO;
}

+ (BOOL)verifyRsaSignature:(NSString *)base64Signature
                forMessage:(NSString *)message
              publicKeyPem:(NSString *)pemString {
    if (base64Signature.length == 0 || message.length == 0 || pemString.length == 0) {
        return NO;
    }

    NSData *signatureData = [[NSData alloc] initWithBase64EncodedString:base64Signature options:NSDataBase64DecodingIgnoreUnknownCharacters];
    if (!signatureData || signatureData.length == 0) return NO;

    NSData *messageData = [message dataUsingEncoding:NSUTF8StringEncoding];
    if (!messageData) return NO;

    SecKeyRef publicKey = [self createSecKeyFromPem:pemString];
    if (!publicKey) return NO;

    CFErrorRef error = NULL;
    BOOL valid = SecKeyVerifySignature(publicKey,
                                       kSecKeyAlgorithmRSASignatureMessagePKCS1v15SHA256,
                                       (__bridge CFDataRef)messageData,
                                       (__bridge CFDataRef)signatureData,
                                       &error);

    if (error) {
        CFRelease(error);
        error = NULL;
        NSData *digest = [self sha256ForData:messageData];
        valid = SecKeyVerifySignature(publicKey,
                                      kSecKeyAlgorithmRSASignatureDigestPKCS1v15SHA256,
                                      (__bridge CFDataRef)digest,
                                      (__bridge CFDataRef)signatureData,
                                      &error);
        if (error) CFRelease(error);
    }

    CFRelease(publicKey);
    return valid;
}

+ (SecKeyRef)createSecKeyFromPem:(NSString *)pemString {
    NSString *stripped = pemString;
    stripped = [stripped stringByReplacingOccurrencesOfString:@"-----BEGIN PUBLIC KEY-----" withString:@""];
    stripped = [stripped stringByReplacingOccurrencesOfString:@"-----END PUBLIC KEY-----" withString:@""];
    stripped = [stripped stringByReplacingOccurrencesOfString:@"-----BEGIN RSA PUBLIC KEY-----" withString:@""];
    stripped = [stripped stringByReplacingOccurrencesOfString:@"-----END RSA PUBLIC KEY-----" withString:@""];
    stripped = [stripped stringByReplacingOccurrencesOfString:@"\r" withString:@""];
    stripped = [stripped stringByReplacingOccurrencesOfString:@"\n" withString:@""];
    stripped = [stripped stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]];

    NSData *keyData = [[NSData alloc] initWithBase64EncodedString:stripped options:NSDataBase64DecodingIgnoreUnknownCharacters];
    if (!keyData || keyData.length == 0) return NULL;

    NSDictionary *attributes = @{
        (__bridge id)kSecAttrKeyType: (__bridge id)kSecAttrKeyTypeRSA,
        (__bridge id)kSecAttrKeyClass: (__bridge id)kSecAttrKeyClassPublic,
        (__bridge id)kSecAttrKeySizeInBits: @(2048)
    };

    CFErrorRef error = NULL;
    SecKeyRef key = SecKeyCreateWithData((__bridge CFDataRef)keyData, (__bridge CFDictionaryRef)attributes, &error);
    if (error) {
        CFRelease(error);
    }
    return key;
}

+ (BOOL)verifyServerTrust:(SecTrustRef)serverTrust expectedSha256:(NSString *)expectedHex {
    if (!serverTrust || expectedHex.length != 64) return NO;

    SecCertificateRef cert = SecTrustGetCertificateAtIndex(serverTrust, 0);
    if (!cert) return NO;

    CFDataRef certData = SecCertificateCopyData(cert);
    if (!certData) return NO;

    NSData *nsCertData = (__bridge_transfer NSData *)certData;
    NSData *hash = [self sha256ForData:nsCertData];

    NSMutableString *hex = [NSMutableString stringWithCapacity:64];
    const unsigned char *bytes = (const unsigned char *)hash.bytes;
    for (NSUInteger i = 0; i < hash.length; i++) {
        [hex appendFormat:@"%02X", bytes[i]];
    }

    return [hex localizedCaseInsensitiveCompare:expectedHex] == NSOrderedSame;
}

@end
