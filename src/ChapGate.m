//
//  ChapGate.m — LicenseFlow gate for kgvn (Chap To Pro), v2 defensive boot.
//

#import <Foundation/Foundation.h>
#import <UIKit/UIKit.h>
#import <objc/runtime.h>
#include <stdarg.h>
#import "LicenseFlowClient.h"

static NSString *const kSavedKey = @"chapgate.license.key";

static const char *kServerUrl = "https://authbo.click";
static const char *kAppId     = "lefida";
static const char *kVersion   = "1.0.0";
static const char *kPublicKeyPem =
"-----BEGIN PUBLIC KEY-----\n"
"MIIBIjANBgkqhkiG9w0BAQEFAAOCAQ8AMIIBCgKCAQEA4NLHduXvxY+3t3ONN9YF\n"
"ls6fgRJlI01Os1Ugw7kRvi31r0qzwxEc0yImnOqX1GYo6EtoSlTwkBgwhgOdQAUP\n"
"GLs35+lT+PWr3FblMhvOPQfJzO7ZSQb6d7zMXSjJn2k0rZEafWELfvbhtg6jQvXf\n"
"C8kvTNzqoU/fZkOCyb4e9yN4wCc0POnHRDPmvxeUU1jF/5Rj6swboxc2s2JcQ6R3\n"
"aG9TJLIz3C4brpUCUJNbKnkZI/QQFf5sMsiLKtlTV2zL+IHkOUMY8Q2431vsRYyT\n"
"i9HeFGPOkPgeSXYBFxVkHvbCnTpALRfiivEK2q2IcWXJA7514/qOwoWADr8Rw9WG\n"
"PQIDAQAB\n"
"-----END PUBLIC KEY-----\n";

@interface ChapGateController : NSObject <UITextFieldDelegate>
@property (nonatomic, strong) UIWindow *window;
@property (nonatomic, strong) UITextField *keyField;
@property (nonatomic, strong) UIButton *checkButton;
@property (nonatomic, strong) UILabel *statusLabel;
@property (nonatomic, strong) LicenseFlowClient *client;
@property (nonatomic, strong) NSTimer *heartbeatTimer;
@property (nonatomic, assign) BOOL busy;
@property (nonatomic, assign) BOOL started;
- (void)start;
@end

@implementation ChapGateController

+ (instancetype)shared {
    static ChapGateController *shared = nil;
    static dispatch_once_t once;
    dispatch_once(&once, ^{ shared = [[ChapGateController alloc] init]; });
    return shared;
}

- (instancetype)init {
    self = [super init];
    if (self) {
        @try {
            _client = [[LicenseFlowClient alloc]
                initWithServerUrl:[NSString stringWithUTF8String:kServerUrl]
                            appId:[NSString stringWithUTF8String:kAppId]
                          version:[NSString stringWithUTF8String:kVersion]
                     publicKeyPem:[NSString stringWithUTF8String:kPublicKeyPem]
            pinnedPublicKeySha256:nil];
            _client.enforceSignature = YES;
        } @catch (NSException *e) {
            NSLog(@"[ChapGate] client init failed: %@", e);
        }
    }
    return self;
}

#pragma mark - Entry

- (void)start {
    if (self.started) return;
    self.started = YES;
    NSLog(@"[ChapGate] start v2");

    @try {
        NSString *saved = [[NSUserDefaults standardUserDefaults] stringForKey:kSavedKey];
        [self showUI];
        if (saved.length > 0) {
            self.keyField.text = saved;
            [self setStatus:@"Đang xác thực bản quyền..." color:[UIColor lightGrayColor]];
            [self activateWithKey:saved fromButton:NO];
        } else {
            [self setStatus:@"Nhập key để kích hoạt." color:[UIColor lightGrayColor]];
        }
    } @catch (NSException *e) {
        NSLog(@"[ChapGate] start failed: %@", e);
        self.started = NO;
    }
}

