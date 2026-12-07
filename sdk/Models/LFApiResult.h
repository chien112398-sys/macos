//
//  LFApiResult.h
//  LicenseFlow Objective-C / C Client SDK v4.2
//

#import <Foundation/Foundation.h>

NS_ASSUME_NONNULL_BEGIN

@interface LFApiResult : NSObject

@property (nonatomic, assign) BOOL success;
@property (nonatomic, assign) BOOL valid;
@property (nonatomic, copy) NSString *message;
@property (nonatomic, copy, nullable) NSString *code;
@property (nonatomic, copy, nullable) NSString *licenseKey;
@property (nonatomic, copy, nullable) NSString *status;
@property (nonatomic, copy, nullable) NSString *expiresAt;
@property (nonatomic, copy, nullable) NSString *firstActivatedAt;
@property (nonatomic, assign) NSInteger durationSeconds;
@property (nonatomic, assign) NSInteger maxDevices;
@property (nonatomic, assign) NSInteger devicesUsed;
@property (nonatomic, copy, nullable) NSString *sessionToken;
@property (nonatomic, assign) BOOL updateAvailable;
@property (nonatomic, copy, nullable) NSString *latestVersion;
@property (nonatomic, assign) BOOL isSignatureVerified;
@property (nonatomic, strong, nullable) NSDictionary *rawData;

+ (instancetype)successWithMessage:(NSString *)message;
+ (instancetype)failedWithMessage:(NSString *)message;
+ (instancetype)failedWithMessage:(NSString *)message code:(nullable NSString *)code;

@end

NS_ASSUME_NONNULL_END
