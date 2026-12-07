//
//  HelloGate.m — injection smoke test. Does nothing but log.
//

#import <Foundation/Foundation.h>
#import <UIKit/UIKit.h>

__attribute__((constructor))
static void hellogate_ctor(void) {
    NSLog(@"[HelloGate] loaded");
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(5.0 * NSEC_PER_SEC)),
                   dispatch_get_main_queue(), ^{
        NSLog(@"[HelloGate] alive at +5s");
    });
}
