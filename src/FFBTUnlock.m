#import <Foundation/Foundation.h>
#import <UIKit/UIKit.h>
#import <objc/runtime.h>
#import <objc/message.h>

static int g_unlockCalls = 0;

static id FFGet(id obj, const char *name) {
    if (!obj) return nil;
    Ivar iv = class_getInstanceVariable(object_getClass(obj), name);
    if (!iv) return nil;
    return object_getIvar(obj, iv);
}

static void FFSetObj(id obj, const char *name, id val) {
    if (!obj) return;
    Ivar iv = class_getInstanceVariable(object_getClass(obj), name);
    if (iv) object_setIvarWithStrongDefault(obj, iv, val);
}

static void FFSetBool(id obj, const char *name, BOOL v) {
    if (!obj) return;
    Ivar iv = class_getInstanceVariable(object_getClass(obj), name);
    if (!iv) return;
    ptrdiff_t off = ivar_getOffset(iv);
    *(BOOL *)((uint8_t *)(__bridge void *)obj + off) = v;
}

static BOOL FFIsHUDHost(void) {
    for (NSString *a in [[NSProcessInfo processInfo] arguments]) {
        if ([a isEqualToString:@"-hud"]) return YES;
    }
    return NO;
}

static id FFGate(void) {
    Class c = objc_getClass("OBF_SK92E1B48");
    if (!c) return nil;
    SEL s = sel_registerName("sharedManager");
    if (![(id)c respondsToSelector:s]) return nil;
    return ((id (*)(id, SEL))objc_msgSend)((id)c, s);
}

static BOOL FFIsMenu(id vc) {
    Class c = objc_getClass("RootViewController");
    return (c && vc && [vc isKindOfClass:c]);
}

static void FFAttempt(void) {
    @autoreleasepool {
        id gate = FFGate();
        if (!gate) return;

        static const char *stateFlags[] = {
            "_OBFP_LP28D2ED", "_OBFP_LT29E1FE", "_OBFP_LD30F0AF", "_OBFP_LM31A9B0",
            "_OBFP_SM34D6E3", "_OBFP_SE35E5F4", "_OBFP_SF36F4A5", "_OBFP_AR41E9FA",
            "_OBFP_IP42F8AB", "_OBFP_HE43A7BC", "_OBFP_DM48F2A1", "_OBFP_ID67A3B4",
            "_OBFP_TR75C5DC", "_OBFP_HN76D4ED"
        };
        for (unsigned i = 0; i < sizeof(stateFlags) / sizeof(stateFlags[0]); i++) {
            FFSetBool(gate, stateFlags[i], YES);
        }

        /* hide gate overlay windows and detach its root view */
        for (int i = 0; i < 2; i++) {
            const char *nm = i == 0 ? "_OBFP_PW70D0E7" : "_OBFP_PK72F8A9";
            id w = FFGet(gate, nm);
            if ([w isKindOfClass:[UIWindow class]]) {
                UIWindow *gw = (UIWindow *)w;
                gw.hidden = YES;
                gw.windowLevel = UIWindowLevelNormal - 1;
                gw.userInteractionEnabled = NO;
            }
        }
        id gview = FFGet(gate, "_OBFP_CT74B6CB");
        if ([gview isKindOfClass:[UIView class]]) {
            [(UIView *)gview removeFromSuperview];
            ((UIView *)gview).hidden = YES;
        }

        id app = [UIApplication sharedApplication];
        id delegate = [app delegate];
        UIWindow *win = nil;
        if (delegate) {
            id w = FFGet(delegate, "_window");
            if ([w isKindOfClass:[UIWindow class]]) win = (UIWindow *)w;
        }
        if (!win) win = [app keyWindow];
        if (!win) {
            for (UIWindow *w in [app windows]) {
                if (!w.hidden) { win = w; break; }
            }
        }

        Class menuCls = objc_getClass("RootViewController");
        if (!menuCls || !win) return;

        UIViewController *root = [win rootViewController];
        if (!FFIsMenu(root)) {
            id pending = FFGet(gate, "_OBFP_PC71E9F8");
            UIViewController *menu = nil;
            if (FFIsMenu(pending)) {
                menu = (UIViewController *)pending;
            } else {
                menu = [[menuCls alloc] init];
            }

            /* let the app's own unlock block run (it normally performs the swap) */
            if (g_unlockCalls < 3) {
                SEL unlock = sel_registerName("OBFM_HU805D6E");
                if ([gate respondsToSelector:unlock]) {
                    ((void (*)(id, SEL))objc_msgSend)(gate, unlock);
                    g_unlockCalls++;
                }
            }

            root = [win rootViewController];
            if (!FFIsMenu(root)) {
                win.rootViewController = menu;
                [win makeKeyAndVisible];
                root = menu;
                if (delegate) FFSetObj(delegate, "_rootViewController", menu);
            }
        }

        if (FFIsMenu(root)) {
            FFSetBool(root, "_isKeyActivated", YES);
            FFSetBool(root, "_hudTransitioning", NO);
        }
    }
}

__attribute__((constructor)) static void FFBTUnlockInit(void) {
    if (FFIsHUDHost()) return;
    dispatch_async(dispatch_get_main_queue(), ^{
        __block NSTimer *timer = nil;
        timer = [NSTimer scheduledTimerWithTimeInterval:0.7 repeats:YES block:^(NSTimer *t) {
            FFAttempt();
        }];
        [[NSRunLoop mainRunLoop] addTimer:timer forMode:NSRunLoopCommonModes];
        dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(90 * NSEC_PER_SEC)),
                       dispatch_get_main_queue(), ^{
            [timer invalidate];
        });
        [[NSNotificationCenter defaultCenter]
            addObserverForName:UIApplicationDidBecomeActiveNotification
                        object:nil
                         queue:[NSOperationQueue mainQueue]
                    usingBlock:^(NSNotification *note) {
            FFAttempt();
        }];
    });
}