- (UIWindow *)buildWindow {
    UIWindow *win = nil;
    if (@available(iOS 13.0, *)) {
        for (UIScene *scene in [UIApplication sharedApplication].connectedScenes) {
            if ([scene isKindOfClass:[UIWindowScene class]]) {
                win = [[UIWindow alloc] initWithWindowScene:(UIWindowScene *)scene];
                break;
            }
        }
    }
    if (!win) {
        win = [[UIWindow alloc] initWithFrame:[UIScreen mainScreen].bounds];
    }
    win.windowLevel = UIWindowLevelAlert + 1;
    return win;
}

- (void)showUI {
    if (self.window) {
        [self.window makeKeyAndVisible];
        return;
    }

    UIWindow *win = [self buildWindow];
    win.backgroundColor = [UIColor colorWithWhite:0.06 alpha:1.0];

    UIViewController *vc = [[UIViewController alloc] init];
    win.rootViewController = vc;

    UIView *card = [[UIView alloc] init];
    card.translatesAutoresizingMaskIntoConstraints = NO;
    card.backgroundColor = [UIColor colorWithWhite:0.12 alpha:1.0];
    card.layer.cornerRadius = 16;
    [vc.view addSubview:card];

    UILabel *title = [[UILabel alloc] init];
    title.translatesAutoresizingMaskIntoConstraints = NO;
    title.text = @"KÍCH HOẠT BẢN QUYỀN";
    title.font = [UIFont boldSystemFontOfSize:18];
    title.textColor = [UIColor whiteColor];
    title.textAlignment = NSTextAlignmentCenter;
    [card addSubview:title];

    UILabel *subtitle = [[UILabel alloc] init];
    subtitle.translatesAutoresizingMaskIntoConstraints = NO;
    subtitle.text = @"Chap To Pro";
    subtitle.font = [UIFont systemFontOfSize:13];
    subtitle.textColor = [UIColor colorWithWhite:0.7 alpha:1.0];
    subtitle.textAlignment = NSTextAlignmentCenter;
    [card addSubview:subtitle];

    UITextField *field = [[UITextField alloc] init];
    field.translatesAutoresizingMaskIntoConstraints = NO;
    field.attributedPlaceholder = [[NSAttributedString alloc]
        initWithString:@"License key"
                attributes:@{NSForegroundColorAttributeName:[UIColor colorWithWhite:0.55 alpha:1.0]}];
    field.textColor = [UIColor whiteColor];
    field.backgroundColor = [UIColor colorWithWhite:0.2 alpha:1.0];
    field.layer.cornerRadius = 10;
    field.autocorrectionType = UITextAutocorrectionTypeNo;
    field.autocapitalizationType = UITextAutocapitalizationTypeNone;
    field.returnKeyType = UIReturnKeyGo;
    UIView *pad = [[UIView alloc] initWithFrame:CGRectMake(0, 0, 12, 44)];
    field.leftView = pad;
    field.leftViewMode = UITextFieldViewModeAlways;
    field.delegate = self;
    [card addSubview:field];

    UIButton *btn = [UIButton buttonWithType:UIButtonTypeSystem];
    btn.translatesAutoresizingMaskIntoConstraints = NO;
    [btn setTitle:@"Kích hoạt" forState:UIControlStateNormal];
    [btn setTitleColor:[UIColor whiteColor] forState:UIControlStateNormal];
    btn.titleLabel.font = [UIFont boldSystemFontOfSize:16];
    btn.backgroundColor = [UIColor colorWithRed:0.16 green:0.55 blue:0.9 alpha:1.0];
    btn.layer.cornerRadius = 10;
    [btn addTarget:self action:@selector(onCheck) forControlEvents:UIControlEventTouchUpInside];
    [card addSubview:btn];

    UILabel *status = [[UILabel alloc] init];
    status.translatesAutoresizingMaskIntoConstraints = NO;
    status.font = [UIFont systemFontOfSize:13];
    status.textColor = [UIColor lightGrayColor];
    status.textAlignment = NSTextAlignmentCenter;
    status.numberOfLines = 0;
    [card addSubview:status];

    UILabel *device = [[UILabel alloc] init];
    device.translatesAutoresizingMaskIntoConstraints = NO;
    device.text = [NSString stringWithFormat:@"Device ID: %@", self.client.deviceId ?: @"?"];
    device.font = [UIFont systemFontOfSize:10];
    device.textColor = [UIColor colorWithWhite:0.45 alpha:1.0];
    device.textAlignment = NSTextAlignmentCenter;
    device.numberOfLines = 2;
    [card addSubview:device];

    [NSLayoutConstraint activateConstraints:@[
        [card.centerXAnchor constraintEqualToAnchor:vc.view.centerXAnchor],
        [card.centerYAnchor constraintEqualToAnchor:vc.view.centerYAnchor],
        [card.leadingAnchor constraintEqualToAnchor:vc.view.leadingAnchor constant:24],
        [card.trailingAnchor constraintEqualToAnchor:vc.view.trailingAnchor constant:-24],

        [title.topAnchor constraintEqualToAnchor:card.topAnchor constant:22],
        [title.leadingAnchor constraintEqualToAnchor:card.leadingAnchor constant:16],
        [title.trailingAnchor constraintEqualToAnchor:card.trailingAnchor constant:-16],

        [subtitle.topAnchor constraintEqualToAnchor:title.bottomAnchor constant:4],
        [subtitle.leadingAnchor constraintEqualToAnchor:title.leadingAnchor],
        [subtitle.trailingAnchor constraintEqualToAnchor:title.trailingAnchor],

        [field.topAnchor constraintEqualToAnchor:subtitle.bottomAnchor constant:18],
        [field.leadingAnchor constraintEqualToAnchor:card.leadingAnchor constant:16],
        [field.trailingAnchor constraintEqualToAnchor:card.trailingAnchor constant:-16],
        [field.heightAnchor constraintEqualToConstant:44],

        [btn.topAnchor constraintEqualToAnchor:field.bottomAnchor constant:12],
        [btn.leadingAnchor constraintEqualToAnchor:field.leadingAnchor],
        [btn.trailingAnchor constraintEqualToAnchor:field.trailingAnchor],
        [btn.heightAnchor constraintEqualToConstant:44],

        [status.topAnchor constraintEqualToAnchor:btn.bottomAnchor constant:12],
        [status.leadingAnchor constraintEqualToAnchor:field.leadingAnchor],
        [status.trailingAnchor constraintEqualToAnchor:field.trailingAnchor],

        [device.topAnchor constraintEqualToAnchor:status.bottomAnchor constant:12],
        [device.leadingAnchor constraintEqualToAnchor:field.leadingAnchor],
        [device.trailingAnchor constraintEqualToAnchor:field.trailingAnchor],
        [device.bottomAnchor constraintEqualToAnchor:card.bottomAnchor constant:-16],
    ]];

    self.window = win;
    self.keyField = field;
    self.checkButton = btn;
    self.statusLabel = status;
    [win makeKeyAndVisible];
}

