//
//  LFAntiTamper.m
//  LicenseFlow Objective-C / C Client SDK v4.2
//

#import "LFAntiTamper.h"
#import <sys/types.h>
#import <sys/sysctl.h>
#import <unistd.h>
#import <dlfcn.h>
#import <mach-o/dyld.h>
#import <mach/mach_time.h>

typedef int (*ptrace_ptr_t)(int _request, pid_t _pid, caddr_t _addr, int _data);
#ifndef PT_DENY_ATTACH
#define PT_DENY_ATTACH 31
#endif

@implementation LFAntiTamper

+ (void)applyAntiDebugProtections {
    void *handle = dlopen(NULL, RTLD_GLOBAL | RTLD_NOW);
    if (handle) {
        ptrace_ptr_t ptraceFunc = (ptrace_ptr_t)dlsym(handle, "ptrace");
        if (ptraceFunc) {
            ptraceFunc(PT_DENY_ATTACH, 0, 0, 0);
        }
        dlclose(handle);
    }
}

+ (BOOL)isDebuggerAttached {
    int name[4];
    struct kinfo_proc info;
    size_t info_size = sizeof(info);
    memset(&info, 0, sizeof(info));

    name[0] = CTL_KERN;
    name[1] = KERN_PROC;
    name[2] = KERN_PROC_PID;
    name[3] = getpid();

    if (sysctl(name, 4, &info, &info_size, NULL, 0) == -1) {
        return NO;
    }

    return ((info.kp_proc.p_flag & P_TRACED) != 0);
}

+ (BOOL)checkInjectedLibraries {
    NSArray<NSString *> *suspiciousLibs = @[
        @"FridaGadget",
        @"frida",
        @"cynject",
        @"libcycript",
        @"SubstrateLoader",
        @"SubstrateInserter",
        @"MobileSubstrate",
        @"SSLUnpinning",
        @"Shadow.dylib"
    ];

    uint32_t count = _dyld_image_count();
    for (uint32_t i = 0; i < count; i++) {
        const char *imageName = _dyld_get_image_name(i);
        if (!imageName) continue;
        NSString *nameStr = [NSString stringWithUTF8String:imageName];
        for (NSString *bad in suspiciousLibs) {
            if ([nameStr localizedCaseInsensitiveContainsString:bad]) {
                NSLog(@"[LicenseFlow] CẢNH BÁO: Phát hiện thư viện inject: %@", nameStr);
                return YES;
            }
        }
    }
    return NO;
}

+ (BOOL)checkTimingAnomaly {
    uint64_t start = mach_absolute_time();
    volatile int dummy = 0;
    for (int i = 0; i < 1000; i++) {
        dummy += i;
    }
    uint64_t end = mach_absolute_time();
    mach_timebase_info_data_t timebase;
    mach_timebase_info(&timebase);
    uint64_t elapsedNs = (end - start) * timebase.numer / timebase.denom;
    return (elapsedNs > 100000000ULL); // > 100ms
}

@end
