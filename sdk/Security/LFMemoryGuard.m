//
//  LFMemoryGuard.m
//  LicenseFlow Objective-C / C Client SDK v4.2
//

#import "LFMemoryGuard.h"
#import <string.h>
#import <stdlib.h>

@interface LFMemoryGuard () {
    uint8_t *_maskedBytes;
    size_t _byteLength;
    uint8_t _xorKey;
}
@end

@implementation LFMemoryGuard

- (instancetype)init {
    self = [super init];
    if (self) {
        _maskedBytes = NULL;
        _byteLength = 0;
        _xorKey = (uint8_t)(arc4random_uniform(254) + 1);
    }
    return self;
}

- (void)storeSessionToken:(NSString *)token {
    [self wipe];
    if (token.length == 0) return;

    NSData *data = [token dataUsingEncoding:NSUTF8StringEncoding];
    _byteLength = data.length;
    _xorKey = (uint8_t)(arc4random_uniform(254) + 1);
    _maskedBytes = (uint8_t *)malloc(_byteLength);

    const uint8_t *raw = (const uint8_t *)data.bytes;
    for (size_t i = 0; i < _byteLength; i++) {
        _maskedBytes[i] = raw[i] ^ _xorKey;
    }
}

- (nullable NSString *)retrieveSessionToken {
    if (!_maskedBytes || _byteLength == 0) return nil;

    uint8_t *temp = (uint8_t *)malloc(_byteLength);
    for (size_t i = 0; i < _byteLength; i++) {
        temp[i] = _maskedBytes[i] ^ _xorKey;
    }

    NSString *str = [[NSString alloc] initWithBytes:temp length:_byteLength encoding:NSUTF8StringEncoding];

#if defined(__STDC_LIB_EXT1__) || defined(__APPLE__)
    memset_s(temp, _byteLength, 0, _byteLength);
#else
    volatile uint8_t *p = temp;
    for (size_t i = 0; i < _byteLength; i++) p[i] = 0;
#endif
    free(temp);

    return str;
}

- (BOOL)hasValidSession {
    return _maskedBytes != NULL && _byteLength > 0;
}

- (void)wipe {
    if (_maskedBytes && _byteLength > 0) {
#if defined(__STDC_LIB_EXT1__) || defined(__APPLE__)
        memset_s(_maskedBytes, _byteLength, 0, _byteLength);
#else
        volatile uint8_t *p = _maskedBytes;
        for (size_t i = 0; i < _byteLength; i++) p[i] = 0;
#endif
        free(_maskedBytes);
        _maskedBytes = NULL;
    }
    _byteLength = 0;
    _xorKey = 0;
}

- (void)dealloc {
    [self wipe];
}

@end