- (void)setStatus:(NSString *)text color:(UIColor *)color {
    self.statusLabel.text = text;
    self.statusLabel.textColor = color;
}

- (BOOL)textFieldShouldReturn:(UITextField *)textField {
    [self onCheck];
    return YES;
}

#pragma mark - Flow

- (void)onCheck {
    if (self.busy) return;
    NSString *key = [self.keyField.text
        stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]];
    if (key.length == 0) {
        [self setStatus:@"Key không được để trống." color:[UIColor orangeColor]];
        return;
    }
    [self.keyField resignFirstResponder];
    [self activateWithKey:key fromButton:YES];
}

- (void)activateWithKey:(NSString *)key fromButton:(BOOL)fromButton {
    if (!self.client) {
        [self setStatus:@"Lỗi khởi tạo client." color:[UIColor redColor]];
        return;
    }
    self.busy = YES;
    self.checkButton.enabled = NO;
    [self setStatus:@"Đang kết nối máy chủ..." color:[UIColor lightGrayColor]];

    __weak typeof(self) weakSelf = self;
    [self.client initSessionWithCompletion:^(LFApiResult *result) {
        __strong typeof(weakSelf) strongSelf = weakSelf;
        if (!strongSelf) return;
        NSLog(@"[ChapGate] init: %@ (sig=%d)", result.message, result.isSignatureVerified);
        if (!result.success) {
            [strongSelf finishActivate:NO message:result.message fromButton:fromButton];
            return;
        }
        [strongSelf.client activateWithKey:key completion:^(LFApiResult *act) {
            NSLog(@"[ChapGate] activate: %@ (sig=%d)", act.message, act.isSignatureVerified);
            if (!act.success) {
                [strongSelf finishActivate:NO message:act.message fromButton:fromButton];
                return;
            }
            [strongSelf.client checkWithCompletion:^(LFApiResult *chk) {
                NSLog(@"[ChapGate] check: %@", chk.message);
                if (!chk.success) {
                    [strongSelf finishActivate:NO message:chk.message fromButton:fromButton];
                    return;
                }
                [[NSUserDefaults standardUserDefaults] setObject:key forKey:kSavedKey];
                [[NSUserDefaults standardUserDefaults] synchronize];
                NSString *msg = act.expiresAt.length
                    ? [NSString stringWithFormat:@"Hợp lệ · HSD: %@", act.expiresAt]
                    : @"Hợp lệ";
                [strongSelf finishActivate:YES message:msg fromButton:fromButton];
            }];
        }];
    }];
}

