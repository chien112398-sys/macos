//
//  LFApiResult.m
//  LicenseFlow Objective-C / C Client SDK v4.2
//

#import "LFApiResult.h"

@implementation LFApiResult

+ (instancetype)successWithMessage:(NSString *)message {
    LFApiResult *res = [[self alloc] init];
    res.success = YES;
    res.valid = YES;
    res.message = message;
    return res;
}

+ (instancetype)failedWithMessage:(NSString *)message {
    return [self failedWithMessage:message code:nil];
}

+ (instancetype)failedWithMessage:(NSString *)message code:(nullable NSString *)code {
    LFApiResult *res = [[self alloc] init];
    res.success = NO;
    res.valid = NO;
    res.message = message;
    res.code = code;
    return res;
}

- (NSString *)description {
    return [NSString stringWithFormat:@"<LFApiResult success=%d valid=%d code='%@' msg='%@' key='%@' expires='%@' sigOk=%d>",
            self.success, self.valid, self.code ?: @"", self.message, self.licenseKey ?: @"", self.expiresAt ?: @"", self.isSignatureVerified];
}

@end
