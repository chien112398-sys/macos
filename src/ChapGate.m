//
//  ChapGate.m — LicenseFlow gate for kgvn (Chap To Pro), v2 defensive boot.
//

#import <Foundation/Foundation.h>
#import <UIKit/UIKit.h>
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
    });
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