- (void)finishActivate:(BOOL)ok message:(NSString *)message fromButton:(BOOL)fromButton {
    self.busy = NO;
    self.checkButton.enabled = YES;

    if (!ok) {
        [self setStatus:message.length ? message : @"Kích hoạt thất bại." color:[UIColor redColor]];
        return;
    }

    [self setStatus:message color:[UIColor greenColor]];
    [self startHeartbeat];

    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.6 * NSEC_PER_SEC)),
                   dispatch_get_main_queue(), ^{
        [self.window setHidden:YES];
        self.window = nil;
        dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(1.5 * NSEC_PER_SEC)),
                       dispatch_get_main_queue(), ^{
            cg_open_menu_then_report(1);
        });
    });
}

#pragma mark - Mod menu

static void cg_log(NSString *fmt, ...) {
    va_list ap;
    va_start(ap, fmt);
    NSString *msg = [[NSString alloc] initWithFormat:fmt arguments:ap];
    va_end(ap);
    NSLog(@"[ChapGate] %@", msg);
    @try {
        NSString *dir = [NSSearchPathForDirectoriesInDomains(NSDocumentDirectory, NSUserDomainMask, YES) firstObject];
        NSString *file = [dir stringByAppendingPathComponent:@"chapgate.log"];
        NSString *line = [NSString stringWithFormat:@"%@ %@\n", [NSDate date], msg];
        NSData *data = [line dataUsingEncoding:NSUTF8StringEncoding];
        if ([[NSFileManager defaultManager] fileExistsAtPath:file]) {
            NSFileHandle *fh = [NSFileHandle fileHandleForWritingAtPath:file];
            [fh seekToEndOfFile];
            [fh writeData:data];
            [fh closeFile];
        } else {
            [data writeToFile:file atomically:YES];
        }
    } @catch (__unused NSException *e) {}
}

static NSArray<UIWindow *> *cg_all_windows(void) {
    NSMutableArray *out = [NSMutableArray array];
    if (@available(iOS 13.0, *)) {
        for (UIScene *scene in [UIApplication sharedApplication].connectedScenes) {
            if (![scene isKindOfClass:[UIWindowScene class]]) continue;
            for (UIWindow *w in ((UIWindowScene *)scene).windows) {
                if (w.rootViewController) [out addObject:w];
            }
        }
    }
    UIWindow *legacy = [UIApplication sharedApplication].keyWindow;
    if (legacy && ![out containsObject:legacy]) [out insertObject:legacy atIndex:0];
    return out;
}

static UIViewController *cg_top_from(UIWindow *win) {
    UIViewController *vc = win.rootViewController;
    while (vc.presentedViewController) vc = vc.presentedViewController;
    return vc;
}

static BOOL cg_menu_presented(void) {
    for (UIWindow *w in cg_all_windows()) {
        UIViewController *vc = w.rootViewController;
        while (vc) {
            if ([NSStringFromClass([vc class]) containsString:@"CustomMenu"]) return YES;
            vc = vc.presentedViewController;
        }
    }
    return NO;
}

static Class cg_find_menu_class(void) {
    Class c = NSClassFromString(@"CustomMenuController");
    if (c) return c;
    int count = objc_getClassList(NULL, 0);
    if (count <= 0) return Nil;
    Class *list = (Class *)malloc(sizeof(Class) * count);
    count = objc_getClassList(list, count);
    Class found = Nil;
    for (int i = 0; i < count; i++) {
        const char *name = class_getName(list[i]);
        if (name && strstr(name, "CustomMenu")) { found = list[i]; break; }
    }
    free(list);
    return found;
}

// Fabricate a gesture whose -state returns Began(1) so the vendor hook proceeds.
static id cg_fake_gesture(void) {
    static Class fake = Nil;
    if (!fake) {
        fake = objc_allocateClassPair([NSObject class], "CGFakeGesture", 0);
        if (fake) {
            class_addMethod(fake, NSSelectorFromString(@"state"),
                imp_implementationWithBlock(^NSInteger(id _self) { return 1; }), "q@:");
            objc_registerClassPair(fake);
        }
    }
    return fake ? [[fake alloc] init] : nil;
}

static BOOL cg_try_open_menu(void) {
    NSArray<UIWindow *> *wins = cg_all_windows();
    if (wins.count == 0) { cg_log(@"open: no windows"); return NO; }
    if (cg_menu_presented()) { cg_log(@"open: already presented"); return YES; }

    for (UIWindow *win in wins) {
        SEL hook = NSSelectorFromString(@"handleCustomMenuGesture:");
        if (![win respondsToSelector:hook]) continue;
        id g = cg_fake_gesture();
        if (!g) continue;
        @try {
            NSMethodSignature *sig = [win methodSignatureForSelector:hook];
            NSInvocation *inv = [NSInvocation invocationWithMethodSignature:sig];
            [inv setTarget:win];
            [inv setSelector:hook];
            [inv setArgument:&g atIndex:2];
            [inv invoke];
            cg_log(@"open: invoked vendor hook on %@", NSStringFromClass([win class]));
        } @catch (NSException *e) {
            cg_log(@"open: hook threw %@", e);
        }
    }
    if (cg_menu_presented()) return YES;

    Class cls = cg_find_menu_class();
    if (!cls) { cg_log(@"open: CustomMenuController class NOT found"); return NO; }
    UIWindow *win = wins.firstObject;
    UIViewController *top = cg_top_from(win);
    if (!top) { cg_log(@"open: top VC nil on %@", NSStringFromClass([win class])); return NO; }
    @try {
        id menu = [[cls alloc] init];
        [menu setValue:@(5) forKey:@"modalPresentationStyle"];
        [menu setValue:@(2) forKey:@"modalTransitionStyle"];
        SEL setDismiss = NSSelectorFromString(@"setDismissHandler:");
        IMP setImp = [menu methodForSelector:setDismiss];
        if (setImp) {
            void (^noop)(void) = ^{};
            ((void (*)(id, SEL, id))setImp)(menu, setDismiss, noop);
        }
        [top presentViewController:menu animated:NO completion:nil];
        cg_log(@"open: presented %@ from %@(%@)", NSStringFromClass(cls),
               NSStringFromClass([top class]), NSStringFromClass([win class]));
    } @catch (NSException *e) {
        cg_log(@"open: present threw %@", e);
        return NO;
    }
    return cg_menu_presented();
}

static void cg_open_menu_then_report(int attempt) {
    if (cg_menu_presented()) { cg_log(@"menu visible (attempt %d)", attempt); return; }
    if (cg_try_open_menu()) return;
    if (attempt < 15) {
        dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(2.0 * NSEC_PER_SEC)),
                       dispatch_get_main_queue(), ^{
            cg_open_menu_then_report(attempt + 1);
        });
        return;
    }
    cg_log(@"menu failed after retries");
    NSString *info = [NSString stringWithFormat:
        @"Menu không mở được.\n\nClass: %@\nWindows: %lu\nHook: %@",
        cg_find_menu_class() ? @"found" : @"missing",
        (unsigned long)cg_all_windows().count,
        [cg_all_windows().firstObject respondsToSelector:NSSelectorFromString(@"handleCustomMenuGesture:")] ? @"yes" : @"no"];
    UIWindow *alertWin = [[UIWindow alloc] initWithFrame:[UIScreen mainScreen].bounds];
    alertWin.windowLevel = UIWindowLevelAlert + 2;
    UIViewController *root = [[UIViewController alloc] init];
    alertWin.rootViewController = root;
    [alertWin makeKeyAndVisible];
    UIAlertController *ac = [UIAlertController alertControllerWithTitle:@"ChapGate" message:info preferredStyle:UIAlertControllerStyleAlert];
    [ac addAction:[UIAlertAction actionWithTitle:@"OK" style:UIAlertActionStyleDefault handler:nil]];
    [root presentViewController:ac animated:YES completion:nil];
}

#pragma mark - Heartbeat

- (void)startHeartbeat {
    [self.heartbeatTimer invalidate];
    self.heartbeatTimer = [NSTimer scheduledTimerWithTimeInterval:30.0
                                                           target:self
                                                         selector:@selector(onHeartbeat)
                                                         userInfo:nil
                                                          repeats:YES];
}

- (void)onHeartbeat {
    if (!self.client.isLoggedIn) return;
    __weak typeof(self) weakSelf = self;
    [self.client heartbeatWithCompletion:^(LFApiResult *result) {
        __strong typeof(weakSelf) strongSelf = weakSelf;
        if (!strongSelf) return;
        if (!result.success) {
            [strongSelf lockAgain:result.message];
        }
    }];
}

- (void)lockAgain:(NSString *)reason {
    [self.heartbeatTimer invalidate];
    self.heartbeatTimer = nil;
    [[NSUserDefaults standardUserDefaults] removeObjectForKey:kSavedKey];

    dispatch_async(dispatch_get_main_queue(), ^{
        @try {
            [self showUI];
            self.keyField.text = @"";
            [self setStatus:[NSString stringWithFormat:@"Phiên đã bị hủy: %@", reason ?: @"unknown"]
                      color:[UIColor redColor]];
        } @catch (NSException *e) {
            NSLog(@"[ChapGate] lockAgain failed: %@", e);
        }
    });
}

@end

#pragma mark - Vendor UI suppression (runtime swizzle, no file patching)

// The vendor ships an APIClient/ASStatus key overlay and an integrity self-hash
// of its own __text. Patching that text kills the app seconds after launch, so
// the gate is suppressed at runtime instead: overlay windows never become key,
// and vendor "status" controllers are never presented.

static void (*g_orig_makeKeyAndVisible)(id, SEL);
static void (*g_orig_present)(id, SEL, UIViewController *, BOOL, id);
static IMP g_noop_imp;

static void cg_noop(id self, SEL _cmd, ...) { }

static BOOL cg_is_vendor_ui(NSString *cls) {
    if (cls.length == 0) return NO;
    return [cls containsString:@"APIClientOverlay"] ||
           [cls containsString:@"ASStatus"] ||
           [cls containsString:@"LicenseOverlay"] ||
           [cls containsString:@"KeyOverlay"];
}

static void cg_makeKeyAndVisible(id self, SEL _cmd) {
    NSString *cls = NSStringFromClass([self class]);
    if (cg_is_vendor_ui(cls)) {
        NSLog(@"[ChapGate] suppressed vendor window %@", cls);
        if ([self isKindOfClass:[UIWindow class]]) {
            [(UIWindow *)self setHidden:YES];
        }
        return;
    }
    g_orig_makeKeyAndVisible(self, _cmd);
}

static void cg_present(id self, SEL _cmd, UIViewController *vc, BOOL animated, id completion) {
    NSString *cls = NSStringFromClass([vc class]);
    if (cg_is_vendor_ui(cls)) {
        NSLog(@"[ChapGate] suppressed vendor present %@", cls);
        return;
    }
    g_orig_present(self, _cmd, vc, animated, completion);
}

static void cg_silence_vendor_class(NSString *clsName) {
    Class cls = NSClassFromString(clsName);
    if (!cls) return;
    unsigned int count = 0;
    Method *methods = class_copyMethodList(cls, &count);
    if (!methods) return;
    if (!g_noop_imp) g_noop_imp = (IMP)cg_noop;
    for (unsigned int i = 0; i < count; i++) {
        SEL sel = method_getName(methods[i]);
        NSString *name = NSStringFromSelector(sel);
        if ([name hasPrefix:@"show"] || [name containsString:@"Show"]) {
            method_setImplementation(methods[i], g_noop_imp);
            NSLog(@"[ChapGate] silenced -[%@ %@]", clsName, name);
        }
    }
    free(methods);
}

static void cg_install_bypass(void) {
    @try {
        Method mk = class_getInstanceMethod([UIWindow class], @selector(makeKeyAndVisible));
        if (mk) {
            g_orig_makeKeyAndVisible = (void (*)(id, SEL))method_getImplementation(mk);
            method_setImplementation(mk, (IMP)cg_makeKeyAndVisible);
        }
        Method pres = class_getInstanceMethod([UIViewController class],
            @selector(presentViewController:animated:completion:));
        if (pres) {
            g_orig_present = (void (*)(id, SEL, UIViewController *, BOOL, id))method_getImplementation(pres);
            method_setImplementation(pres, (IMP)cg_present);
        }
        cg_silence_vendor_class(@"ASStatusView");
        cg_silence_vendor_class(@"ASStatusUDIDAlertView");
        cg_silence_vendor_class(@"ASClientInfo");
    } @catch (NSException *e) {
        NSLog(@"[ChapGate] bypass install failed: %@", e);
    }
}

#pragma mark - Boot

static void chapgate_boot(NSString *why) {
    NSLog(@"[ChapGate] boot (%@)", why);
    @try {
        [[ChapGateController shared] start];
    } @catch (NSException *e) {
        NSLog(@"[ChapGate] boot exception: %@", e);
    }
}

__attribute__((constructor))
static void chapgate_ctor(void) {
    dispatch_async(dispatch_get_main_queue(), ^{
        @try {
            cg_install_bypass();
            UIApplication *app = [UIApplication sharedApplication];
            if (app && app.applicationState != UIApplicationStateBackground) {
                chapgate_boot(@"already-running");
            }
            [[NSNotificationCenter defaultCenter]
                addObserverForName:UIApplicationDidFinishLaunchingNotification
                            object:nil
                             queue:[NSOperationQueue mainQueue]
                        usingBlock:^(NSNotification *n) {
                chapgate_boot(@"didFinishLaunching");
            }];
            // Safety net if the notification was already consumed.
            dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(3.0 * NSEC_PER_SEC)),
                           dispatch_get_main_queue(), ^{
                if (![ChapGateController shared].started) chapgate_boot(@"timer");
            });
        } @catch (NSException *e) {
            NSLog(@"[ChapGate] ctor exception: %@", e);
        }
    });
}
