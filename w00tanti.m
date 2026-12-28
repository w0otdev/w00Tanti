// w00tanti.dylib — Standalone Anti-Meta-Session-Kick Shield
// Compatible with both Messenger (591.0.0 + LEM 2.1.3) and Facebook (588.1.0 + MaxFB / FacebookPlus / FBSideloadfix).
// Compile with: -fno-objc-arc -arch arm64 -miphoneos-version-min=15.1 -dynamiclib

#import <CoreFoundation/CoreFoundation.h>
#import <Foundation/Foundation.h>
#import <Security/Security.h>
#import <dlfcn.h>
#import <mach/mach.h>
#import <mach-o/dyld.h>
#import <mach-o/loader.h>
#import <mach-o/nlist.h>
#import <objc/message.h>
#import <objc/runtime.h>
#import <os/lock.h>
#import <os/log.h>
#import <stdint.h>
#import <string.h>
#import <sys/stat.h>

#if __has_feature(objc_arc)
#error "Compile w00tanti.m with -fno-objc-arc so block copies and keychain forwarding preserve exact retain ownership."
#endif

// Original IMP typedefs.
typedef void (*VoidNoArgIMP)(id, SEL);
typedef void (*VoidBoolIMP)(id, SEL, BOOL);
typedef id (*NoArgObjIMP)(id, SEL);
typedef void (*VoidObjIMP)(id, SEL, id);
typedef id (*ObjObjIMP)(id, SEL, id);
typedef void (*VoidObjBoolIMP)(id, SEL, id, BOOL);
typedef void (*VoidObjObjIMP)(id, SEL, id, id);
typedef void (*VoidObjObjObjIMP)(id, SEL, id, id, id);
typedef void (*ListDidUpdateIMP)(id, SEL, id, id, id);
typedef OSStatus (*DeleteAGServiceIMP)(id, SEL, id, id);
typedef CFTypeRef (*SRLSecTaskCreateFromSelfFn)(CFAllocatorRef);
typedef CFTypeRef (*SRLSecTaskCopyValueForEntitlementFn)(CFTypeRef, CFStringRef, CFErrorRef *);

typedef void (*HandleLogOutIMP)(id, SEL, id, NSUInteger, BOOL, BOOL, id);
typedef void (*HandleSwitchCAAIMP)(id, SEL, id, NSUInteger, BOOL, id, id, id);
typedef void (*HandleLogoutMSplitIMP)(id, SEL, id, NSUInteger, id);
typedef void (*HandleLoadAuthSwitchIMP)(id, SEL, id, id, id, id, id, int);
typedef void (*HandlePostLoginSwitchIMP)(id, SEL, id, id, id, id, id);
typedef void (*PresentAppWinSwitchIMP)(id, SEL, id, BOOL, id);
typedef void (*CompleteLoginSwitchIMP)(id, SEL, id, id, id, BOOL, id, id);
typedef void (*AuthViaSSOIMP)(id, SEL, id, id, id, id, id);
typedef void (*AuthViaDBLIMP)(id, SEL, id, id, id, NSInteger, id, id, id, id);
typedef void (*DidInvalidateTokenIMP)(id, SEL, id, id, NSInteger);
typedef BOOL (*BoolBoolIMP)(id, SEL, BOOL);
typedef BOOL (*BoolObjIMP)(id, SEL, id);
typedef id (*InitPersisterIMP)(id, SEL, id, NSUInteger);
typedef id (*LoadItemSyncIMP)(id, SEL, NSError **);
typedef BOOL (*BoolObjErrIMP)(id, SEL, id, NSError **);
typedef BOOL (*BoolErrIMP)(id, SEL, NSError **);
typedef void (*KeychainQueueCallbacksIMP)(id, SEL, id, id, id);
typedef void (*KeychainItemQueueCallbacksIMP)(id, SEL, id, id, id, id);
typedef id (*ObjObjObjIMP)(id, SEL, id, id);
typedef id (*GenerateNewDEKIMP)(id, SEL, id, id, id);
typedef void (*SRLMSHookFunctionFn)(void *symbol, void *replace, void **result);
typedef void (*SRLMCIPostNotifFn)(void *centerOrSession, CFStringRef name, void *arg2, void *arg3, void *arg4, void *arg5);
typedef void (*SRLMBINotifCallbackFn)(CFStringRef name, void *userInfo, void *arg2, void *arg3, void *arg4, void *arg5);

typedef id (*InitFBLogoutVC5IMP)(id, SEL, id, id, NSUInteger, id, id);
typedef id (*InitFBLogoutVC7IMP)(id, SEL, id, id, NSUInteger, id, id, id, id);
typedef id (*InitFBLoginHelperIMP)(id, SEL, id, id, id, id);
typedef void (*FBCompletedLoginIMP)(id, SEL, id, id, id, id, id, id, id);
typedef void (*FBCompletedSwitchIMP)(id, SEL, id, id, id, id, id, id, id, BOOL);
typedef void (*FBLoginMetaAccountIMP)(id, SEL, id, id, id, id, id, BOOL);

// Callback block typedefs verified against Messenger + Facebook Mach-O binaries.
typedef void (^SRLFXFetchCompletion)(NSArray *items, NSArray *errors);
typedef void (^SRLFXRemoveCompletion)(NSArray *errors);
typedef void (^SRLClearCredsCompletion)(BOOL success, NSError *error);
typedef void (^SRLKeychainLoadSuccess)(id item);
typedef void (^SRLKeychainMultiLoadSuccess)(NSDictionary *itemsByUserID);
typedef void (^SRLKeychainErrorBlock)(NSError *error);
typedef void (^SRLKeychainVoidBlock)(void);
typedef id (^SRLKeychainUpdateBlock)(id existingItem);

// Foundation notification & NSUserDefaults shield originals.
static VoidObjIMP gOrigNCPostNote = NULL;
static VoidObjObjObjIMP gOrigNCPostNameObjInfo = NULL;
static ObjObjIMP gOrigUDObjectForKey = NULL;
static VoidObjObjIMP gOrigUDSetObjectForKey = NULL;
static VoidObjIMP gOrigUDRemoveObjectForKey = NULL;

// Messenger LSAppDelegate originals.
static HandleLogOutIMP gOrigHandleLogOut = NULL;
static HandleSwitchCAAIMP gOrigHandleSwitchCAA = NULL;
static HandleLogoutMSplitIMP gOrigHandleLogoutMSplit = NULL;
static VoidObjObjIMP gOrigLogOutDiffActiveUser = NULL;
static HandleLoadAuthSwitchIMP gOrigHandleLoadAuthSwitch = NULL;
static HandlePostLoginSwitchIMP gOrigHandlePostLoginSwitch = NULL;
static BoolObjIMP gOrigStageUnifiedSwitch = NULL;
static PresentAppWinSwitchIMP gOrigPresentAppWinSwitch = NULL;
static CompleteLoginSwitchIMP gOrigCompleteLoginSwitch = NULL;
static AuthViaSSOIMP gOrigSwitchAuthSSO = NULL;
static AuthViaDBLIMP gOrigSwitchAuthDBL = NULL;
static AuthViaSSOIMP gOrigPrefetchAuthSSO = NULL;
static AuthViaDBLIMP gOrigPrefetchAuthDBL = NULL;
static AuthViaSSOIMP gOrigUnifiedAuthSSO = NULL;
static AuthViaDBLIMP gOrigUnifiedAuthDBL = NULL;
static VoidObjObjIMP gOrigWillInvalidateToken = NULL;
static DidInvalidateTokenIMP gOrigDidInvalidateToken = NULL;
static VoidObjIMP gOrigPresentLoginWindow = NULL;

// Shared LightSpeed / FX originals.
static BoolBoolIMP gOrigIsMissingUUID = NULL;
static VoidObjObjIMP gOrigFXFetch = NULL;
static VoidObjObjIMP gOrigFXRemove = NULL;
static InitPersisterIMP gOrigLSInitPersister = NULL;
static VoidObjIMP gOrigLSClearCachedCreds = NULL;
static NoArgObjIMP gOrigLSAccessGroup = NULL;
static LoadItemSyncIMP gOrigLSLoadItemSync = NULL;
static KeychainQueueCallbacksIMP gOrigLSLoadItemAsync = NULL;
static BoolObjErrIMP gOrigLSCreateItemSync = NULL;
static KeychainItemQueueCallbacksIMP gOrigLSCreateItemAsync = NULL;
static BoolObjErrIMP gOrigLSSaveItemSync = NULL;
static KeychainItemQueueCallbacksIMP gOrigLSSaveItemAsync = NULL;
static BoolObjErrIMP gOrigLSUpdateItemSync = NULL;
static KeychainItemQueueCallbacksIMP gOrigLSUpdateItemAsync = NULL;
static BoolErrIMP gOrigLSRemoveItemSync = NULL;
static KeychainQueueCallbacksIMP gOrigLSRemoveItemAsync = NULL;
static NoArgObjIMP gOrigLSMultiAccessGroup = NULL;
static KeychainQueueCallbacksIMP gOrigLSMultiLoadItemsAsync = NULL;
static ObjObjObjIMP gOrigLSKCQueryAGService = NULL;
static ObjObjObjIMP gOrigLSKCReadQueryAGService = NULL;
static DeleteAGServiceIMP gOrigLSKCDeleteItemAGService = NULL;
static ObjObjObjIMP gOrigLSAuthSettingsRead = NULL;
static VoidObjObjIMP gOrigLSAuthSettingsWrite = NULL;
static GenerateNewDEKIMP gOrigGenerateNewDeviceKey = NULL;
static NoArgObjIMP gOrigGenerateRawDeviceKey = NULL;
static SRLMCIPostNotifFn gOrigMCINetSessionPostNotif = NULL;
static SRLMCIPostNotifFn gOrigMCINotifCenterPostNotif = NULL;
static SRLMCIPostNotifFn gOrigMCISessionedNotifCenterPostNotif = NULL;
static SRLMBINotifCallbackFn gOrigMBINotifCallback = NULL;
static SRLMBINotifCallbackFn gOrigMBISessionedNotifCallback = NULL;

// Shared FBKeychainItemController originals.
static NoArgObjIMP gOrigFBAccessGroup = NULL;
static LoadItemSyncIMP gOrigFBLoadItemSync = NULL;
static KeychainQueueCallbacksIMP gOrigFBLoadItemAsync = NULL;
static BoolObjErrIMP gOrigFBCreateItemSync = NULL;
static KeychainItemQueueCallbacksIMP gOrigFBCreateItemAsync = NULL;
static BoolObjErrIMP gOrigFBSaveItemSync = NULL;
static KeychainItemQueueCallbacksIMP gOrigFBSaveItemAsync = NULL;
static BoolObjErrIMP gOrigFBUpdateItemSync = NULL;
static KeychainItemQueueCallbacksIMP gOrigFBUpdateItemAsync = NULL;
static BoolErrIMP gOrigFBRemoveItemSync = NULL;
static KeychainQueueCallbacksIMP gOrigFBRemoveItemAsync = NULL;

// Facebook Session / Logout / UUID originals.
static VoidObjIMP gOrigFBHandleInvalidToken = NULL;
static InitPersisterIMP gOrigFBInitPersister = NULL;
static ObjObjIMP gOrigFBInitSessionStoreAppGroup = NULL;
static VoidNoArgIMP gOrigFBResetSessionStore = NULL;
static FBCompletedLoginIMP gOrigFBCompletedLogin = NULL;
static FBCompletedSwitchIMP gOrigFBCompletedSwitch = NULL;
static BoolObjIMP gOrigFBDoesUUIDMatch = NULL;
static VoidObjIMP gOrigFBPersistUUID = NULL;
static VoidNoArgIMP gOrigFBClearUUID = NULL;
static VoidNoArgIMP gOrigFBDeleteLoggedInUIDCache = NULL;
static VoidNoArgIMP gOrigFBDeletePersistedCookies = NULL;
static InitFBLogoutVC5IMP gOrigFBLogoutVC5 = NULL;
static InitFBLogoutVC7IMP gOrigFBLogoutVC7 = NULL;
static InitFBLoginHelperIMP gOrigFBInitLoginHelperStore = NULL;
static VoidNoArgIMP gOrigFBPresentLoginUI = NULL;
static VoidObjIMP gOrigFBPerformSwitchUser = NULL;
static ListDidUpdateIMP gOrigFBQueryUserSwitch = NULL;
static VoidObjBoolIMP gOrigFBLoginProfileSwitch = NULL;
static FBLoginMetaAccountIMP gOrigFBLoginMetaAccount = NULL;
static ListDidUpdateIMP gOrigFBLoginNewRegUser = NULL;

#pragma mark - Part 2: Anti-Session-Kick Vault & Logout Gate

static NSString * const kSRLServiceMessenger      = @"com.facebook.messenger";
static NSString * const kSRLServicePage           = @"com.facebook.lightspeed.page";
static NSString * const kSRLServiceDualboot       = @"com.facebook.lightspeed.dualboot";
static NSString * const kSRLServiceGuestUser      = @"com.facebook.lightspeed.guestUser";
static NSString * const kSRLServiceFBGraph        = @"com.facebook.graph";
static NSString * const kSRLServiceFBGraphDev     = @"com.facebook.graph-dev";
static NSString * const kSRLServiceDeviceEncKey   = @"com.facebook.lightspeed.deviceencryptionkey";
static NSString * const kSRLServiceUserCrypto     = @"com.facebook.loggedInUserCrypto";
static NSString * const kSRLServiceDeviceID       = @"com.facebook.deviceid";
static NSString * const kSRLServiceDatr           = @"com.facebook.datr";
static NSString * const kSRLServiceFDIDBackup     = @"com.facebook.familydeviceid.backup.vendordeviceid";
static NSString * const kSRLServiceUSDID          = @"com.meta.usdid";
static NSString * const kSRLServiceAGProbe        = @"com.w00t.anti.agprobe";

static NSString * const kSRLKeyLoginUUID          = @"FBLoginUUID";
static NSString * const kSRLKeyFBProfileToken     = @"FBActiveProfileAccessToken";
static NSString * const kSRLKeyFBProfileFBID      = @"FBActiveProfileFBID";
static NSString * const kSRLKeyDeviceEncKeySingle = @"DeviceEncryptionKey";
static NSString * const kSRLKeyDeviceEncKeysDict  = @"DeviceEncryptionKeys";
static NSString * const kSRLDefaultsUUIDKey       = @"MSGLoginUUIDKey";
static NSString * const kSRLDefaultsMachineIDKey  = @"LSMachineIDKey";
static NSString * const kSRLFXAuthCallerCtx       = @"msgr_growth_access_FX_access_msgr_fb_sso";
static NSString * const kSRLNotifInvalidToken     = @"MCINetworkAccessTokenInvalidNotification";
static NSString * const kSRLNotifInvalidMQTT      = @"MCINetworkMQTTInvalidSessionNotification";
static NSString * const kSRLNotifFBInvalidTok     = @"FBInvalidAccessTokenErrorNotification";
static NSString * const kSRLNotifProtectedDataAv  = @"UIApplicationProtectedDataDidBecomeAvailable";

static BOOL gIsAppExtension = NO;
static os_unfair_lock gLogoutLock = OS_UNFAIR_LOCK_INIT;
static os_unfair_lock gInstallLock = OS_UNFAIR_LOCK_INIT;
// shortcut: explicit logout (45s) and account switch (60s) are timed windows; they close early once a
// different account's primary session is saved (or FB reports login/switch completion). Upgrade to exact
// Messenger switch-completion hooks if very slow networks still exceed the window.
static CFAbsoluteTime gExplicitLogoutUntil = 0.0;
static CFAbsoluteTime gAccountSwitchUntil = 0.0;
static NSArray *gWindowFromUIDs = nil; // Accounts active when the current logout/switch window opened.
static NSString *gAuthoritativeLSLoginUUID = nil;
static NSString *gAuthoritativeFBLoginUUID = nil;
static NSUserDefaults *gObservedLSDefaults = nil;
static NSUserDefaults *gObservedFBDefaults = nil;
static NSHashTable *gWeakFBSessionStores = nil;
static const char kSRLAssocAPISessionStoreKey = 0;
static __thread BOOL tInUDHook = NO;

static dispatch_queue_t SRLVaultQueue(void) {
    static dispatch_queue_t q = NULL;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{
        q = dispatch_queue_create("com.srl.sessionvault", DISPATCH_QUEUE_SERIAL);
    });
    return q;
}

static NSMutableDictionary *gVaultCache = nil;
static BOOL gVaultDiskWasLocked = NO;
static BOOL gVaultUpgradedProtection = NO;
static BOOL gVaultDirty = NO;
static BOOL gVaultFlushScheduled = NO;

#pragma mark - Diagnostics (os_log subsystem com.w00t.anti + Documents/w00tanti.log)

static const unsigned long long kSRLLogMaxBytes = 512 * 1024;

static os_log_t SRLOSLog(void) {
    static os_log_t log = NULL;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{
        log = os_log_create("com.w00t.anti", "shield");
    });
    return log;
}

static dispatch_queue_t SRLLogQueue(void) {
    static dispatch_queue_t q = NULL;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{
        dispatch_queue_attr_t attr = dispatch_queue_attr_make_with_qos_class(DISPATCH_QUEUE_SERIAL, QOS_CLASS_UTILITY, 0);
        q = dispatch_queue_create("com.w00t.anti.log", attr);
    });
    return q;
}

// Log writer state; only touched on SRLLogQueue().
static NSMutableData *gLogBuf = nil;
static NSFileHandle *gLogFH = nil;
static unsigned long long gLogSize = 0;
static BOOL gLogFlushScheduled = NO;

// Must be called on SRLLogQueue(). One append per batch; never throws into the host app.
static void SRLFlushLogLocked(void) {
    gLogFlushScheduled = NO;
    if ([gLogBuf length] == 0) return;
    static NSString *path = nil;
    if (!path) {
        NSString *docs = [NSSearchPathForDirectoriesInDomains(NSDocumentDirectory, NSUserDomainMask, YES) firstObject];
        if ([docs length] == 0) return;
        path = [[docs stringByAppendingPathComponent:@"w00tanti.log"] retain];
    }
    @try {
        NSFileManager *fm = [NSFileManager defaultManager];
        if (gLogFH && gLogSize + [gLogBuf length] > kSRLLogMaxBytes) {
            [gLogFH closeFile];
            [gLogFH release];
            gLogFH = nil;
            NSString *old = [path stringByAppendingString:@".old"];
            [fm removeItemAtPath:old error:NULL];
            [fm moveItemAtPath:path toPath:old error:NULL];
        }
        if (!gLogFH) {
            if (![fm fileExistsAtPath:path]) {
                // Class D so BFU-reboot prewarm launches can still log.
                [fm createFileAtPath:path contents:nil attributes:@{NSFileProtectionKey: NSFileProtectionNone}];
            }
            gLogFH = [[NSFileHandle fileHandleForWritingAtPath:path] retain];
            gLogSize = [gLogFH seekToEndOfFile];
        }
        [gLogFH writeData:gLogBuf];
        gLogSize += [gLogBuf length];
    } @catch (NSException *e) {
        (void)e;
        [gLogFH release];
        gLogFH = nil;
    }
    [gLogBuf setLength:0];
}

// Must be called on SRLLogQueue(). Buffers lines and writes them in batches (every 2s or 16KB).
static void SRLAppendLogLine(CFAbsoluteTime when, NSString *msg) {
    static NSDateFormatter *fmt = nil;
    if (!fmt) {
        fmt = [[NSDateFormatter alloc] init];
        [fmt setLocale:[[[NSLocale alloc] initWithLocaleIdentifier:@"en_US_POSIX"] autorelease]];
        [fmt setDateFormat:@"yyyy-MM-dd HH:mm:ss.SSS"];
        gLogBuf = [[NSMutableData alloc] initWithCapacity:16 * 1024];
    }
    NSString *stamp = [fmt stringFromDate:[NSDate dateWithTimeIntervalSinceReferenceDate:when]];
    NSString *line = [NSString stringWithFormat:@"%@ [%d] %@\n", stamp, (int)getpid(), msg];
    [gLogBuf appendData:[line dataUsingEncoding:NSUTF8StringEncoding]];
    if ([gLogBuf length] >= 16 * 1024) {
        SRLFlushLogLocked();
    } else if (!gLogFlushScheduled) {
        gLogFlushScheduled = YES;
        dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(2 * NSEC_PER_SEC)), SRLLogQueue(), ^{
            @autoreleasepool {
                SRLFlushLogLocked();
            }
        });
    }
}

static void SRLLogEmit(CFAbsoluteTime when, NSString *format, ...) NS_FORMAT_FUNCTION(2, 3);
static void SRLLogEmit(CFAbsoluteTime when, NSString *format, ...) {
    va_list args;
    va_start(args, format);
    NSString *msg = [[NSString alloc] initWithFormat:format arguments:args];
    va_end(args);
    os_log(SRLOSLog(), "%{public}@", msg);
    dispatch_async(SRLLogQueue(), ^{
        @autoreleasepool {
            SRLAppendLogLine(when, msg);
        }
    });
    [msg release];
}

// Per call site: at most one line per second, and nothing is formatted or allocated while throttled.
#define SRLLog(...) do { \
    static CFAbsoluteTime srlLogLast_ = 0; \
    CFAbsoluteTime srlLogNow_ = CFAbsoluteTimeGetCurrent(); \
    if (srlLogNow_ - srlLogLast_ >= 1.0) { \
        srlLogLast_ = srlLogNow_; \
        SRLLogEmit(srlLogNow_, __VA_ARGS__); \
    } \
} while (0)

static BOOL SRLIsExplicitLogoutActive(void) {
    os_unfair_lock_lock(&gLogoutLock);
    BOOL active = (gExplicitLogoutUntil > 0.0) && (CFAbsoluteTimeGetCurrent() < gExplicitLogoutUntil);
    os_unfair_lock_unlock(&gLogoutLock);
    return active;
}

static BOOL SRLIsAccountSwitchActive(void) {
    os_unfair_lock_lock(&gLogoutLock);
    BOOL active = (gAccountSwitchUntil > 0.0) && (CFAbsoluteTimeGetCurrent() < gAccountSwitchUntil);
    os_unfair_lock_unlock(&gLogoutLock);
    return active;
}

static BOOL SRLIsSessionTeardownAllowed(void) {
    os_unfair_lock_lock(&gLogoutLock);
    CFAbsoluteTime now = CFAbsoluteTimeGetCurrent();
    BOOL active = ((gExplicitLogoutUntil > 0.0) && (now < gExplicitLogoutUntil)) ||
                  ((gAccountSwitchUntil > 0.0) && (now < gAccountSwitchUntil));
    os_unfair_lock_unlock(&gLogoutLock);
    return active;
}

static void SRLSetAuthoritativeLoginUUID(NSString *uuid, BOOL isFB) {
    NSString *copyVal = ([uuid isKindOfClass:[NSString class]] && [uuid length] > 0) ? [uuid copy] : nil;
    NSString *oldVal = nil;
    os_unfair_lock_lock(&gLogoutLock);
    if (isFB) {
        oldVal = gAuthoritativeFBLoginUUID;
        gAuthoritativeFBLoginUUID = copyVal;
    } else {
        oldVal = gAuthoritativeLSLoginUUID;
        gAuthoritativeLSLoginUUID = copyVal;
    }
    os_unfair_lock_unlock(&gLogoutLock);
    [oldVal release];
}

static NSString *SRLCopyAuthoritativeLoginUUID(BOOL isFB) {
    os_unfair_lock_lock(&gLogoutLock);
    NSString *val = isFB ? [gAuthoritativeFBLoginUUID copy] : [gAuthoritativeLSLoginUUID copy];
    os_unfair_lock_unlock(&gLogoutLock);
    return [val autorelease];
}

static void SRLRecordObservedDefaults(NSUserDefaults *ud, BOOL isFB) {
    if (!ud || ud == [NSUserDefaults standardUserDefaults]) return;
    NSUserDefaults *oldVal = nil;
    os_unfair_lock_lock(&gLogoutLock);
    if (isFB) {
        if (gObservedFBDefaults != ud) {
            oldVal = gObservedFBDefaults;
            gObservedFBDefaults = [ud retain];
        }
    } else {
        if (gObservedLSDefaults != ud) {
            oldVal = gObservedLSDefaults;
            gObservedLSDefaults = [ud retain];
        }
    }
    os_unfair_lock_unlock(&gLogoutLock);
    [oldVal release];
}

static NSUserDefaults *SRLCopyObservedDefaults(BOOL isFB) {
    os_unfair_lock_lock(&gLogoutLock);
    NSUserDefaults *ud = isFB ? [gObservedFBDefaults retain] : [gObservedLSDefaults retain];
    os_unfair_lock_unlock(&gLogoutLock);
    return [ud autorelease];
}

static void SRLCancelExplicitLogout(void) {
    os_unfair_lock_lock(&gLogoutLock);
    gExplicitLogoutUntil = 0.0;
    gAccountSwitchUntil = 0.0;
    os_unfair_lock_unlock(&gLogoutLock);
}

static NSString *SRLVaultCopyActiveUID(BOOL isFB);

// Remember which account(s) the window started from, so re-saving that same account mid-switch/logout
// does not close the window early. Only the first Begin* of a window records it.
static void SRLRememberWindowFromUIDsIfIdle(void) {
    if (SRLIsSessionTeardownAllowed()) return;
    NSMutableArray *uids = [NSMutableArray arrayWithCapacity:2];
    NSString *ls = SRLVaultCopyActiveUID(NO);
    NSString *fb = SRLVaultCopyActiveUID(YES);
    if (ls) [uids addObject:ls];
    if (fb) [uids addObject:fb];
    NSArray *copyVal = [uids copy];
    os_unfair_lock_lock(&gLogoutLock);
    NSArray *old = gWindowFromUIDs;
    gWindowFromUIDs = copyVal;
    os_unfair_lock_unlock(&gLogoutLock);
    [old release];
}

static void SRLBeginAccountSwitch(void) {
    SRLRememberWindowFromUIDsIfIdle();
    os_unfair_lock_lock(&gLogoutLock);
    gAccountSwitchUntil = CFAbsoluteTimeGetCurrent() + 60.0;
    gExplicitLogoutUntil = 0.0;
    os_unfair_lock_unlock(&gLogoutLock);
    // Do NOT clear the vault on account switch so kill-app mid/post-switch and saved encryption keys survive.
    SRLLog(@"account switch window opened (60s)");
    SRLSetAuthoritativeLoginUUID(nil, NO);
    SRLSetAuthoritativeLoginUUID(nil, YES);
}

static void SRLEnsureUnprotectedDir(NSString *dir) {
    if ([dir length] == 0) return;
    NSFileManager *fm = [NSFileManager defaultManager];
    NSDictionary *attrs = @{NSFileProtectionKey: NSFileProtectionNone};
    [fm createDirectoryAtPath:dir withIntermediateDirectories:YES attributes:attrs error:NULL];
    [fm setAttributes:attrs ofItemAtPath:dir error:NULL];
}

static NSString *SRLVaultFilePath(void) {
    static NSString *path = nil;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{
        NSArray *dirs = NSSearchPathForDirectoriesInDomains(NSApplicationSupportDirectory, NSUserDomainMask, YES);
        NSString *dir = [dirs firstObject];
        if ([dir length] > 0) {
            if (!gIsAppExtension) SRLEnsureUnprotectedDir(dir);
            path = [[dir stringByAppendingPathComponent:@".srl_session_vault.plist"] retain];
        }
    });
    return path;
}

static NSString *SRLVaultBackupFilePath(void) {
    static NSString *path = nil;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{
        NSArray *dirs = NSSearchPathForDirectoriesInDomains(NSDocumentDirectory, NSUserDomainMask, YES);
        NSString *dir = [dirs firstObject];
        if ([dir length] > 0) {
            if (!gIsAppExtension) SRLEnsureUnprotectedDir(dir);
            path = [[dir stringByAppendingPathComponent:@".srl_session_vault.plist"] retain];
        }
    });
    return path;
}

static NSString *SRLVaultPrefsFilePath(void) {
    static NSString *path = nil;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{
        NSString *home = NSHomeDirectory();
        if ([home length] > 0) {
            NSString *dir = [home stringByAppendingPathComponent:@"Library/Preferences"];
            if (!gIsAppExtension) SRLEnsureUnprotectedDir(dir);
            path = [[dir stringByAppendingPathComponent:@".srl_session_vault.plist"] retain];
        }
    });
    return path;
}

static NSMutableDictionary *SRLLoadPlistDictAtPath(NSString *path, BOOL *outLockedOnDisk) {
    if ([path length] == 0) return nil;
    struct stat st;
    BOOL existsNonEmpty = (stat([path fileSystemRepresentation], &st) == 0 && st.st_size > 0);
    NSData *data = [NSData dataWithContentsOfFile:path];
    if ([data length] == 0) {
        if (existsNonEmpty && outLockedOnDisk) *outLockedOnDisk = YES;
        return nil;
    }
    id obj = [NSPropertyListSerialization propertyListWithData:data
                                                       options:NSPropertyListMutableContainersAndLeaves
                                                        format:NULL
                                                         error:NULL];
    if ([obj isKindOfClass:[NSMutableDictionary class]]) {
        return [obj retain];
    }
    if ([obj isKindOfClass:[NSDictionary class]]) {
        return [obj mutableCopy];
    }
    return nil;
}

static void SRLPersistVaultLocked(NSDictionary *vault);

// Must be called on SRLVaultQueue().
static NSMutableDictionary *SRLLoadVaultLocked(void) {
    if (gVaultCache) return gVaultCache;
    BOOL anyLocked = NO;
    NSMutableDictionary *loaded = SRLLoadPlistDictAtPath(SRLVaultFilePath(), &anyLocked);
    if (!loaded) {
        loaded = SRLLoadPlistDictAtPath(SRLVaultBackupFilePath(), &anyLocked);
    }
    if (!loaded) {
        loaded = SRLLoadPlistDictAtPath(SRLVaultPrefsFilePath(), &anyLocked);
    }
    if (loaded) {
        gVaultCache = loaded;
        gVaultDiskWasLocked = NO;
        SRLLog(@"vault loaded (%lu keys, fxItems=%lu)", (unsigned long)[gVaultCache count],
               (unsigned long)[[gVaultCache objectForKey:@"fxItems"] count]);
        // Immediately upgrade any legacy Class-C vault files to Class-D across all 3 mirrors.
        if (!gIsAppExtension && !gVaultUpgradedProtection) {
            gVaultUpgradedProtection = YES;
            SRLPersistVaultLocked(gVaultCache);
        }
        return gVaultCache;
    }
    if (anyLocked) {
        // Never poison gVaultCache or overwrite disk when an existing non-empty vault is locked (e.g. BFU prewarm).
        if (!gVaultDiskWasLocked) SRLLog(@"vault file exists but is unreadable (device locked); writes paused");
        gVaultDiskWasLocked = YES;
        return [[[NSMutableDictionary alloc] init] autorelease];
    }
    gVaultDiskWasLocked = NO;
    SRLLog(@"no vault on disk yet; starting empty");
    gVaultCache = [[NSMutableDictionary alloc] init];
    return gVaultCache;
}

static void SRLWriteVaultDataToPath(NSData *data, NSString *path) {
    if (gIsAppExtension || [data length] == 0 || [path length] == 0) return;
    [data writeToFile:path
              options:(NSDataWritingAtomic | NSDataWritingFileProtectionNone)
                error:NULL];
    [[NSFileManager defaultManager] setAttributes:@{NSFileProtectionKey: NSFileProtectionNone}
                                     ofItemAtPath:path
                                            error:NULL];
    NSURL *url = [NSURL fileURLWithPath:path];
    [url setResourceValue:@YES forKey:NSURLIsExcludedFromBackupKey error:NULL];
}

// Must be called on SRLVaultQueue().
static void SRLFlushVaultLocked(void) {
    gVaultFlushScheduled = NO;
    if (!gVaultDirty || !gVaultCache || gIsAppExtension || gVaultDiskWasLocked) return;
    gVaultDirty = NO;
    NSData *data = [NSPropertyListSerialization dataWithPropertyList:gVaultCache
                                                              format:NSPropertyListBinaryFormat_v1_0
                                                             options:0
                                                               error:NULL];
    if ([data length] == 0) return;
    SRLWriteVaultDataToPath(data, SRLVaultFilePath());
    SRLWriteVaultDataToPath(data, SRLVaultBackupFilePath());
    SRLWriteVaultDataToPath(data, SRLVaultPrefsFilePath());
}

// Must be called on SRLVaultQueue(). Coalesces bursts of changes into one write off the caller's
// thread; resign-active / background / terminate force an immediate flush before a kill can land.
static void SRLPersistVaultLocked(NSDictionary *vault) {
    if (!vault || gIsAppExtension || gVaultDiskWasLocked) return;
    gVaultDirty = YES;
    if (gVaultFlushScheduled) return;
    gVaultFlushScheduled = YES;
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.25 * NSEC_PER_SEC)), SRLVaultQueue(), ^{
        @autoreleasepool {
            SRLFlushVaultLocked();
        }
    });
}

static BOOL SRLIsPrimarySessionServiceID(NSString *svc) {
    if (![svc isKindOfClass:[NSString class]]) return NO;
    return [svc isEqualToString:kSRLServiceMessenger] ||
           [svc isEqualToString:kSRLServiceFBGraph] ||
           [svc isEqualToString:kSRLServiceFBGraphDev] ||
           [svc hasSuffix:@".graph"];
}

static BOOL SRLIsSessionScopedServiceID(NSString *svc) {
    if (![svc isKindOfClass:[NSString class]]) return NO;
    return SRLIsPrimarySessionServiceID(svc) ||
           [svc isEqualToString:kSRLServicePage] ||
           [svc isEqualToString:kSRLServiceDualboot] ||
           [svc isEqualToString:kSRLServiceGuestUser];
}

static BOOL SRLIsPermanentProtectedServiceID(NSString *svc) {
    if (![svc isKindOfClass:[NSString class]]) return NO;
    return [svc isEqualToString:kSRLServiceDeviceEncKey] ||
           [svc isEqualToString:kSRLServiceUserCrypto] ||
           [svc isEqualToString:kSRLServiceDeviceID] ||
           [svc isEqualToString:kSRLServiceDatr] ||
           [svc isEqualToString:kSRLServiceFDIDBackup] ||
           [svc isEqualToString:kSRLServiceUSDID];
}

static BOOL SRLIsVaultedServiceID(NSString *svc) {
    if (![svc isKindOfClass:[NSString class]] || [svc length] == 0) return NO;
    if ([svc isEqualToString:@"dummyService"] || [svc isEqualToString:kSRLServiceAGProbe]) return NO;
    if ([svc rangeOfString:@"accessGroupProbe"].location != NSNotFound) return NO;
    return YES;
}

static void SRLRemoveSessionScopedFromBucketLocked(NSMutableDictionary *vault, NSString *itemsKey, NSString *byUserKey, NSString *activeUIDKey) {
    NSString *activeUID = [vault objectForKey:activeUIDKey];
    if (![activeUID isKindOfClass:[NSString class]]) activeUID = nil;

    id itemsObj = [vault objectForKey:itemsKey];
    if ([itemsObj isKindOfClass:[NSDictionary class]]) {
        NSMutableDictionary *itemsDict = [itemsObj isKindOfClass:[NSMutableDictionary class]]
            ? (NSMutableDictionary *)itemsObj
            : [[itemsObj mutableCopy] autorelease];
        [vault setObject:itemsDict forKey:itemsKey];
        NSArray *keys = [[itemsDict allKeys] copy];
        for (id k in keys) {
            if ([k isKindOfClass:[NSString class]] && SRLIsSessionScopedServiceID((NSString *)k)) {
                [itemsDict removeObjectForKey:k];
            }
        }
        [keys release];
    }

    if ([activeUID length] > 0) {
        id byUserObj = [vault objectForKey:byUserKey];
        if ([byUserObj isKindOfClass:[NSDictionary class]]) {
            NSMutableDictionary *byUser = [byUserObj isKindOfClass:[NSMutableDictionary class]]
                ? (NSMutableDictionary *)byUserObj
                : [[byUserObj mutableCopy] autorelease];
            [vault setObject:byUser forKey:byUserKey];
            NSArray *svcKeys = [[byUser allKeys] copy];
            for (id k in svcKeys) {
                if (![k isKindOfClass:[NSString class]] || !SRLIsSessionScopedServiceID((NSString *)k)) continue;
                id perUserObj = [byUser objectForKey:k];
                if ([perUserObj isKindOfClass:[NSDictionary class]]) {
                    NSMutableDictionary *perUser = [perUserObj isKindOfClass:[NSMutableDictionary class]]
                        ? (NSMutableDictionary *)perUserObj
                        : [[perUserObj mutableCopy] autorelease];
                    [perUser removeObjectForKey:activeUID];
                    [byUser setObject:perUser forKey:k];
                }
            }
            [svcKeys release];
        }
    }

    [vault removeObjectForKey:activeUIDKey];
}

// Preserves per-user DB encryption keys, device/machine IDs, and saved switcher accounts across explicit logout.
static void SRLVaultClearActiveSessionOnly(void) {
    dispatch_sync(SRLVaultQueue(), ^{
        @autoreleasepool {
            NSMutableDictionary *vault = SRLLoadVaultLocked();
            NSMutableSet *loggedOutUIDs = [NSMutableSet set];
            for (NSString *k in @[@"lsActiveUID", @"fbActiveUID"]) {
                id v = [vault objectForKey:k];
                if ([v isKindOfClass:[NSString class]] && [(NSString *)v length] > 0) [loggedOutUIDs addObject:v];
            }
            SRLRemoveSessionScopedFromBucketLocked(vault, @"lsItems", @"lsByUser", @"lsActiveUID");
            SRLRemoveSessionScopedFromBucketLocked(vault, @"fbItems", @"fbByUser", @"fbActiveUID");
            // Only drop the logged-out account's FX/SSO entries; other saved accounts stay switchable.
            NSArray *fx = [vault objectForKey:@"fxItems"];
            if ([loggedOutUIDs count] > 0 && [fx isKindOfClass:[NSArray class]]) {
                NSMutableArray *kept = [NSMutableArray arrayWithCapacity:[fx count]];
                for (id e in fx) {
                    id uid = [e isKindOfClass:[NSDictionary class]] ? [(NSDictionary *)e objectForKey:@"userID"] : nil;
                    if ([e isKindOfClass:[NSDictionary class]] && ![loggedOutUIDs containsObject:uid]) [kept addObject:e];
                }
                if ([kept count] > 0) {
                    [vault setObject:kept forKey:@"fxItems"];
                } else {
                    [vault removeObjectForKey:@"fxItems"];
                }
            } else {
                [vault removeObjectForKey:@"fxItems"];
            }
            [vault removeObjectForKey:@"loginUUID"];
            [vault removeObjectForKey:@"fbLoginUUID"];
            SRLPersistVaultLocked(vault);
        }
    });
}

static void SRLBeginExplicitLogout(void) {
    SRLRememberWindowFromUIDsIfIdle();
    os_unfair_lock_lock(&gLogoutLock);
    gExplicitLogoutUntil = CFAbsoluteTimeGetCurrent() + 45.0;
    gAccountSwitchUntil = 0.0;
    os_unfair_lock_unlock(&gLogoutLock);
    SRLLog(@"explicit logout window opened (45s); clearing active session from vault");
    SRLSetAuthoritativeLoginUUID(nil, NO);
    SRLSetAuthoritativeLoginUUID(nil, YES);
    SRLVaultClearActiveSessionOnly();
}

static id SRLSanitizePlistObject(id obj, int depth) {
    if (!obj || depth > 8) return nil;
    if ([obj isKindOfClass:[NSString class]] ||
        [obj isKindOfClass:[NSNumber class]] ||
        [obj isKindOfClass:[NSData class]] ||
        [obj isKindOfClass:[NSDate class]]) {
        return obj;
    }
    if ([obj isKindOfClass:[NSArray class]]) {
        NSMutableArray *arr = [NSMutableArray arrayWithCapacity:[(NSArray *)obj count]];
        for (id elem in (NSArray *)obj) {
            id clean = SRLSanitizePlistObject(elem, depth + 1);
            if (clean) [arr addObject:clean];
        }
        return arr;
    }
    if ([obj isKindOfClass:[NSDictionary class]]) {
        NSMutableDictionary *dict = [NSMutableDictionary dictionaryWithCapacity:[(NSDictionary *)obj count]];
        for (id k in (NSDictionary *)obj) {
            if (![k isKindOfClass:[NSString class]]) continue;
            id clean = SRLSanitizePlistObject([(NSDictionary *)obj objectForKey:k], depth + 1);
            if (clean) [dict setObject:clean forKey:k];
        }
        return dict;
    }
    return nil;
}

static NSString *SRLKeychainServiceID(id controller) {
    if (!controller) return nil;
    SEL sel = sel_registerName("serviceID");
    if (![controller respondsToSelector:sel]) return nil;
    id val = ((id (*)(id, SEL))objc_msgSend)(controller, sel);
    return [val isKindOfClass:[NSString class]] ? (NSString *)val : nil;
}

static NSString *SRLKeychainUserID(id controller) {
    if (!controller) return nil;
    SEL sel = sel_registerName("userID");
    if (![controller respondsToSelector:sel]) return nil;
    id val = ((id (*)(id, SEL))objc_msgSend)(controller, sel);
    return ([val isKindOfClass:[NSString class]] && [(NSString *)val length] > 0) ? (NSString *)val : nil;
}

static BOOL SRLIsValidKeychainItem(NSString *svc, id item, BOOL isFB) {
    if (!item || !SRLIsVaultedServiceID(svc)) return NO;
    SEL uidSel = sel_registerName("userID");
    SEL secSel = sel_registerName("secretValue");
    SEL genSel = sel_registerName("genericData");
    if (![item respondsToSelector:uidSel] || ![item respondsToSelector:secSel] || ![item respondsToSelector:genSel]) {
        return NO;
    }
    id uid = ((id (*)(id, SEL))objc_msgSend)(item, uidSel);
    id sec = ((id (*)(id, SEL))objc_msgSend)(item, secSel);
    id gen = ((id (*)(id, SEL))objc_msgSend)(item, genSel);
    BOOL hasUid = [uid isKindOfClass:[NSString class]] && [(NSString *)uid length] > 0 && ![(NSString *)uid isEqualToString:@"0"];
    BOOL hasSec = [sec isKindOfClass:[NSString class]] && [(NSString *)sec length] > 0;
    BOOL hasGen = [gen isKindOfClass:[NSDictionary class]] && [(NSDictionary *)gen count] > 0;
    if (isFB && hasGen) {
        NSDictionary *gd = (NSDictionary *)gen;
        if (!hasUid) {
            id pUid = [gd objectForKey:kSRLKeyFBProfileFBID];
            hasUid = [pUid isKindOfClass:[NSString class]] && [(NSString *)pUid length] > 0 && ![(NSString *)pUid isEqualToString:@"0"];
        }
        if (!hasSec) {
            id pTok = [gd objectForKey:kSRLKeyFBProfileToken];
            hasSec = [pTok isKindOfClass:[NSString class]] && [(NSString *)pTok length] > 0;
        }
    }
    if (SRLIsPrimarySessionServiceID(svc)) {
        return hasUid && hasSec;
    }
    return hasSec || hasGen;
}

static NSString *SRLItemUserID(id item, BOOL isFB) {
    SEL uidSel = sel_registerName("userID");
    id uid = [item respondsToSelector:uidSel] ? ((id (*)(id, SEL))objc_msgSend)(item, uidSel) : nil;
    if ([uid isKindOfClass:[NSString class]] && [(NSString *)uid length] > 0 && ![(NSString *)uid isEqualToString:@"0"]) {
        return (NSString *)uid;
    }
    SEL genSel = sel_registerName("genericData");
    if (isFB && [item respondsToSelector:genSel]) {
        id gen = ((id (*)(id, SEL))objc_msgSend)(item, genSel);
        id pUid = [gen isKindOfClass:[NSDictionary class]] ? [(NSDictionary *)gen objectForKey:kSRLKeyFBProfileFBID] : nil;
        if ([pUid isKindOfClass:[NSString class]] && [(NSString *)pUid length] > 0) return (NSString *)pUid;
    }
    return nil;
}

// A primary session for a *different* account means the logout/switch finished: close the window so
// the shield re-arms immediately. Re-saving the account we started from keeps the window open.
static void SRLEndWindowAfterPrimarySave(id item, BOOL isFB) {
    if (!SRLIsSessionTeardownAllowed()) return;
    NSString *uid = SRLItemUserID(item, isFB);
    os_unfair_lock_lock(&gLogoutLock);
    BOOL sameAccount = [uid length] > 0 && [gWindowFromUIDs containsObject:uid];
    BOOL wasSwitch = (gAccountSwitchUntil > 0.0) && (CFAbsoluteTimeGetCurrent() < gAccountSwitchUntil);
    if (!sameAccount && wasSwitch) {
        // Keep an 8s grace tail so LSPostLoginFlow can finish clearing the outgoing account's
        // cached credentials/UUID right after saving the incoming account's primary session.
        CFAbsoluteTime grace = CFAbsoluteTimeGetCurrent() + 8.0;
        if (gAccountSwitchUntil > grace) gAccountSwitchUntil = grace;
        os_unfair_lock_unlock(&gLogoutLock);
        SRLLog(@"new primary session saved during switch (uid=%@); shrinking window to 8s grace", uid ?: @"?");
        return;
    }
    os_unfair_lock_unlock(&gLogoutLock);
    if (sameAccount) {
        SRLLog(@"primary re-saved for starting account %@; logout/switch window kept", uid);
        return;
    }
    SRLLog(@"new primary session saved (uid=%@); logout/switch window closed", uid ?: @"?");
    SRLCancelExplicitLogout();
}

static CFTypeRef SRLCopySelfEntitlement(CFStringRef key) {
    if (!key) return NULL;
    static SRLSecTaskCreateFromSelfFn createFn = NULL;
    static SRLSecTaskCopyValueForEntitlementFn copyFn = NULL;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{
        createFn = (SRLSecTaskCreateFromSelfFn)dlsym(RTLD_DEFAULT, "SecTaskCreateFromSelf");
        copyFn = (SRLSecTaskCopyValueForEntitlementFn)dlsym(RTLD_DEFAULT, "SecTaskCopyValueForEntitlement");
    });
    if (!createFn || !copyFn) return NULL;
    CFTypeRef task = createFn(kCFAllocatorDefault);
    if (!task) return NULL;
    CFTypeRef val = copyFn(task, key, NULL);
    CFRelease(task);
    return val;
}

static os_unfair_lock gAGLock = OS_UNFAIR_LOCK_INIT;
static NSString *gResolvedAG = nil;

static BOOL SRLIsUsableAccessGroup(id ag) {
    return [ag isKindOfClass:[NSString class]] &&
           [(NSString *)ag length] > 0 &&
           ![(NSString *)ag hasPrefix:@"T84QZS65DQ."] &&
           [(NSString *)ag rangeOfString:@"*"].location == NSNotFound;
}

// Returns a +1 copy of the signed default group, read in-process (works while locked). Wildcards are skipped.
static NSString *SRLCopyEntitlementAccessGroup(void) {
    NSString *found = nil;
    CFTypeRef kag = SRLCopySelfEntitlement(CFSTR("keychain-access-groups"));
    if (kag) {
        if (CFGetTypeID(kag) == CFArrayGetTypeID()) {
            for (id item in (NSArray *)kag) {
                if (SRLIsUsableAccessGroup(item)) {
                    found = [(NSString *)item copy];
                    break;
                }
            }
        }
        CFRelease(kag);
    }
    if (!found) {
        CFTypeRef appID = SRLCopySelfEntitlement(CFSTR("application-identifier"));
        if (appID) {
            if (CFGetTypeID(appID) == CFStringGetTypeID() && SRLIsUsableAccessGroup((id)appID)) {
                found = [(NSString *)appID copy];
            }
            CFRelease(appID);
        }
    }
    return found;
}

static NSString *SRLResolvedKeychainAccessGroup(void) {
    os_unfair_lock_lock(&gAGLock);
    if (gResolvedAG) {
        NSString *cached = [[gResolvedAG retain] autorelease];
        os_unfair_lock_unlock(&gAGLock);
        return cached;
    }
    os_unfair_lock_unlock(&gAGLock);

    // Probe first: it matches what SecItem hooks (MessengerPlus / FBSideloadfix) actually store under.
    NSString *found = nil;
    {
        @autoreleasepool {
            NSDictionary *searchQuery = @{
                (id)kSecClass: (id)kSecClassGenericPassword,
                (id)kSecAttrService: kSRLServiceAGProbe,
                (id)kSecAttrAccount: @"probe",
                (id)kSecReturnAttributes: @YES,
            };
            CFTypeRef result = NULL;
            OSStatus status = SecItemCopyMatching((CFDictionaryRef)searchQuery, &result);
            if (status == errSecItemNotFound) {
                if (result) {
                    CFRelease(result);
                    result = NULL;
                }
                NSDictionary *addQuery = @{
                    (id)kSecClass: (id)kSecClassGenericPassword,
                    (id)kSecAttrService: kSRLServiceAGProbe,
                    (id)kSecAttrAccount: @"probe",
                    (id)kSecAttrAccessible: (id)kSecAttrAccessibleAfterFirstUnlock,
                    (id)kSecReturnAttributes: @YES,
                };
                status = SecItemAdd((CFDictionaryRef)addQuery, &result);
            }
            if (status == errSecSuccess && result && CFGetTypeID(result) == CFDictionaryGetTypeID()) {
                id ag = [(NSDictionary *)result objectForKey:(id)kSecAttrAccessGroup];
                if (SRLIsUsableAccessGroup(ag)) {
                    found = [(NSString *)ag copy];
                }
            }
            if (result) CFRelease(result);
        }
    }

    if (found) {
        os_unfair_lock_lock(&gAGLock);
        BOOL isNew = (gResolvedAG == nil);
        if (isNew) gResolvedAG = [found retain];
        NSString *ret = [[gResolvedAG retain] autorelease];
        os_unfair_lock_unlock(&gAGLock);
        if (isNew) SRLLog(@"keychain access group resolved by probe: %@", ret);
        [found release];
        return ret;
    }
    // Probe failed (locked keychain on BFU / respring): use the entitlement without caching so the probe retries later.
    NSString *fallback = [SRLCopyEntitlementAccessGroup() autorelease];
    static BOOL loggedFallback = NO;
    if (!loggedFallback) {
        loggedFallback = YES;
        SRLLog(@"keychain probe failed (locked?); using entitlement group %@ until unlock", fallback ?: @"<none>");
    }
    return fallback;
}

static BOOL SRLProcessHoldsKeychainGroup(NSString *ag) {
    if (![ag isKindOfClass:[NSString class]] || [ag length] == 0) return NO;
    os_unfair_lock_lock(&gAGLock);
    BOOL matchesResolved = (gResolvedAG != nil && [gResolvedAG isEqualToString:ag]);
    os_unfair_lock_unlock(&gAGLock);
    if (matchesResolved) return YES;

    static NSSet *exactGroups = nil;
    static NSArray *wildcardPrefixes = nil;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{
        NSMutableSet *exact = [[NSMutableSet alloc] init];
        NSMutableArray *prefixes = [[NSMutableArray alloc] init];
        void (^recordGroup)(id) = ^(id val) {
            if (![val isKindOfClass:[NSString class]] || [(NSString *)val length] == 0) return;
            NSString *s = (NSString *)val;
            if ([s hasSuffix:@"*"]) {
                [prefixes addObject:[s substringToIndex:[s length] - 1]];
            } else {
                [exact addObject:s];
            }
        };
        CFTypeRef kag = SRLCopySelfEntitlement(CFSTR("keychain-access-groups"));
        if (kag) {
            if (CFGetTypeID(kag) == CFArrayGetTypeID()) {
                for (id item in (NSArray *)kag) recordGroup(item);
            }
            CFRelease(kag);
        }
        CFTypeRef appID = SRLCopySelfEntitlement(CFSTR("application-identifier"));
        if (appID) {
            if (CFGetTypeID(appID) == CFStringGetTypeID()) recordGroup((id)appID);
            CFRelease(appID);
        }
        CFTypeRef appGroups = SRLCopySelfEntitlement(CFSTR("com.apple.security.application-groups"));
        if (appGroups) {
            if (CFGetTypeID(appGroups) == CFArrayGetTypeID()) {
                for (id item in (NSArray *)appGroups) recordGroup(item);
            }
            CFRelease(appGroups);
        }
        exactGroups = exact;
        wildcardPrefixes = prefixes;
    });

    if ([exactGroups containsObject:ag]) return YES;
    for (NSString *prefix in wildcardPrefixes) {
        if ([ag hasPrefix:prefix]) return YES;
    }
    return NO;
}

static NSString *SRLNormalizeAccessGroup(id ag) {
    BOOL isStr = [ag isKindOfClass:[NSString class]] && [(NSString *)ag length] > 0;
    BOOL needsFix = !isStr ||
                    [(NSString *)ag hasPrefix:@"T84QZS65DQ."] ||
                    !SRLProcessHoldsKeychainGroup((NSString *)ag);
    if (!needsFix) return (NSString *)ag;
    NSString *probed = SRLResolvedKeychainAccessGroup();
    if ([probed length] > 0) return probed;
    return isStr ? (NSString *)ag : nil;
}

static id SRLResolveAccessGroupHook(id self, SEL _cmd, NoArgObjIMP orig) {
    id ag = orig ? orig(self, _cmd) : nil;
    return SRLNormalizeAccessGroup(ag);
}

static BOOL SRLIsAfterFirstUnlockCFAttr(const void *attr) {
    if (!attr) return NO;
    return CFEqual(attr, kSecAttrAccessibleAfterFirstUnlock) ||
           CFEqual(attr, kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly);
}

// Returns a +1 retained copy with AfterFirstUnlock accessibility when needed, or nil if unchanged.
static id SRLCopyItemWithAfterFirstUnlock(id item, BOOL isFB) {
    if (!item) return nil;
    SEL attrSel = sel_registerName("accessibleAttr");
    SEL copySel = sel_registerName("copyWithAccessibleAttr:");
    if (![item respondsToSelector:attrSel] || ![item respondsToSelector:copySel]) return nil;
    if (isFB) {
        const void *curAttr = ((const void *(*)(id, SEL))objc_msgSend)(item, attrSel);
        if (SRLIsAfterFirstUnlockCFAttr(curAttr)) return nil;
        return ((id (*)(id, SEL, const void *))objc_msgSend)(item, copySel, (const void *)kSecAttrAccessibleAfterFirstUnlock);
    }
    id curAttr = ((id (*)(id, SEL))objc_msgSend)(item, attrSel);
    if (SRLIsAfterFirstUnlockCFAttr((const void *)curAttr)) return nil;
    return ((id (*)(id, SEL, id))objc_msgSend)(item, copySel, (id)kSecAttrAccessibleAfterFirstUnlock);
}

static NSString *SRLExtractLoginUUIDFromItem(id item) {
    if (!item) return nil;
    SEL genSel = sel_registerName("genericData");
    if (![item respondsToSelector:genSel]) return nil;
    id gen = ((id (*)(id, SEL))objc_msgSend)(item, genSel);
    if (![gen isKindOfClass:[NSDictionary class]]) return nil;
    id u = [(NSDictionary *)gen objectForKey:kSRLKeyLoginUUID];
    return ([u isKindOfClass:[NSString class]] && [(NSString *)u length] > 0) ? (NSString *)u : nil;
}

static void SRLVaultSaveUUIDForKey(NSString *vaultKey, NSString *uuid) {
    if (![uuid isKindOfClass:[NSString class]] || [uuid length] == 0) return;
    NSString *uuidCopy = [uuid copy];
    NSString *keyCopy = [vaultKey copy];
    dispatch_sync(SRLVaultQueue(), ^{
        @autoreleasepool {
            NSMutableDictionary *vault = SRLLoadVaultLocked();
            id cur = [vault objectForKey:keyCopy];
            if (![cur isKindOfClass:[NSString class]] || ![(NSString *)cur isEqualToString:uuidCopy]) {
                [vault setObject:uuidCopy forKey:keyCopy];
                SRLPersistVaultLocked(vault);
            }
        }
    });
    [uuidCopy release];
    [keyCopy release];
}

static void SRLVaultClearUUIDForKey(NSString *vaultKey) {
    if ([vaultKey length] == 0) return;
    NSString *keyCopy = [vaultKey copy];
    dispatch_sync(SRLVaultQueue(), ^{
        @autoreleasepool {
            NSMutableDictionary *vault = SRLLoadVaultLocked();
            if ([vault objectForKey:keyCopy]) {
                [vault removeObjectForKey:keyCopy];
                SRLPersistVaultLocked(vault);
            }
        }
    });
    [keyCopy release];
}

static void SRLWriteUUIDToDefaultsObject(NSUserDefaults *ud, NSString *uuid, NSString *key) {
    if (!ud || [uuid length] == 0 || [key length] == 0) return;
    BOOL prev = tInUDHook;
    tInUDHook = YES;
    id cur = gOrigUDObjectForKey ? gOrigUDObjectForKey(ud, sel_registerName("objectForKey:"), key) : [ud objectForKey:key];
    // Skip the write + synchronize IPC when the value is already correct (this runs on every keychain load).
    if (![cur isKindOfClass:[NSString class]] || ![(NSString *)cur isEqualToString:uuid]) {
        if (gOrigUDSetObjectForKey) {
            gOrigUDSetObjectForKey(ud, sel_registerName("setObject:forKey:"), uuid, key);
        } else {
            [ud setObject:uuid forKey:key];
        }
        [ud synchronize];
    }
    tInUDHook = prev;
}

static void SRLSyncLoginUUIDToDefaults(NSString *uuid, BOOL isFB) {
    if (![uuid isKindOfClass:[NSString class]] || [uuid length] == 0) return;
    SRLSetAuthoritativeLoginUUID(uuid, isFB);
    SRLVaultSaveUUIDForKey(isFB ? @"fbLoginUUID" : @"loginUUID", uuid);
    NSString *udKey = isFB ? kSRLKeyLoginUUID : kSRLDefaultsUUIDKey;
    SRLWriteUUIDToDefaultsObject([NSUserDefaults standardUserDefaults], uuid, udKey);
    NSUserDefaults *observed = SRLCopyObservedDefaults(isFB);
    if (observed) {
        SRLWriteUUIDToDefaultsObject(observed, uuid, udKey);
    }
}

static NSString *SRLVaultGetUUIDForKey(NSString *vaultKey, NSString *fallbackBucket, NSString *fallbackSvc) {
    __block NSString *result = nil;
    NSString *keyCopy = [vaultKey copy];
    NSString *bucketCopy = [fallbackBucket copy];
    NSString *svcCopy = [fallbackSvc copy];
    dispatch_sync(SRLVaultQueue(), ^{
        @autoreleasepool {
            NSMutableDictionary *vault = SRLLoadVaultLocked();
            id u = [vault objectForKey:keyCopy];
            if ([u isKindOfClass:[NSString class]] && [(NSString *)u length] > 0) {
                result = [(NSString *)u copy];
                return;
            }
            if (bucketCopy && svcCopy) {
                NSDictionary *items = [vault objectForKey:bucketCopy];
                NSDictionary *entry = [items isKindOfClass:[NSDictionary class]] ? [items objectForKey:svcCopy] : nil;
                NSDictionary *gen = [entry isKindOfClass:[NSDictionary class]] ? [entry objectForKey:@"genericData"] : nil;
                id fbUUID = [gen isKindOfClass:[NSDictionary class]] ? [gen objectForKey:kSRLKeyLoginUUID] : nil;
                if ([fbUUID isKindOfClass:[NSString class]] && [(NSString *)fbUUID length] > 0) {
                    result = [(NSString *)fbUUID copy];
                }
            }
        }
    });
    [keyCopy release];
    [bucketCopy release];
    [svcCopy release];
    return [result autorelease];
}

static BOOL SRLVaultHasActiveSessionForApp(BOOL isFB) {
    __block BOOL has = NO;
    dispatch_sync(SRLVaultQueue(), ^{
        @autoreleasepool {
            NSMutableDictionary *vault = SRLLoadVaultLocked();
            if (gVaultDiskWasLocked) {
                has = YES;
                return;
            }
            if (!isFB) {
                NSDictionary *lsItems = [vault objectForKey:@"lsItems"];
                if ([lsItems isKindOfClass:[NSDictionary class]] && [lsItems objectForKey:kSRLServiceMessenger]) {
                    has = YES;
                    return;
                }
                id lsActive = [vault objectForKey:@"lsActiveUID"];
                if ([lsActive isKindOfClass:[NSString class]] && [(NSString *)lsActive length] > 0) {
                    NSDictionary *lsByUser = [vault objectForKey:@"lsByUser"];
                    NSDictionary *perUser = [lsByUser isKindOfClass:[NSDictionary class]] ? [lsByUser objectForKey:kSRLServiceMessenger] : nil;
                    if ([perUser isKindOfClass:[NSDictionary class]] && [perUser objectForKey:lsActive]) {
                        has = YES;
                        return;
                    }
                }
                NSArray *fxItems = [vault objectForKey:@"fxItems"];
                if ([fxItems isKindOfClass:[NSArray class]] && [fxItems count] > 0) {
                    has = YES;
                }
            } else {
                NSDictionary *fbItems = [vault objectForKey:@"fbItems"];
                if ([fbItems isKindOfClass:[NSDictionary class]]) {
                    for (id k in fbItems) {
                        if ([k isKindOfClass:[NSString class]] && SRLIsPrimarySessionServiceID((NSString *)k)) {
                            has = YES;
                            return;
                        }
                    }
                }
                id fbActive = [vault objectForKey:@"fbActiveUID"];
                if ([fbActive isKindOfClass:[NSString class]] && [(NSString *)fbActive length] > 0) {
                    NSDictionary *fbByUser = [vault objectForKey:@"fbByUser"];
                    if ([fbByUser isKindOfClass:[NSDictionary class]]) {
                        for (id k in fbByUser) {
                            if ([k isKindOfClass:[NSString class]] && SRLIsPrimarySessionServiceID((NSString *)k)) {
                                NSDictionary *perUser = [fbByUser objectForKey:k];
                                if ([perUser isKindOfClass:[NSDictionary class]] && [perUser objectForKey:fbActive]) {
                                    has = YES;
                                    return;
                                }
                            }
                        }
                    }
                }
                NSArray *fxItems = [vault objectForKey:@"fxItems"];
                if ([fxItems isKindOfClass:[NSArray class]]) {
                    for (id obj in fxItems) {
                        if (![obj isKindOfClass:[NSDictionary class]]) continue;
                        id appSrc = [(NSDictionary *)obj objectForKey:@"appSource"];
                        if ([appSrc isKindOfClass:[NSNumber class]]) {
                            NSInteger v = [(NSNumber *)appSrc integerValue];
                            if (v == 0 || v == 1) {
                                has = YES;
                                return;
                            }
                        }
                    }
                }
            }
        }
    });
    return has;
}

static NSDictionary *SRLMergeDeviceEncKeyEntry(NSDictionary *existing, NSDictionary *incoming) {
    if (![existing isKindOfClass:[NSDictionary class]] || ![incoming isKindOfClass:[NSDictionary class]]) {
        return incoming;
    }
    NSDictionary *oldGen = [existing objectForKey:@"genericData"];
    NSDictionary *newGen = [incoming objectForKey:@"genericData"];
    if (![oldGen isKindOfClass:[NSDictionary class]]) {
        return incoming;
    }
    NSMutableDictionary *mergedGen = [newGen isKindOfClass:[NSDictionary class]]
        ? [NSMutableDictionary dictionaryWithDictionary:newGen]
        : [NSMutableDictionary dictionary];
    BOOL modified = NO;

    id oldSingle = [oldGen objectForKey:kSRLKeyDeviceEncKeySingle];
    id newSingle = [mergedGen objectForKey:kSRLKeyDeviceEncKeySingle];
    if ([oldSingle isKindOfClass:[NSString class]] && [(NSString *)oldSingle length] > 0 &&
        (![newSingle isKindOfClass:[NSString class]] || [(NSString *)newSingle length] == 0)) {
        [mergedGen setObject:oldSingle forKey:kSRLKeyDeviceEncKeySingle];
        modified = YES;
    }

    NSDictionary *oldKeys = [oldGen objectForKey:kSRLKeyDeviceEncKeysDict];
    if ([oldKeys isKindOfClass:[NSDictionary class]] && [oldKeys count] > 0) {
        NSMutableDictionary *mergedKeys = [NSMutableDictionary dictionaryWithDictionary:oldKeys];
        NSDictionary *newKeys = [mergedGen objectForKey:kSRLKeyDeviceEncKeysDict];
        if ([newKeys isKindOfClass:[NSDictionary class]]) {
            [mergedKeys addEntriesFromDictionary:newKeys];
        }
        [mergedGen setObject:mergedKeys forKey:kSRLKeyDeviceEncKeysDict];
        modified = YES;
    }

    if (!modified) return incoming;
    NSMutableDictionary *mergedEntry = [NSMutableDictionary dictionaryWithDictionary:incoming];
    [mergedEntry setObject:mergedGen forKey:@"genericData"];
    return mergedEntry;
}

// Returns +0 autoreleased blank template LSKeychainItem or FBKeychainItem for updateItem: blocks.
static id SRLCreateBlankKeychainItem(NSString *svc, NSString *ctrlUID, BOOL isFB) {
    if (![svc isKindOfClass:[NSString class]] || [svc length] == 0) return nil;
    Class itemCls = objc_getClass(isFB ? "FBKeychainItem" : "LSKeychainItem");
    if (!itemCls) return nil;
    id inst = nil;
    if (isFB) {
        SEL initSel = sel_registerName("initWithServiceID:userID:secretValue:accessibleAttr:synchronizableAttr:genericData:");
        inst = ((id (*)(id, SEL, id, id, id, const void *, const void *, id))objc_msgSend)(
            [itemCls alloc], initSel,
            svc, ctrlUID, nil, (const void *)kSecAttrAccessibleAfterFirstUnlock, (const void *)kCFBooleanFalse, nil
        );
    } else {
        SEL initSel = sel_registerName("initWithServiceID:userID:secretValue:accessibleAttr:isSynchronizable:genericData:");
        inst = ((id (*)(id, SEL, id, id, id, id, BOOL, id))objc_msgSend)(
            [itemCls alloc], initSel,
            svc, ctrlUID, nil, (id)kSecAttrAccessibleAfterFirstUnlock, NO, nil
        );
    }
    return [inst autorelease];
}

// Returns +0 autoreleased merged DeviceEncryptionKeys defaults map, persisting changes immediately.
static NSDictionary *SRLVaultMergeDeviceEncKeysDefaults(NSDictionary *incoming, BOOL replaceAll) {
    if (gIsAppExtension || ![incoming isKindOfClass:[NSDictionary class]]) return nil;
    NSMutableDictionary *clean = [[NSMutableDictionary alloc] initWithCapacity:[incoming count]];
    for (id k in incoming) {
        if (![k isKindOfClass:[NSString class]] || [(NSString *)k length] == 0) continue;
        id v = [incoming objectForKey:k];
        if ([v isKindOfClass:[NSData class]] && [(NSData *)v length] > 0) {
            [clean setObject:v forKey:k];
        }
    }
    if ([clean count] == 0) {
        [clean release];
        return nil;
    }
    __block NSDictionary *result = nil;
    dispatch_sync(SRLVaultQueue(), ^{
        @autoreleasepool {
            NSMutableDictionary *vault = SRLLoadVaultLocked();
            NSDictionary *existing = [vault objectForKey:@"deviceEncKeysDefaults"];
            NSMutableDictionary *merged = (!replaceAll && [existing isKindOfClass:[NSDictionary class]])
                ? [NSMutableDictionary dictionaryWithDictionary:existing]
                : [NSMutableDictionary dictionaryWithCapacity:[clean count]];
            [merged addEntriesFromDictionary:clean];
            if (![existing isKindOfClass:[NSDictionary class]] || ![existing isEqualToDictionary:merged]) {
                [vault setObject:merged forKey:@"deviceEncKeysDefaults"];
                gVaultDirty = YES;
                SRLFlushVaultLocked();
            }
            result = [merged copy];
        }
    });
    [clean release];
    return [result autorelease];
}

// Returns +0 autoreleased DeviceEncryptionKeys defaults map from vault, or nil.
static NSDictionary *SRLVaultCopyDeviceEncKeysDefaults(void) {
    __block NSDictionary *result = nil;
    dispatch_sync(SRLVaultQueue(), ^{
        @autoreleasepool {
            id stored = [SRLLoadVaultLocked() objectForKey:@"deviceEncKeysDefaults"];
            if ([stored isKindOfClass:[NSDictionary class]] && [(NSDictionary *)stored count] > 0) {
                result = [(NSDictionary *)stored copy];
            }
        }
    });
    return [result autorelease];
}

static id SRLInstantiateKeychainItemFromEntry(NSString *svc, NSDictionary *entry, BOOL isFB) {
    if (![svc isKindOfClass:[NSString class]] || ![entry isKindOfClass:[NSDictionary class]]) return nil;
    Class itemCls = objc_getClass(isFB ? "FBKeychainItem" : "LSKeychainItem");
    if (!itemCls) return nil;

    NSString *uid = [[entry objectForKey:@"userID"] isKindOfClass:[NSString class]] ? [entry objectForKey:@"userID"] : nil;
    NSString *sec = [[entry objectForKey:@"secretValue"] isKindOfClass:[NSString class]] ? [entry objectForKey:@"secretValue"] : nil;
    NSDictionary *gen = [[entry objectForKey:@"genericData"] isKindOfClass:[NSDictionary class]] ? [entry objectForKey:@"genericData"] : nil;

    id inst = nil;
    if (isFB) {
        id syncObj = [entry objectForKey:@"syncBool"];
        const void *syncAttr = [syncObj isKindOfClass:[NSNumber class]]
            ? ([(NSNumber *)syncObj boolValue] ? kCFBooleanTrue : kCFBooleanFalse)
            : NULL;
        SEL initSel = sel_registerName("initWithServiceID:userID:secretValue:accessibleAttr:synchronizableAttr:genericData:");
        inst = ((id (*)(id, SEL, id, id, id, const void *, const void *, id))objc_msgSend)(
            [itemCls alloc], initSel,
            svc, uid, sec, (const void *)kSecAttrAccessibleAfterFirstUnlock, syncAttr, gen
        );
    } else {
        BOOL sync = [[entry objectForKey:@"isSynchronizable"] isKindOfClass:[NSNumber class]] ? [[entry objectForKey:@"isSynchronizable"] boolValue] : NO;
        SEL initSel = sel_registerName("initWithServiceID:userID:secretValue:accessibleAttr:isSynchronizable:genericData:");
        inst = ((id (*)(id, SEL, id, id, id, id, BOOL, id))objc_msgSend)(
            [itemCls alloc], initSel,
            svc, uid, sec, (id)kSecAttrAccessibleAfterFirstUnlock, sync, gen
        );
    }
    return [inst autorelease];
}

static void SRLVaultSaveKeychainItem(NSString *svc, NSString *ctrlUID, id item, BOOL isFB) {
    if (gIsAppExtension || !SRLIsValidKeychainItem(svc, item, isFB)) return;
    id uid = ((id (*)(id, SEL))objc_msgSend)(item, sel_registerName("userID"));
    id sec = ((id (*)(id, SEL))objc_msgSend)(item, sel_registerName("secretValue"));
    id gen = ((id (*)(id, SEL))objc_msgSend)(item, sel_registerName("genericData"));

    NSMutableDictionary *entry = [[NSMutableDictionary alloc] initWithCapacity:4];
    if ([uid isKindOfClass:[NSString class]]) [entry setObject:uid forKey:@"userID"];
    if ([sec isKindOfClass:[NSString class]]) [entry setObject:sec forKey:@"secretValue"];
    if (isFB) {
        const void *syncAttr = ((const void *(*)(id, SEL))objc_msgSend)(item, sel_registerName("synchronizableAttr"));
        if (syncAttr) {
            if (CFEqual(syncAttr, kCFBooleanTrue)) [entry setObject:@YES forKey:@"syncBool"];
            else if (CFEqual(syncAttr, kCFBooleanFalse)) [entry setObject:@NO forKey:@"syncBool"];
        }
    } else {
        BOOL sync = ((BOOL (*)(id, SEL))objc_msgSend)(item, sel_registerName("isSynchronizable"));
        [entry setObject:@(sync) forKey:@"isSynchronizable"];
    }
    id cleanGen = SRLSanitizePlistObject(gen, 0);
    if ([cleanGen isKindOfClass:[NSDictionary class]]) {
        [entry setObject:cleanGen forKey:@"genericData"];
    }

    NSString *itemUID = ([uid isKindOfClass:[NSString class]] && [(NSString *)uid length] > 0 && ![(NSString *)uid isEqualToString:@"0"])
        ? (NSString *)uid
        : nil;
    if (!itemUID && isFB && [cleanGen isKindOfClass:[NSDictionary class]]) {
        id pUid = [(NSDictionary *)cleanGen objectForKey:kSRLKeyFBProfileFBID];
        if ([pUid isKindOfClass:[NSString class]] && [(NSString *)pUid length] > 0 && ![(NSString *)pUid isEqualToString:@"0"]) {
            itemUID = (NSString *)pUid;
        }
    }
    NSString *effectiveUID = ([ctrlUID isKindOfClass:[NSString class]] && [ctrlUID length] > 0) ? ctrlUID : itemUID;
    BOOL isPrimaryDefault = SRLIsPrimarySessionServiceID(svc) && ([ctrlUID length] == 0);
    BOOL isDEK = [svc isEqualToString:kSRLServiceDeviceEncKey];

    NSString *discoveredUUID = nil;
    if (isPrimaryDefault && [cleanGen isKindOfClass:[NSDictionary class]]) {
        id u = [(NSDictionary *)cleanGen objectForKey:kSRLKeyLoginUUID];
        if ([u isKindOfClass:[NSString class]] && [(NSString *)u length] > 0) {
            discoveredUUID = [(NSString *)u copy];
        }
    }

    NSString *bucket = isFB ? @"fbItems" : @"lsItems";
    NSString *byUserBucket = isFB ? @"fbByUser" : @"lsByUser";
    NSString *activeUIDKey = isFB ? @"fbActiveUID" : @"lsActiveUID";
    NSString *uuidVaultKey = isFB ? @"fbLoginUUID" : @"loginUUID";
    NSString *svcCopy = [svc copy];
    NSString *ctrlUIDCopy = [ctrlUID copy];
    NSString *effUIDCopy = [effectiveUID copy];

    dispatch_sync(SRLVaultQueue(), ^{
        @autoreleasepool {
            NSMutableDictionary *vault = SRLLoadVaultLocked();
            BOOL changed = NO;

            if ([ctrlUIDCopy length] == 0) {
                NSMutableDictionary *itemsDict = [vault objectForKey:bucket];
                if (![itemsDict isKindOfClass:[NSMutableDictionary class]]) {
                    itemsDict = [itemsDict isKindOfClass:[NSDictionary class]]
                        ? [[itemsDict mutableCopy] autorelease]
                        : [NSMutableDictionary dictionary];
                    [vault setObject:itemsDict forKey:bucket];
                }
                NSDictionary *existing = [itemsDict objectForKey:svcCopy];
                NSDictionary *finalEntry = isDEK ? SRLMergeDeviceEncKeyEntry(existing, entry) : entry;
                if (![existing isKindOfClass:[NSDictionary class]] || ![existing isEqualToDictionary:finalEntry]) {
                    [itemsDict setObject:finalEntry forKey:svcCopy];
                    changed = YES;
                }
            }

            if ([effUIDCopy length] > 0) {
                NSMutableDictionary *byUser = [vault objectForKey:byUserBucket];
                if (![byUser isKindOfClass:[NSMutableDictionary class]]) {
                    byUser = [byUser isKindOfClass:[NSDictionary class]]
                        ? [[byUser mutableCopy] autorelease]
                        : [NSMutableDictionary dictionary];
                    [vault setObject:byUser forKey:byUserBucket];
                }
                NSMutableDictionary *perSvc = [byUser objectForKey:svcCopy];
                if (![perSvc isKindOfClass:[NSMutableDictionary class]]) {
                    perSvc = [perSvc isKindOfClass:[NSDictionary class]]
                        ? [[perSvc mutableCopy] autorelease]
                        : [NSMutableDictionary dictionary];
                    [byUser setObject:perSvc forKey:svcCopy];
                }
                NSDictionary *existingU = [perSvc objectForKey:effUIDCopy];
                NSDictionary *finalU = isDEK ? SRLMergeDeviceEncKeyEntry(existingU, entry) : entry;
                if (![existingU isKindOfClass:[NSDictionary class]] || ![existingU isEqualToDictionary:finalU]) {
                    [perSvc setObject:finalU forKey:effUIDCopy];
                    changed = YES;
                }
            }

            if (isPrimaryDefault) {
                if ([effUIDCopy length] > 0) {
                    id curActive = [vault objectForKey:activeUIDKey];
                    if (![curActive isKindOfClass:[NSString class]] || ![(NSString *)curActive isEqualToString:effUIDCopy]) {
                        [vault setObject:effUIDCopy forKey:activeUIDKey];
                        changed = YES;
                    }
                }
                if (discoveredUUID) {
                    id curUUID = [vault objectForKey:uuidVaultKey];
                    if (![curUUID isKindOfClass:[NSString class]] || ![(NSString *)curUUID isEqualToString:discoveredUUID]) {
                        [vault setObject:discoveredUUID forKey:uuidVaultKey];
                        changed = YES;
                    }
                }
            }

            if (changed) {
                if (SRLIsPermanentProtectedServiceID(svcCopy)) {
                    gVaultDirty = YES;
                    SRLFlushVaultLocked();
                } else {
                    SRLPersistVaultLocked(vault);
                }
            }
        }
    });

    if (isPrimaryDefault && discoveredUUID && !SRLIsSessionTeardownAllowed()) {
        SRLSyncLoginUUIDToDefaults(discoveredUUID, isFB);
    }

    [svcCopy release];
    [ctrlUIDCopy release];
    [effUIDCopy release];
    [discoveredUUID release];
    [entry release];
}

// Returns +0 autoreleased LSKeychainItem or FBKeychainItem, or nil.
static id SRLVaultRestoreKeychainItem(NSString *svc, NSString *ctrlUID, BOOL isFB) {
    if (!SRLIsVaultedServiceID(svc)) return nil;
    __block NSDictionary *entry = nil;
    NSString *bucket = isFB ? @"fbItems" : @"lsItems";
    NSString *byUserBucket = isFB ? @"fbByUser" : @"lsByUser";
    NSString *activeUIDKey = isFB ? @"fbActiveUID" : @"lsActiveUID";
    NSString *svcCopy = [svc copy];
    NSString *ctrlUIDCopy = [ctrlUID copy];
    BOOL isPrimary = SRLIsPrimarySessionServiceID(svc);
    BOOL isDEK = [svc isEqualToString:kSRLServiceDeviceEncKey];

    dispatch_sync(SRLVaultQueue(), ^{
        @autoreleasepool {
            NSMutableDictionary *vault = SRLLoadVaultLocked();
            NSDictionary *itemsDict = [vault objectForKey:bucket];
            NSDictionary *byUser = [vault objectForKey:byUserBucket];
            NSDictionary *perSvc = [byUser isKindOfClass:[NSDictionary class]] ? [byUser objectForKey:svcCopy] : nil;

            id found = nil;
            BOOL isPerUserCrypto = isDEK || [svcCopy isEqualToString:kSRLServiceUserCrypto];
            id activeUID = [vault objectForKey:activeUIDKey];
            if ([ctrlUIDCopy length] > 0) {
                if ([perSvc isKindOfClass:[NSDictionary class]]) {
                    found = [perSvc objectForKey:ctrlUIDCopy];
                }
                if (!found && [itemsDict isKindOfClass:[NSDictionary class]]) {
                    NSDictionary *cand = [itemsDict objectForKey:svcCopy];
                    if ([cand isKindOfClass:[NSDictionary class]]) {
                        id candUID = [cand objectForKey:@"userID"];
                        if ([candUID isKindOfClass:[NSString class]] && [(NSString *)candUID isEqualToString:ctrlUIDCopy]) {
                            found = cand;
                        } else if (isDEK) {
                            NSDictionary *gen = [cand objectForKey:@"genericData"];
                            NSDictionary *keys = [gen isKindOfClass:[NSDictionary class]] ? [gen objectForKey:kSRLKeyDeviceEncKeysDict] : nil;
                            if ([keys isKindOfClass:[NSDictionary class]] && [keys objectForKey:ctrlUIDCopy]) {
                                found = cand;
                            } else {
                                id single = [gen isKindOfClass:[NSDictionary class]] ? [gen objectForKey:kSRLKeyDeviceEncKeySingle] : nil;
                                BOOL candHasNoUID = ![candUID isKindOfClass:[NSString class]] || [(NSString *)candUID length] == 0;
                                BOOL activeMatches = ![activeUID isKindOfClass:[NSString class]] || [(NSString *)activeUID length] == 0 ||
                                                     [(NSString *)activeUID isEqualToString:ctrlUIDCopy];
                                if (candHasNoUID && activeMatches && [single isKindOfClass:[NSString class]] && [(NSString *)single length] > 0) {
                                    found = cand;
                                }
                            }
                        }
                    }
                }
            } else {
                if ((isPrimary || isPerUserCrypto) &&
                    [activeUID isKindOfClass:[NSString class]] && [(NSString *)activeUID length] > 0 &&
                    [perSvc isKindOfClass:[NSDictionary class]]) {
                    found = [perSvc objectForKey:activeUID];
                }
                if (!found && isPerUserCrypto && [perSvc isKindOfClass:[NSDictionary class]] && [perSvc count] == 1) {
                    found = [[perSvc allValues] firstObject];
                }
                if (!found && [itemsDict isKindOfClass:[NSDictionary class]]) {
                    found = [itemsDict objectForKey:svcCopy];
                }
            }

            if ([found isKindOfClass:[NSDictionary class]]) {
                entry = [found copy];
            }
        }
    });

    [svcCopy release];
    [ctrlUIDCopy release];
    if (!entry) return nil;
    id inst = SRLInstantiateKeychainItemFromEntry(svc, entry, isFB);
    [entry release];
    return inst;
}

// Returns +0 autoreleased NSDictionary<NSString *, LSKeychainItem *> * or nil.
static NSDictionary *SRLVaultRestoreAllLSItemsForService(NSString *svc) {
    if (!SRLIsVaultedServiceID(svc)) return nil;
    __block NSDictionary *entriesByUID = nil;
    NSString *svcCopy = [svc copy];
    dispatch_sync(SRLVaultQueue(), ^{
        @autoreleasepool {
            NSMutableDictionary *vault = SRLLoadVaultLocked();
            NSDictionary *byUser = [vault objectForKey:@"lsByUser"];
            NSDictionary *perSvc = [byUser isKindOfClass:[NSDictionary class]] ? [byUser objectForKey:svcCopy] : nil;
            if ([perSvc isKindOfClass:[NSDictionary class]] && [perSvc count] > 0) {
                entriesByUID = [perSvc copy];
            }
        }
    });
    [svcCopy release];
    if (!entriesByUID) return nil;

    NSMutableDictionary *restored = [NSMutableDictionary dictionaryWithCapacity:[entriesByUID count]];
    for (id uidKey in entriesByUID) {
        if (![uidKey isKindOfClass:[NSString class]] || [(NSString *)uidKey length] == 0) continue;
        id entry = [entriesByUID objectForKey:uidKey];
        id inst = SRLInstantiateKeychainItemFromEntry(svc, entry, NO);
        if (inst) {
            [restored setObject:inst forKey:(NSString *)uidKey];
        }
    }
    [entriesByUID release];
    return [restored count] > 0 ? restored : nil;
}

static void SRLVaultRemoveKeychainItem(NSString *svc, NSString *ctrlUID, BOOL isFB) {
    if (!SRLIsVaultedServiceID(svc) || SRLIsPermanentProtectedServiceID(svc)) return;
    NSString *bucket = isFB ? @"fbItems" : @"lsItems";
    NSString *byUserBucket = isFB ? @"fbByUser" : @"lsByUser";
    NSString *svcCopy = [svc copy];
    NSString *ctrlUIDCopy = [ctrlUID copy];

    dispatch_sync(SRLVaultQueue(), ^{
        @autoreleasepool {
            NSMutableDictionary *vault = SRLLoadVaultLocked();
            BOOL changed = NO;
            if ([ctrlUIDCopy length] > 0) {
                id byUserObj = [vault objectForKey:byUserBucket];
                if ([byUserObj isKindOfClass:[NSMutableDictionary class]]) {
                    id perSvcObj = [(NSMutableDictionary *)byUserObj objectForKey:svcCopy];
                    if ([perSvcObj isKindOfClass:[NSMutableDictionary class]] &&
                        [(NSMutableDictionary *)perSvcObj objectForKey:ctrlUIDCopy]) {
                        [(NSMutableDictionary *)perSvcObj removeObjectForKey:ctrlUIDCopy];
                        changed = YES;
                    }
                }
            } else {
                id itemsObj = [vault objectForKey:bucket];
                if ([itemsObj isKindOfClass:[NSMutableDictionary class]] &&
                    [(NSMutableDictionary *)itemsObj objectForKey:svcCopy]) {
                    [(NSMutableDictionary *)itemsObj removeObjectForKey:svcCopy];
                    changed = YES;
                }
            }
            if (changed) {
                SRLPersistVaultLocked(vault);
            }
        }
    });

    [svcCopy release];
    [ctrlUIDCopy release];
}

static void SRLVaultUpsertFXItems(NSArray *items) {
    if (gIsAppExtension || ![items isKindOfClass:[NSArray class]] || [items count] == 0) return;
    NSMutableArray *serialized = [[NSMutableArray alloc] initWithCapacity:[items count]];
    NSString *discoveredLSUUID = nil;
    NSString *discoveredFBUUID = nil;

    SEL uidSel = sel_registerName("userID");
    SEL tokSel = sel_registerName("authToken");
    for (id item in items) {
        if (![item respondsToSelector:uidSel] || ![item respondsToSelector:tokSel]) continue;
        id uid = ((id (*)(id, SEL))objc_msgSend)(item, uidSel);
        id tok = ((id (*)(id, SEL))objc_msgSend)(item, tokSel);
        if (![uid isKindOfClass:[NSString class]] || [(NSString *)uid length] == 0 ||
            ![tok isKindOfClass:[NSString class]] || [(NSString *)tok length] == 0) {
            continue;
        }
        NSInteger appSrc = ((NSInteger (*)(id, SEL))objc_msgSend)(item, sel_registerName("appSource"));
        NSInteger credSrc = ((NSInteger (*)(id, SEL))objc_msgSend)(item, sel_registerName("credentialSource"));
        id gen = ((id (*)(id, SEL))objc_msgSend)(item, sel_registerName("genericData"));
        id savedSrc = ((id (*)(id, SEL))objc_msgSend)(item, sel_registerName("savedSource"));

        NSMutableDictionary *d = [NSMutableDictionary dictionaryWithCapacity:6];
        [d setObject:uid forKey:@"userID"];
        [d setObject:tok forKey:@"authToken"];
        [d setObject:@(appSrc) forKey:@"appSource"];
        [d setObject:@(credSrc) forKey:@"credentialSource"];
        id cleanGen = SRLSanitizePlistObject(gen, 0);
        if ([cleanGen isKindOfClass:[NSDictionary class]]) {
            [d setObject:cleanGen forKey:@"genericData"];
            id u = [(NSDictionary *)cleanGen objectForKey:kSRLKeyLoginUUID];
            if ([u isKindOfClass:[NSString class]] && [(NSString *)u length] > 0) {
                if (appSrc == 5 && !discoveredLSUUID) {
                    discoveredLSUUID = [(NSString *)u copy];
                } else if ((appSrc == 0 || appSrc == 1) && !discoveredFBUUID) {
                    discoveredFBUUID = [(NSString *)u copy];
                }
            }
        }
        if ([savedSrc isKindOfClass:[NSString class]] && [(NSString *)savedSrc length] > 0) {
            [d setObject:savedSrc forKey:@"savedSource"];
        }
        [serialized addObject:d];
    }

    if ([serialized count] > 0) {
        dispatch_sync(SRLVaultQueue(), ^{
            @autoreleasepool {
                NSMutableDictionary *vault = SRLLoadVaultLocked();
                BOOL changed = NO;
                NSArray *existing = [vault objectForKey:@"fxItems"];
                if (![existing isKindOfClass:[NSArray class]] || ![existing isEqualToArray:serialized]) {
                    [vault setObject:serialized forKey:@"fxItems"];
                    changed = YES;
                }
                if (discoveredLSUUID) {
                    id curUUID = [vault objectForKey:@"loginUUID"];
                    if (![curUUID isKindOfClass:[NSString class]] || ![(NSString *)curUUID isEqualToString:discoveredLSUUID]) {
                        [vault setObject:discoveredLSUUID forKey:@"loginUUID"];
                        changed = YES;
                    }
                }
                if (discoveredFBUUID) {
                    id curFBUUID = [vault objectForKey:@"fbLoginUUID"];
                    if (![curFBUUID isKindOfClass:[NSString class]] || ![(NSString *)curFBUUID isEqualToString:discoveredFBUUID]) {
                        [vault setObject:discoveredFBUUID forKey:@"fbLoginUUID"];
                        changed = YES;
                    }
                }
                if (changed) {
                    SRLPersistVaultLocked(vault);
                }
            }
        });
    }

    if (!SRLIsSessionTeardownAllowed()) {
        if (discoveredLSUUID) SRLSyncLoginUUIDToDefaults(discoveredLSUUID, NO);
        if (discoveredFBUUID) SRLSyncLoginUUIDToDefaults(discoveredFBUUID, YES);
    }

    [discoveredLSUUID release];
    [discoveredFBUUID release];
    [serialized release];
}

// Returns +0 autoreleased NSArray<FXAccountItem *> or nil.
static NSArray *SRLVaultRestoreFXItems(void) {
    __block NSArray *entries = nil;
    dispatch_sync(SRLVaultQueue(), ^{
        @autoreleasepool {
            NSMutableDictionary *vault = SRLLoadVaultLocked();
            id arr = [vault objectForKey:@"fxItems"];
            if ([arr isKindOfClass:[NSArray class]] && [(NSArray *)arr count] > 0) {
                entries = [arr copy];
            }
        }
    });
    if (!entries) return nil;

    Class fxCls = objc_getClass("FXAccountItem");
    if (!fxCls) {
        [entries release];
        return nil;
    }

    NSMutableArray *restored = [NSMutableArray arrayWithCapacity:[entries count]];
    SEL initSel = sel_registerName("initWithUserID:authToken:appSource:credentialSource:");
    SEL joinGenSel = sel_registerName("joinGenericDataWithDict:");
    SEL setSavedSel = sel_registerName("setSavedSource:");

    for (id obj in entries) {
        if (![obj isKindOfClass:[NSDictionary class]]) continue;
        NSDictionary *d = (NSDictionary *)obj;
        NSString *uid = [d objectForKey:@"userID"];
        NSString *tok = [d objectForKey:@"authToken"];
        NSNumber *appSrc = [d objectForKey:@"appSource"];
        NSNumber *credSrc = [d objectForKey:@"credentialSource"];
        if (![uid isKindOfClass:[NSString class]] || [uid length] == 0 ||
            ![tok isKindOfClass:[NSString class]] || [tok length] == 0) {
            continue;
        }
        id item = ((id (*)(id, SEL, id, id, NSInteger, NSInteger))objc_msgSend)(
            [fxCls alloc], initSel,
            uid, tok,
            [appSrc isKindOfClass:[NSNumber class]] ? [appSrc integerValue] : 5,
            [credSrc isKindOfClass:[NSNumber class]] ? [credSrc integerValue] : 0
        );
        if (!item) continue;
        id gen = [d objectForKey:@"genericData"];
        if ([gen isKindOfClass:[NSDictionary class]] && [(NSDictionary *)gen count] > 0) {
            ((void (*)(id, SEL, id))objc_msgSend)(item, joinGenSel, gen);
        }
        id savedSrc = [d objectForKey:@"savedSource"];
        if ([savedSrc isKindOfClass:[NSString class]] && [(NSString *)savedSrc length] > 0) {
            ((void (*)(id, SEL, id))objc_msgSend)(item, setSavedSel, savedSrc);
        }
        [restored addObject:item];
        [item release];
    }

    [entries release];
    return [restored count] > 0 ? restored : nil;
}

static BOOL SRLIsRecoverableKeychainError(NSError *err) {
    NSError *cur = err;
    for (int depth = 0; cur && depth < 4; depth++) {
        if (![cur isKindOfClass:[NSError class]]) break;
        NSInteger code = [cur code];
        if (code == errSecMissingEntitlement || code == errSecInteractionNotAllowed) {
            return YES;
        }
        NSDictionary *info = [cur userInfo];
        id underlying = [info isKindOfClass:[NSDictionary class]] ? [info objectForKey:NSUnderlyingErrorKey] : nil;
        cur = [underlying isKindOfClass:[NSError class]] ? (NSError *)underlying : nil;
    }
    return NO;
}

static NSString *SRLVaultCopyActiveUID(BOOL isFB) {
    __block NSString *uid = nil;
    dispatch_sync(SRLVaultQueue(), ^{
        @autoreleasepool {
            id v = [SRLLoadVaultLocked() objectForKey:(isFB ? @"fbActiveUID" : @"lsActiveUID")];
            if ([v isKindOfClass:[NSString class]] && [(NSString *)v length] > 0) uid = [(NSString *)v copy];
        }
    });
    return [uid autorelease];
}

// A per-user session item of an account that is not the active one: removing it is the user removing a
// saved account (or the app pruning an expired one), never a kick of the current session.
static BOOL SRLIsRemovableSavedAccountItem(NSString *svc, NSString *ctrlUID, BOOL isFB) {
    if ([ctrlUID length] == 0 || !SRLIsSessionScopedServiceID(svc) || SRLIsPermanentProtectedServiceID(svc)) return NO;
    NSString *active = SRLVaultCopyActiveUID(isFB);
    return [active length] > 0 && ![active isEqualToString:ctrlUID];
}

#pragma mark - Part 2: Shared Keychain Controller Helpers (LSKeychainItemController & FBKeychainItemController)

static void SRLAsyncReseedKeychainItem(id controller, id item, BOOL isFB) {
    if (!controller || !item) return;
    BoolObjErrIMP saveIMP = isFB ? gOrigFBSaveItemSync : gOrigLSSaveItemSync;
    if (!saveIMP) return;
    // Dispatch off LSBaseKeychainStore/FBBaseKeychainStore's serial queue to prevent deadlock.
    dispatch_async(dispatch_get_global_queue(QOS_CLASS_UTILITY, 0), ^{
        @autoreleasepool {
            NSError *err = nil;
            saveIMP(controller, sel_registerName("saveItem:error:"), item, &err);
        }
    });
}

static BOOL SRLCanRestoreFromVault(NSString *svc, NSString *ctrlUID) {
    if (SRLIsPermanentProtectedServiceID(svc)) return YES;
    if (!SRLIsSessionTeardownAllowed()) return YES;
    // During an account switch, allow restoring a specific *incoming* saved account's item from vault
    // while never restoring the active default slot or the outgoing account we are leaving.
    if (SRLIsAccountSwitchActive() && [ctrlUID length] > 0) {
        os_unfair_lock_lock(&gLogoutLock);
        BOOL isOutgoing = [gWindowFromUIDs containsObject:ctrlUID];
        os_unfair_lock_unlock(&gLogoutLock);
        return !isOutgoing;
    }
    return NO;
}

static id SRLHandleLoadItemSync(id self, SEL _cmd, NSError **outError, LoadItemSyncIMP orig, BOOL isFB) {
    NSString *svc = SRLKeychainServiceID(self);
    if (!SRLIsVaultedServiceID(svc)) {
        return orig(self, _cmd, outError);
    }
    NSString *ctrlUID = SRLKeychainUserID(self);
    id item = orig(self, _cmd, outError);
    if (SRLIsValidKeychainItem(svc, item, isFB)) {
        SRLVaultSaveKeychainItem(svc, ctrlUID, item, isFB);
        if (SRLIsPrimarySessionServiceID(svc) && [ctrlUID length] == 0 && !SRLIsSessionTeardownAllowed()) {
            NSString *uuid = SRLExtractLoginUUIDFromItem(item);
            if ([uuid length] > 0) SRLSyncLoginUUIDToDefaults(uuid, isFB);
        }
        return item;
    }
    if (SRLCanRestoreFromVault(svc, ctrlUID)) {
        id restored = SRLVaultRestoreKeychainItem(svc, ctrlUID, isFB);
        if (restored) {
            if (outError) *outError = nil;
            if (SRLIsPrimarySessionServiceID(svc) && [ctrlUID length] == 0 && !SRLIsSessionTeardownAllowed()) {
                NSString *uuid = SRLExtractLoginUUIDFromItem(restored);
                if ([uuid length] > 0) SRLSyncLoginUUIDToDefaults(uuid, isFB);
            }
            SRLAsyncReseedKeychainItem(self, restored, isFB);
            SRLLog(@"restored %@ (uid=%@) from vault after empty/invalid keychain load", svc, ctrlUID ?: @"-");
            return restored;
        }
    }
    return item;
}

static void SRLHandleLoadItemAsync(id self, SEL _cmd, id targetQueue, id onSuccess, id onError, KeychainQueueCallbacksIMP orig, BOOL isFB) {
    NSString *svc = SRLKeychainServiceID(self);
    if (!SRLIsVaultedServiceID(svc)) {
        orig(self, _cmd, targetQueue, onSuccess, onError);
        return;
    }
    SRLKeychainLoadSuccess origSuccess = onSuccess ? [(SRLKeychainLoadSuccess)onSuccess copy] : nil;
    SRLKeychainErrorBlock origError = onError ? [(SRLKeychainErrorBlock)onError copy] : nil;
    NSString *svcCopy = [svc copy];
    NSString *ctrlUIDCopy = [SRLKeychainUserID(self) copy];

    SRLKeychainLoadSuccess wrappedSuccess = [^(id item) {
        if (SRLIsValidKeychainItem(svcCopy, item, isFB)) {
            SRLVaultSaveKeychainItem(svcCopy, ctrlUIDCopy, item, isFB);
            if (SRLIsPrimarySessionServiceID(svcCopy) && [ctrlUIDCopy length] == 0 && !SRLIsSessionTeardownAllowed()) {
                NSString *uuid = SRLExtractLoginUUIDFromItem(item);
                if ([uuid length] > 0) SRLSyncLoginUUIDToDefaults(uuid, isFB);
            }
            if (origSuccess) origSuccess(item);
            return;
        }
        if (SRLCanRestoreFromVault(svcCopy, ctrlUIDCopy)) {
            id restored = SRLVaultRestoreKeychainItem(svcCopy, ctrlUIDCopy, isFB);
            if (restored) {
                if (SRLIsPrimarySessionServiceID(svcCopy) && [ctrlUIDCopy length] == 0 && !SRLIsSessionTeardownAllowed()) {
                    NSString *uuid = SRLExtractLoginUUIDFromItem(restored);
                    if ([uuid length] > 0) SRLSyncLoginUUIDToDefaults(uuid, isFB);
                }
                SRLAsyncReseedKeychainItem(self, restored, isFB);
                SRLLog(@"restored %@ (uid=%@) from vault after empty/failed async keychain load", svcCopy, ctrlUIDCopy ?: @"-");
                if (origSuccess) origSuccess(restored);
                return;
            }
        }
        if (origSuccess) origSuccess(item);
    } copy];

    SRLKeychainErrorBlock wrappedError = [^(NSError *err) {
        if (SRLCanRestoreFromVault(svcCopy, ctrlUIDCopy)) {
            id restored = SRLVaultRestoreKeychainItem(svcCopy, ctrlUIDCopy, isFB);
            if (restored) {
                if (SRLIsPrimarySessionServiceID(svcCopy) && [ctrlUIDCopy length] == 0 && !SRLIsSessionTeardownAllowed()) {
                    NSString *uuid = SRLExtractLoginUUIDFromItem(restored);
                    if ([uuid length] > 0) SRLSyncLoginUUIDToDefaults(uuid, isFB);
                }
                SRLAsyncReseedKeychainItem(self, restored, isFB);
                SRLLog(@"restored %@ (uid=%@) from vault after empty/failed async keychain load", svcCopy, ctrlUIDCopy ?: @"-");
                if (origSuccess) origSuccess(restored);
                return;
            }
        }
        if (origError) origError(err);
    } copy];

    [origSuccess release];
    [origError release];
    [svcCopy release];
    [ctrlUIDCopy release];

    orig(self, _cmd, targetQueue, wrappedSuccess, wrappedError);
    [wrappedSuccess release];
    [wrappedError release];
}

static BOOL SRLHandleSaveOrCreateItemSync(id self, SEL _cmd, id item, NSError **outError, BoolObjErrIMP orig, BOOL isFB, BOOL isCreate) {
    NSString *svc = SRLKeychainServiceID(self);
    if (!SRLIsVaultedServiceID(svc) || !SRLIsValidKeychainItem(svc, item, isFB)) {
        return orig(self, _cmd, item, outError);
    }
    NSString *ctrlUID = SRLKeychainUserID(self);
    if (SRLIsPrimarySessionServiceID(svc) && [ctrlUID length] == 0) {
        SRLEndWindowAfterPrimarySave(item, isFB);
    }
    id upgraded = SRLCopyItemWithAfterFirstUnlock(item, isFB);
    id targetItem = upgraded ? upgraded : item;
    SRLVaultSaveKeychainItem(svc, ctrlUID, targetItem, isFB);

    NSError *localErr = nil;
    BOOL ok = orig(self, _cmd, targetItem, &localErr);
    if (!ok && isCreate) {
        BoolObjErrIMP saveIMP = isFB ? gOrigFBSaveItemSync : gOrigLSSaveItemSync;
        if (saveIMP) {
            localErr = nil;
            ok = saveIMP(self, sel_registerName("saveItem:error:"), targetItem, &localErr);
        }
    }
    if (!ok && SRLIsRecoverableKeychainError(localErr)) {
        SRLLog(@"swallowed keychain save error %ld for %@ (kept in vault)", (long)[localErr code], svc);
        ok = YES;
        localErr = nil;
    }
    if (outError) *outError = localErr;
    [upgraded release];
    return ok;
}

static void SRLHandleSaveOrCreateItemAsync(id self, SEL _cmd, id item, id targetQueue, id onSuccess, id onError, KeychainItemQueueCallbacksIMP orig, BOOL isFB, BOOL isCreate) {
    NSString *svc = SRLKeychainServiceID(self);
    if (!SRLIsVaultedServiceID(svc) || !SRLIsValidKeychainItem(svc, item, isFB)) {
        orig(self, _cmd, item, targetQueue, onSuccess, onError);
        return;
    }
    NSString *ctrlUID = SRLKeychainUserID(self);
    if (SRLIsPrimarySessionServiceID(svc) && [ctrlUID length] == 0) {
        SRLEndWindowAfterPrimarySave(item, isFB);
    }
    id upgraded = SRLCopyItemWithAfterFirstUnlock(item, isFB);
    id targetItem = upgraded ? upgraded : item;
    SRLVaultSaveKeychainItem(svc, ctrlUID, targetItem, isFB);

    SRLKeychainVoidBlock origSuccess = onSuccess ? [(SRLKeychainVoidBlock)onSuccess copy] : nil;
    SRLKeychainErrorBlock origError = onError ? [(SRLKeychainErrorBlock)onError copy] : nil;
    SRLKeychainErrorBlock wrappedError = [^(NSError *err) {
        if (isCreate && err && [err code] == errSecDuplicateItem) {
            KeychainItemQueueCallbacksIMP saveAsync = isFB ? gOrigFBSaveItemAsync : gOrigLSSaveItemAsync;
            if (saveAsync) {
                saveAsync(self, sel_registerName("saveItem:withTargetQueue:onSuccess:onError:"), targetItem, targetQueue, origSuccess, origError);
                return;
            }
        }
        if (SRLIsRecoverableKeychainError(err)) {
            SRLLog(@"swallowed async keychain save error %ld (kept in vault)", (long)[err code]);
            if (origSuccess) origSuccess();
            return;
        }
        if (origError) origError(err);
    } copy];

    [origSuccess release];
    [origError release];

    orig(self, _cmd, targetItem, targetQueue, onSuccess, wrappedError);
    [wrappedError release];
    [upgraded release];
}

static SRLKeychainUpdateBlock SRLWrapUpdateBlock(NSString *svc, NSString *ctrlUID, id updateBlock, BOOL isFB) {
    SRLKeychainUpdateBlock origUpdate = [(SRLKeychainUpdateBlock)updateBlock copy];
    NSString *svcCopy = [svc copy];
    NSString *ctrlUIDCopy = [ctrlUID copy];
    SRLKeychainUpdateBlock wrapped = [^id(id existingItem) {
        id seedItem = existingItem;
        if (!SRLIsValidKeychainItem(svcCopy, existingItem, isFB)) {
            BOOL allowSeed = SRLIsPermanentProtectedServiceID(svcCopy) ||
                             (!SRLIsExplicitLogoutActive() && (!SRLIsAccountSwitchActive() || !SRLIsSessionScopedServiceID(svcCopy)));
            if (allowSeed) {
                id restored = SRLVaultRestoreKeychainItem(svcCopy, ctrlUIDCopy, isFB);
                if (restored) seedItem = restored;
            }
        }
        if (!seedItem) {
            seedItem = SRLCreateBlankKeychainItem(svcCopy, ctrlUIDCopy, isFB);
        }
        id updated = origUpdate(seedItem);
        if (SRLIsValidKeychainItem(svcCopy, updated, isFB)) {
            if (SRLIsPrimarySessionServiceID(svcCopy) && [ctrlUIDCopy length] == 0) {
                SRLEndWindowAfterPrimarySave(updated, isFB);
            }
            id upgraded = SRLCopyItemWithAfterFirstUnlock(updated, isFB);
            id finalItem = upgraded ? [upgraded autorelease] : updated;
            SRLVaultSaveKeychainItem(svcCopy, ctrlUIDCopy, finalItem, isFB);
            return finalItem;
        }
        return updated;
    } copy];
    [origUpdate release];
    [svcCopy release];
    [ctrlUIDCopy release];
    return wrapped; // +1 retained; caller releases.
}

static BOOL SRLHandleUpdateItemSync(id self, SEL _cmd, id updateBlock, NSError **outError, BoolObjErrIMP orig, BOOL isFB) {
    NSString *svc = SRLKeychainServiceID(self);
    if (!SRLIsVaultedServiceID(svc) || !updateBlock) {
        return orig(self, _cmd, updateBlock, outError);
    }
    NSString *ctrlUID = SRLKeychainUserID(self);
    SRLKeychainUpdateBlock wrapped = SRLWrapUpdateBlock(svc, ctrlUID, updateBlock, isFB);
    NSError *localErr = nil;
    BOOL ok = orig(self, _cmd, wrapped, &localErr);
    if (!ok && SRLIsRecoverableKeychainError(localErr)) {
        SRLLog(@"swallowed keychain update error %ld for %@ (seeded from vault)", (long)[localErr code], svc);
        id restored = SRLVaultRestoreKeychainItem(svc, ctrlUID, isFB);
        id updated = wrapped(restored);
        if (SRLIsValidKeychainItem(svc, updated, isFB)) {
            SRLAsyncReseedKeychainItem(self, updated, isFB);
        }
        ok = YES;
        localErr = nil;
    }
    if (outError) *outError = localErr;
    [wrapped release];
    return ok;
}

static void SRLHandleUpdateItemAsync(id self, SEL _cmd, id updateBlock, id targetQueue, id onSuccess, id onError, KeychainItemQueueCallbacksIMP orig, BOOL isFB) {
    NSString *svc = SRLKeychainServiceID(self);
    if (!SRLIsVaultedServiceID(svc) || !updateBlock) {
        orig(self, _cmd, updateBlock, targetQueue, onSuccess, onError);
        return;
    }
    NSString *ctrlUID = SRLKeychainUserID(self);
    SRLKeychainUpdateBlock wrapped = SRLWrapUpdateBlock(svc, ctrlUID, updateBlock, isFB);
    SRLKeychainVoidBlock origSuccess = onSuccess ? [(SRLKeychainVoidBlock)onSuccess copy] : nil;
    SRLKeychainErrorBlock origError = onError ? [(SRLKeychainErrorBlock)onError copy] : nil;
    NSString *svcCopy = [svc copy];
    NSString *ctrlUIDCopy = [ctrlUID copy];

    SRLKeychainErrorBlock wrappedError = [^(NSError *err) {
        if (SRLIsRecoverableKeychainError(err)) {
            SRLLog(@"swallowed async keychain update error %ld for %@ (seeded from vault)", (long)[err code], svcCopy);
            id restored = SRLVaultRestoreKeychainItem(svcCopy, ctrlUIDCopy, isFB);
            id updated = wrapped(restored);
            if (SRLIsValidKeychainItem(svcCopy, updated, isFB)) {
                SRLAsyncReseedKeychainItem(self, updated, isFB);
            }
            if (origSuccess) origSuccess();
            return;
        }
        if (origError) origError(err);
    } copy];

    [origSuccess release];
    [origError release];
    [svcCopy release];
    [ctrlUIDCopy release];

    orig(self, _cmd, wrapped, targetQueue, onSuccess, wrappedError);
    [wrappedError release];
    [wrapped release];
}

static BOOL SRLHandleRemoveItemSync(id self, SEL _cmd, NSError **outError, BoolErrIMP orig, BOOL isFB) {
    NSString *svc = SRLKeychainServiceID(self);
    if (gIsAppExtension || SRLIsPermanentProtectedServiceID(svc)) {
        SRLLog(@"blocked keychain removal of protected %@", svc);
        if (outError) *outError = nil;
        return YES;
    }
    NSString *removeUID = SRLKeychainUserID(self);
    if (SRLIsRemovableSavedAccountItem(svc, removeUID, isFB)) {
        SRLLog(@"allowing removal of saved account %@ uid=%@ (not active)", svc, removeUID);
        SRLVaultRemoveKeychainItem(svc, removeUID, isFB);
        return orig(self, _cmd, outError);
    }
    if (!SRLIsSessionTeardownAllowed() && SRLIsVaultedServiceID(svc)) {
        SRLLog(@"blocked keychain removal of %@ (no logout in progress)", svc);
        if (outError) *outError = nil;
        return YES;
    }
    if (SRLIsExplicitLogoutActive()) {
        SRLVaultRemoveKeychainItem(svc, SRLKeychainUserID(self), isFB);
    }
    return orig(self, _cmd, outError);
}

static void SRLHandleRemoveItemAsync(id self, SEL _cmd, id targetQueue, id onSuccess, id onError, KeychainQueueCallbacksIMP orig, BOOL isFB) {
    NSString *svc = SRLKeychainServiceID(self);
    NSString *removeUID = SRLKeychainUserID(self);
    if (!gIsAppExtension && SRLIsRemovableSavedAccountItem(svc, removeUID, isFB)) {
        SRLLog(@"allowing async removal of saved account %@ uid=%@ (not active)", svc, removeUID);
        SRLVaultRemoveKeychainItem(svc, removeUID, isFB);
        orig(self, _cmd, targetQueue, onSuccess, onError);
        return;
    }
    if (gIsAppExtension || SRLIsPermanentProtectedServiceID(svc) || (!SRLIsSessionTeardownAllowed() && SRLIsVaultedServiceID(svc))) {
        SRLLog(@"blocked async keychain removal of %@", svc);
        if (onSuccess) {
            SRLKeychainVoidBlock cbCopy = [(SRLKeychainVoidBlock)onSuccess copy];
            dispatch_queue_t q = targetQueue ? (dispatch_queue_t)targetQueue : dispatch_get_main_queue();
            dispatch_async(q, ^{
                cbCopy();
            });
            [cbCopy release];
        }
        return;
    }
    if (SRLIsExplicitLogoutActive()) {
        SRLVaultRemoveKeychainItem(svc, SRLKeychainUserID(self), isFB);
    }
    orig(self, _cmd, targetQueue, onSuccess, onError);
}

static void hook_lsMultiLoadItemsAsync(id self, SEL _cmd, id targetQueue, id onSuccess, id onError) {
    NSString *svc = SRLKeychainServiceID(self);
    if (!SRLIsVaultedServiceID(svc)) {
        gOrigLSMultiLoadItemsAsync(self, _cmd, targetQueue, onSuccess, onError);
        return;
    }
    SRLKeychainMultiLoadSuccess origSuccess = onSuccess ? [(SRLKeychainMultiLoadSuccess)onSuccess copy] : nil;
    SRLKeychainErrorBlock origError = onError ? [(SRLKeychainErrorBlock)onError copy] : nil;
    NSString *svcCopy = [svc copy];

    SRLKeychainMultiLoadSuccess wrappedSuccess = [^(NSDictionary *itemsByUID) {
        if ([itemsByUID isKindOfClass:[NSDictionary class]] && [itemsByUID count] > 0) {
            for (id k in itemsByUID) {
                if (![k isKindOfClass:[NSString class]] || [(NSString *)k length] == 0) continue;
                id it = [itemsByUID objectForKey:k];
                if (SRLIsValidKeychainItem(svcCopy, it, NO)) {
                    SRLVaultSaveKeychainItem(svcCopy, (NSString *)k, it, NO);
                }
            }
            if (!SRLIsExplicitLogoutActive()) {
                NSDictionary *vaultAll = SRLVaultRestoreAllLSItemsForService(svcCopy);
                if ([vaultAll count] > 0) {
                    NSMutableDictionary *merged = [NSMutableDictionary dictionaryWithDictionary:vaultAll];
                    [merged addEntriesFromDictionary:itemsByUID];
                    if (origSuccess) origSuccess(merged);
                    return;
                }
            }
            if (origSuccess) origSuccess(itemsByUID);
            return;
        }
        if (!SRLIsExplicitLogoutActive()) {
            NSDictionary *restored = SRLVaultRestoreAllLSItemsForService(svcCopy);
            if ([restored count] > 0) {
                if (origSuccess) origSuccess(restored);
                return;
            }
        }
        if (origSuccess) origSuccess(itemsByUID);
    } copy];

    SRLKeychainErrorBlock wrappedError = [^(NSError *err) {
        if (!SRLIsExplicitLogoutActive()) {
            NSDictionary *restored = SRLVaultRestoreAllLSItemsForService(svcCopy);
            if ([restored count] > 0) {
                if (origSuccess) origSuccess(restored);
                return;
            }
        }
        if (origError) origError(err);
    } copy];

    [origSuccess release];
    [origError release];
    [svcCopy release];

    gOrigLSMultiLoadItemsAsync(self, _cmd, targetQueue, wrappedSuccess, wrappedError);
    [wrappedSuccess release];
    [wrappedError release];
}

#pragma mark - Part 2: Foundation Notification & NSUserDefaults Shield (Messenger + Facebook)

static inline BOOL SRLMatchLoginUUIDDefaultsKey(id key, BOOL *outIsFB) {
    if (key == kSRLDefaultsUUIDKey) { *outIsFB = NO; return YES; }
    if (key == kSRLKeyLoginUUID)    { *outIsFB = YES; return YES; }
    if (![key isKindOfClass:[NSString class]]) return NO;
    NSString *s = (NSString *)key;
    NSUInteger len = [s length];
    if (len == 15 && [s isEqualToString:kSRLDefaultsUUIDKey]) { *outIsFB = NO; return YES; }
    if (len == 11 && [s isEqualToString:kSRLKeyLoginUUID])    { *outIsFB = YES; return YES; }
    return NO;
}

static inline BOOL SRLIsDeviceEncKeysDefaultsKey(id key) {
    if (key == kSRLKeyDeviceEncKeysDict) return YES;
    if (![key isKindOfClass:[NSString class]]) return NO;
    NSString *s = (NSString *)key;
    return [s length] == 20 && [s isEqualToString:kSRLKeyDeviceEncKeysDict];
}

static id hook_udObjectForKey(id self, SEL _cmd, id key) {
    if (!tInUDHook && SRLIsDeviceEncKeysDefaultsKey(key)) {
        id val = gOrigUDObjectForKey(self, _cmd, key);
        if (!SRLIsExplicitLogoutActive()) {
            NSDictionary *liveDict = [val isKindOfClass:[NSDictionary class]] ? (NSDictionary *)val : nil;
            NSDictionary *vaultDict = SRLVaultCopyDeviceEncKeysDefaults();
            if ([liveDict count] > 0) {
                SRLVaultMergeDeviceEncKeysDefaults(liveDict, NO);
            }
            if ([vaultDict count] > 0) {
                BOOL missingAny = NO;
                for (id k in vaultDict) {
                    if (!liveDict || ![liveDict objectForKey:k]) {
                        missingAny = YES;
                        break;
                    }
                }
                if (missingAny) {
                    NSMutableDictionary *merged = [NSMutableDictionary dictionaryWithDictionary:vaultDict];
                    if (liveDict) [merged addEntriesFromDictionary:liveDict];
                    BOOL prev = tInUDHook;
                    tInUDHook = YES;
                    if (gOrigUDSetObjectForKey) {
                        gOrigUDSetObjectForKey(self, sel_registerName("setObject:forKey:"), merged, key);
                        [(NSUserDefaults *)self synchronize];
                    }
                    tInUDHook = prev;
                    SRLLog(@"defaults DeviceEncryptionKeys missing entries; restored from vault");
                    return merged;
                }
            }
        }
        return val;
    }
    BOOL isFB = NO;
    if (tInUDHook || !SRLMatchLoginUUIDDefaultsKey(key, &isFB)) {
        return gOrigUDObjectForKey(self, _cmd, key);
    }
    if ([self isKindOfClass:[NSUserDefaults class]]) {
        SRLRecordObservedDefaults((NSUserDefaults *)self, isFB);
    }
    id val = gOrigUDObjectForKey(self, _cmd, key);
    if (!SRLIsSessionTeardownAllowed()) {
        NSString *authUUID = SRLCopyAuthoritativeLoginUUID(isFB);
        if ([authUUID length] > 0) {
            if (![val isKindOfClass:[NSString class]] || ![(NSString *)val isEqualToString:authUUID]) {
                BOOL prev = tInUDHook;
                tInUDHook = YES;
                if (gOrigUDSetObjectForKey) {
                    gOrigUDSetObjectForKey(self, sel_registerName("setObject:forKey:"), authUUID, key);
                }
                tInUDHook = prev;
                SRLLog(@"defaults %@ mismatched; forced authoritative login UUID", key);
            }
            return authUUID;
        }
        if ([val isKindOfClass:[NSString class]] && [(NSString *)val length] > 0) {
            return val;
        }
        NSString *vaultUUID = SRLVaultGetUUIDForKey(
            isFB ? @"fbLoginUUID" : @"loginUUID",
            isFB ? @"fbItems" : @"lsItems",
            isFB ? kSRLServiceFBGraph : kSRLServiceMessenger
        );
        if ([vaultUUID length] > 0) {
            BOOL prev = tInUDHook;
            tInUDHook = YES;
            if (gOrigUDSetObjectForKey) {
                gOrigUDSetObjectForKey(self, sel_registerName("setObject:forKey:"), vaultUUID, key);
            }
            tInUDHook = prev;
            SRLLog(@"defaults %@ was empty; restored login UUID from vault", key);
            return vaultUUID;
        }
    }
    return val;
}

static void hook_udSetObjectForKey(id self, SEL _cmd, id value, id key) {
    if (!tInUDHook && SRLIsDeviceEncKeysDefaultsKey(key)) {
        if ([value isKindOfClass:[NSDictionary class]] && [(NSDictionary *)value count] > 0) {
            NSDictionary *merged = SRLVaultMergeDeviceEncKeysDefaults((NSDictionary *)value, SRLIsExplicitLogoutActive());
            id writeVal = ([merged count] > 0) ? (id)merged : value;
            BOOL prev = tInUDHook;
            tInUDHook = YES;
            gOrigUDSetObjectForKey(self, _cmd, writeVal, key);
            [(NSUserDefaults *)self synchronize];
            tInUDHook = prev;
            return;
        }
        if (!SRLIsExplicitLogoutActive()) {
            SRLLog(@"blocked clearing defaults DeviceEncryptionKeys");
            return;
        }
        gOrigUDSetObjectForKey(self, _cmd, value, key);
        return;
    }
    BOOL isFB = NO;
    if (tInUDHook || !SRLMatchLoginUUIDDefaultsKey(key, &isFB)) {
        gOrigUDSetObjectForKey(self, _cmd, value, key);
        return;
    }
    if ([self isKindOfClass:[NSUserDefaults class]]) {
        SRLRecordObservedDefaults((NSUserDefaults *)self, isFB);
    }
    if ([value isKindOfClass:[NSString class]] && [(NSString *)value length] > 0) {
        NSString *u = (NSString *)value;
        SRLSetAuthoritativeLoginUUID(u, isFB);
        SRLVaultSaveUUIDForKey(isFB ? @"fbLoginUUID" : @"loginUUID", u);
        BOOL prev = tInUDHook;
        tInUDHook = YES;
        gOrigUDSetObjectForKey(self, _cmd, value, key);
        [(NSUserDefaults *)self synchronize];
        tInUDHook = prev;
        return;
    }
    if (!SRLIsSessionTeardownAllowed()) {
        SRLLog(@"blocked clearing defaults %@ (no logout in progress)", key);
        return;
    }
    if (SRLIsExplicitLogoutActive()) {
        SRLSetAuthoritativeLoginUUID(nil, isFB);
        SRLVaultClearUUIDForKey(isFB ? @"fbLoginUUID" : @"loginUUID");
    }
    BOOL prev = tInUDHook;
    tInUDHook = YES;
    gOrigUDSetObjectForKey(self, _cmd, value, key);
    [(NSUserDefaults *)self synchronize];
    tInUDHook = prev;
}

static void hook_udRemoveObjectForKey(id self, SEL _cmd, id key) {
    if (!tInUDHook && SRLIsDeviceEncKeysDefaultsKey(key)) {
        if (!SRLIsExplicitLogoutActive()) {
            SRLLog(@"blocked removing defaults DeviceEncryptionKeys");
            return;
        }
        gOrigUDRemoveObjectForKey(self, _cmd, key);
        return;
    }
    BOOL isFB = NO;
    if (tInUDHook || !SRLMatchLoginUUIDDefaultsKey(key, &isFB)) {
        gOrigUDRemoveObjectForKey(self, _cmd, key);
        return;
    }
    if ([self isKindOfClass:[NSUserDefaults class]]) {
        SRLRecordObservedDefaults((NSUserDefaults *)self, isFB);
    }
    if (!SRLIsSessionTeardownAllowed()) {
        SRLLog(@"blocked clearing defaults %@ (no logout in progress)", key);
        return;
    }
    if (SRLIsExplicitLogoutActive()) {
        SRLSetAuthoritativeLoginUUID(nil, isFB);
        SRLVaultClearUUIDForKey(isFB ? @"fbLoginUUID" : @"loginUUID");
    }
    BOOL prev = tInUDHook;
    tInUDHook = YES;
    gOrigUDRemoveObjectForKey(self, _cmd, key);
    [(NSUserDefaults *)self synchronize];
    tInUDHook = prev;
}

static inline BOOL SRLIsBlockedSessionKickNotif(id name) {
    if (![name isKindOfClass:[NSString class]]) return NO;
    NSString *s = (NSString *)name;
    return [s isEqualToString:kSRLNotifInvalidToken] ||
           [s isEqualToString:kSRLNotifInvalidMQTT] ||
           [s isEqualToString:kSRLNotifFBInvalidTok];
}

static void hook_ncPostNote(id self, SEL _cmd, id note) {
    if ([note isKindOfClass:[NSNotification class]] &&
        SRLIsBlockedSessionKickNotif([(NSNotification *)note name]) &&
        !SRLIsSessionTeardownAllowed()) {
        SRLLog(@"blocked notification %@", [(NSNotification *)note name]);
        return;
    }
    gOrigNCPostNote(self, _cmd, note);
}

static void hook_ncPostNameObjInfo(id self, SEL _cmd, id name, id obj, id userInfo) {
    if (SRLIsBlockedSessionKickNotif(name) && !SRLIsSessionTeardownAllowed()) {
        SRLLog(@"blocked notification %@", name);
        return;
    }
    gOrigNCPostNameObjInfo(self, _cmd, name, obj, userInfo);
}

#pragma mark - Part 2: Msys C Notification Shield (GOT Rebinder + Optional MSHookFunction)

static inline BOOL SRLIsBlockedCFNotifName(CFStringRef name) {
    if (!name || CFGetTypeID(name) != CFStringGetTypeID()) return NO;
    return CFEqual(name, (CFStringRef)kSRLNotifInvalidToken) ||
           CFEqual(name, (CFStringRef)kSRLNotifInvalidMQTT) ||
           CFEqual(name, (CFStringRef)kSRLNotifFBInvalidTok);
}

static void hook_mciNetworkSessionPostNotification(void *session, CFStringRef name, void *a2, void *a3, void *a4, void *a5) {
    if (SRLIsBlockedCFNotifName(name) && !SRLIsSessionTeardownAllowed()) {
        SRLLog(@"blocked Msys notification %@", (id)name);
        return;
    }
    if (gOrigMCINetSessionPostNotif) gOrigMCINetSessionPostNotif(session, name, a2, a3, a4, a5);
}

static void hook_mciNotificationCenterPostNotification(void *center, CFStringRef name, void *a2, void *a3, void *a4, void *a5) {
    if (SRLIsBlockedCFNotifName(name) && !SRLIsSessionTeardownAllowed()) {
        SRLLog(@"blocked Msys notification %@", (id)name);
        return;
    }
    if (gOrigMCINotifCenterPostNotif) gOrigMCINotifCenterPostNotif(center, name, a2, a3, a4, a5);
}

static void hook_mciSessionedNotificationCenterPostNotification(void *center, CFStringRef name, void *a2, void *a3, void *a4, void *a5) {
    if (SRLIsBlockedCFNotifName(name) && !SRLIsSessionTeardownAllowed()) {
        SRLLog(@"blocked Msys notification %@", (id)name);
        return;
    }
    if (gOrigMCISessionedNotifCenterPostNotif) gOrigMCISessionedNotifCenterPostNotif(center, name, a2, a3, a4, a5);
}

static void hook_mbiNotificationInternalCallback(CFStringRef name, void *userInfo, void *a2, void *a3, void *a4, void *a5) {
    if (SRLIsBlockedCFNotifName(name) && !SRLIsSessionTeardownAllowed()) {
        SRLLog(@"blocked Msys notification %@", (id)name);
        return;
    }
    if (gOrigMBINotifCallback) gOrigMBINotifCallback(name, userInfo, a2, a3, a4, a5);
}

static void hook_mbiSessionedNotificationInternalCallback(CFStringRef name, void *userInfo, void *a2, void *a3, void *a4, void *a5) {
    if (SRLIsBlockedCFNotifName(name) && !SRLIsSessionTeardownAllowed()) {
        SRLLog(@"blocked Msys notification %@", (id)name);
        return;
    }
    if (gOrigMBISessionedNotifCallback) gOrigMBISessionedNotifCallback(name, userInfo, a2, a3, a4, a5);
}

typedef struct {
    const char *machOName;
    void *replacement;
    void **outOrig;
    BOOL msHooked;
} SRLMsysCRebind;

static SRLMsysCRebind gMsysRebinds[] = {
    { "_MCINetworkSessionPostNotification", (void *)hook_mciNetworkSessionPostNotification, (void **)&gOrigMCINetSessionPostNotif, NO },
    { "_MCINotificationCenterPostNotification", (void *)hook_mciNotificationCenterPostNotification, (void **)&gOrigMCINotifCenterPostNotif, NO },
    { "_MCISessionedNotificationCenterPostNotification", (void *)hook_mciSessionedNotificationCenterPostNotification, (void **)&gOrigMCISessionedNotifCenterPostNotif, NO },
    { "_MBINotificationInternalCallback", (void *)hook_mbiNotificationInternalCallback, (void **)&gOrigMBINotifCallback, NO },
    { "__MBISessionedNotificationInternalCallback", (void *)hook_mbiSessionedNotificationInternalCallback, (void **)&gOrigMBISessionedNotifCallback, NO },
};
static const size_t kSRLMsysRebindCount = sizeof(gMsysRebinds) / sizeof(gMsysRebinds[0]);

static void SRLInstallMsysFunctionHooksLocked(void) {
    static SRLMSHookFunctionFn msHook = NULL;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{
        msHook = (SRLMSHookFunctionFn)dlsym(RTLD_DEFAULT, "MSHookFunction");
    });
    for (size_t i = 0; i < kSRLMsysRebindCount; i++) {
        if (gMsysRebinds[i].msHooked) continue;
        void *sym = dlsym(RTLD_DEFAULT, gMsysRebinds[i].machOName + 1);
        if (!sym) continue;
        if (msHook) {
            msHook(sym, gMsysRebinds[i].replacement, gMsysRebinds[i].outOrig);
            gMsysRebinds[i].msHooked = YES;
        } else if (!*gMsysRebinds[i].outOrig) {
            *gMsysRebinds[i].outOrig = sym;
        }
    }
}

static void SRLRebindImageMsysSymbols(const struct mach_header *mh, intptr_t slide) {
    if (!mh || mh->magic != MH_MAGIC_64) return;
    static const void *selfBase = NULL;
    static dispatch_once_t selfOnce;
    dispatch_once(&selfOnce, ^{
        Dl_info info;
        if (dladdr((const void *)&SRLRebindImageMsysSymbols, &info)) {
            selfBase = info.dli_fbase;
        }
    });
    if (selfBase && (const void *)mh == selfBase) return;

    const struct mach_header_64 *mh64 = (const struct mach_header_64 *)mh;
    const struct segment_command_64 *linkeditSeg = NULL;
    const struct symtab_command *symtabCmd = NULL;
    const struct dysymtab_command *dysymtabCmd = NULL;

    uintptr_t cur = (uintptr_t)(mh64 + 1);
    for (uint32_t i = 0; i < mh64->ncmds; i++) {
        const struct load_command *lc = (const struct load_command *)cur;
        if (lc->cmdsize < sizeof(struct load_command)) return;
        if (lc->cmd == LC_SEGMENT_64) {
            const struct segment_command_64 *seg = (const struct segment_command_64 *)lc;
            if (strcmp(seg->segname, SEG_LINKEDIT) == 0) linkeditSeg = seg;
        } else if (lc->cmd == LC_SYMTAB) {
            symtabCmd = (const struct symtab_command *)lc;
        } else if (lc->cmd == LC_DYSYMTAB) {
            dysymtabCmd = (const struct dysymtab_command *)lc;
        }
        cur += lc->cmdsize;
    }
    if (!linkeditSeg || !symtabCmd || !dysymtabCmd) return;

    uintptr_t linkeditBase = (uintptr_t)slide + (uintptr_t)(linkeditSeg->vmaddr - linkeditSeg->fileoff);
    const struct nlist_64 *symtab = (const struct nlist_64 *)(linkeditBase + symtabCmd->symoff);
    const char *strtab = (const char *)(linkeditBase + symtabCmd->stroff);
    const uint32_t *indirectSymtab = (const uint32_t *)(linkeditBase + dysymtabCmd->indirectsymoff);

    cur = (uintptr_t)(mh64 + 1);
    for (uint32_t i = 0; i < mh64->ncmds; i++) {
        const struct load_command *lc = (const struct load_command *)cur;
        if (lc->cmd == LC_SEGMENT_64) {
            const struct segment_command_64 *seg = (const struct segment_command_64 *)lc;
            BOOL isWritableData = (strcmp(seg->segname, SEG_DATA) == 0);
            BOOL isConstData = (strcmp(seg->segname, "__DATA_CONST") == 0 || strcmp(seg->segname, "__AUTH_CONST") == 0);
            if (isWritableData || isConstData) {
                const struct section_64 *sects = (const struct section_64 *)(seg + 1);
                for (uint32_t s = 0; s < seg->nsects; s++) {
                    uint32_t stype = sects[s].flags & SECTION_TYPE;
                    if (stype != S_NON_LAZY_SYMBOL_POINTERS && stype != S_LAZY_SYMBOL_POINTERS) continue;
                    void **slots = (void **)((uintptr_t)slide + (uintptr_t)sects[s].addr);
                    uint32_t count = (uint32_t)(sects[s].size / sizeof(void *));
                    for (uint32_t j = 0; j < count; j++) {
                        uint32_t indirectIdx = sects[s].reserved1 + j;
                        if (indirectIdx >= dysymtabCmd->nindirectsyms) break;
                        uint32_t symIdx = indirectSymtab[indirectIdx];
                        if (symIdx == INDIRECT_SYMBOL_ABS || symIdx == INDIRECT_SYMBOL_LOCAL || symIdx >= symtabCmd->nsyms) continue;
                        uint32_t strOff = symtab[symIdx].n_un.n_strx;
                        if (strOff == 0 || strOff >= symtabCmd->strsize) continue;
                        const char *symName = strtab + strOff;
                        for (size_t k = 0; k < kSRLMsysRebindCount; k++) {
                            if (strcmp(symName, gMsysRebinds[k].machOName) != 0) continue;
                            if (slots[j] == gMsysRebinds[k].replacement) break;
                            os_unfair_lock_lock(&gInstallLock);
                            if (!*gMsysRebinds[k].outOrig) {
                                void *resolved = dlsym(RTLD_DEFAULT, gMsysRebinds[k].machOName + 1);
                                if (resolved) {
                                    *gMsysRebinds[k].outOrig = resolved;
                                } else if (stype == S_NON_LAZY_SYMBOL_POINTERS && slots[j] && slots[j] != gMsysRebinds[k].replacement) {
                                    *gMsysRebinds[k].outOrig = slots[j];
                                }
                            }
                            BOOL hasOrig = (*gMsysRebinds[k].outOrig != NULL);
                            os_unfair_lock_unlock(&gInstallLock);
                            if (!hasOrig) break;
                            uintptr_t slotAddr = (uintptr_t)&slots[j];
                            vm_address_t pageAddr = (vm_address_t)(slotAddr & ~(uintptr_t)(vm_page_size - 1));
                            kern_return_t kr = vm_protect(mach_task_self(), pageAddr, vm_page_size, false,
                                                          VM_PROT_READ | VM_PROT_WRITE | VM_PROT_COPY);
                            if (kr == KERN_SUCCESS || isWritableData) {
                                slots[j] = gMsysRebinds[k].replacement;
                            }
                            break;
                        }
                    }
                }
            }
        }
        cur += lc->cmdsize;
    }
}

#pragma mark - Part 2: Messenger LSAppDelegate & Shared FX / LightSpeed Hooks

static void hook_handleLogOut(
    id self, SEL _cmd,
    id mailbox, NSUInteger entryPoint, BOOL shouldRetainSession,
    BOOL passwordlessLoginEnrolled, id completion
) {
    // Automatic kicks call this with entryPoint 0 (invalid token / mqtt / nil mailbox) or 0-1 from the
    // DGW deauth handler in -[LSAppDelegate postLoginFlow:didUpdateMailbox:] (fires after failed media or
    // sticker uploads), always with shouldRetainSession = NO. User logouts use 2, 3, 9, 12.
    if ((entryPoint == 0 || (entryPoint == 1 && !shouldRetainSession)) && !SRLIsSessionTeardownAllowed()) {
        SRLLog(@"blocked automatic Messenger logout (entryPoint=%lu)", (unsigned long)entryPoint);
        return;
    }
    SRLLog(@"Messenger logout requested entryPoint=%lu retainSession=%d", (unsigned long)entryPoint, (int)shouldRetainSession);
    if (shouldRetainSession || SRLIsAccountSwitchActive()) {
        SRLBeginAccountSwitch();
    } else {
        SRLBeginExplicitLogout();
    }
    gOrigHandleLogOut(self, _cmd, mailbox, entryPoint, shouldRetainSession, passwordlessLoginEnrolled, completion);
}

static void hook_handleSwitchCAA(
    id self, SEL _cmd,
    id mailbox, NSUInteger entryPoint, BOOL shouldRetainSession,
    id parentVC, id response, id loginSource
) {
    SRLBeginAccountSwitch();
    gOrigHandleSwitchCAA(self, _cmd, mailbox, entryPoint, shouldRetainSession, parentVC, response, loginSource);
}

static void hook_handleLogoutMSplit(id self, SEL _cmd, id mailbox, NSUInteger entryPoint, id nonce) {
    SRLBeginExplicitLogout();
    gOrigHandleLogoutMSplit(self, _cmd, mailbox, entryPoint, nonce);
}

static void hook_logOutDiffActiveUser(id self, SEL _cmd, id authData, id completion) {
    SRLBeginAccountSwitch();
    gOrigLogOutDiffActiveUser(self, _cmd, authData, completion);
}

static void hook_handleLoadAuthSwitch(
    id self, SEL _cmd,
    id deviceID, id familyDeviceID, id machineID, id userID, id completion, int completionContext
) {
    SRLLog(@"Messenger switch loadAuthData uid=%@", userID ?: @"?");
    SRLBeginAccountSwitch();
    gOrigHandleLoadAuthSwitch(self, _cmd, deviceID, familyDeviceID, machineID, userID, completion, completionContext);
}

static void hook_handlePostLoginSwitch(
    id self, SEL _cmd,
    id authData, id userStorageKey, id previousUserStorageKey, id dismissLoadingToastBlock, id bgContext
) {
    SRLLog(@"Messenger switch postLogin");
    SRLBeginAccountSwitch();
    gOrigHandlePostLoginSwitch(self, _cmd, authData, userStorageKey, previousUserStorageKey, dismissLoadingToastBlock, bgContext);
}

static BOOL hook_stageUnifiedSwitch(id self, SEL _cmd, id continuation) {
    SRLLog(@"Messenger stageUnifiedAccountSwitchContinuation");
    SRLBeginAccountSwitch();
    return gOrigStageUnifiedSwitch(self, _cmd, continuation);
}

static void hook_presentAppWinSwitch(id self, SEL _cmd, id flow, BOOL didSwitchAccount, id completion) {
    if (didSwitchAccount) {
        SRLLog(@"Messenger postLoginFlow presentApplicationWindow didSwitchAccount=1");
        SRLBeginAccountSwitch();
    }
    gOrigPresentAppWinSwitch(self, _cmd, flow, didSwitchAccount, completion);
}

static void hook_completeLoginSwitch(
    id self, SEL _cmd,
    id flow, id authDataContext, id authData, BOOL didSwitchAccount, id dependencies, id completion
) {
    if (didSwitchAccount) {
        SRLLog(@"Messenger _completeLogin didSwitchAccount=1");
        SRLBeginAccountSwitch();
    }
    gOrigCompleteLoginSwitch(self, _cmd, flow, authDataContext, authData, didSwitchAccount, dependencies, completion);
}

static void hook_switchAuthSSO(id self, SEL _cmd, id authData, id authSession, id loginSource, id success, id failure) {
    SRLLog(@"MSGSwitchAccountAuthenticator SSO switch");
    SRLBeginAccountSwitch();
    gOrigSwitchAuthSSO(self, _cmd, authData, authSession, loginSource, success, failure);
}

static void hook_switchAuthDBL(
    id self, SEL _cmd,
    id authData, id authSession, id loginSource, NSInteger userId, id nonce, id currentUID, id success, id failure
) {
    SRLLog(@"MSGSwitchAccountAuthenticator DBL switch target=%ld", (long)userId);
    SRLBeginAccountSwitch();
    gOrigSwitchAuthDBL(self, _cmd, authData, authSession, loginSource, userId, nonce, currentUID, success, failure);
}

static void hook_prefetchAuthSSO(id self, SEL _cmd, id authData, id authSession, id loginSource, id success, id failure) {
    SRLLog(@"MSGSwitchAccountPrefetchAuthenticator SSO switch");
    SRLBeginAccountSwitch();
    gOrigPrefetchAuthSSO(self, _cmd, authData, authSession, loginSource, success, failure);
}

static void hook_prefetchAuthDBL(
    id self, SEL _cmd,
    id authData, id authSession, id loginSource, NSInteger userId, id nonce, id currentUID, id success, id failure
) {
    SRLLog(@"MSGSwitchAccountPrefetchAuthenticator DBL switch target=%ld", (long)userId);
    SRLBeginAccountSwitch();
    gOrigPrefetchAuthDBL(self, _cmd, authData, authSession, loginSource, userId, nonce, currentUID, success, failure);
}

static void hook_unifiedAuthSSO(id self, SEL _cmd, id authData, id authSession, id loginSource, id success, id failure) {
    SRLLog(@"MSGSwitchAccountUnifiedAuthenticator SSO switch");
    SRLBeginAccountSwitch();
    gOrigUnifiedAuthSSO(self, _cmd, authData, authSession, loginSource, success, failure);
}

static void hook_unifiedAuthDBL(
    id self, SEL _cmd,
    id authData, id authSession, id loginSource, NSInteger userId, id nonce, id currentUID, id success, id failure
) {
    SRLLog(@"MSGSwitchAccountUnifiedAuthenticator DBL switch target=%ld", (long)userId);
    SRLBeginAccountSwitch();
    gOrigUnifiedAuthDBL(self, _cmd, authData, authSession, loginSource, userId, nonce, currentUID, success, failure);
}

static void hook_willInvalidateToken(id self, SEL _cmd, id authStorage, id token) {
    if (!SRLIsSessionTeardownAllowed()) {
        SRLLog(@"blocked authStorage:willInvalidateAccessToken:");
        return;
    }
    gOrigWillInvalidateToken(self, _cmd, authStorage, token);
}

static void hook_didInvalidateToken(id self, SEL _cmd, id authStorage, id token, NSInteger accountType) {
    // accountType == 2 is guest user; all other account types trigger forced logout to Account Picker.
    if (accountType != 2 && !SRLIsSessionTeardownAllowed()) {
        SRLLog(@"blocked authStorage:didInvalidateAccessToken: (accountType=%ld)", (long)accountType);
        return;
    }
    gOrigDidInvalidateToken(self, _cmd, authStorage, token, accountType);
}

static void hook_presentLoginWindow(id self, SEL _cmd, id reason) {
    if (!SRLIsSessionTeardownAllowed() && SRLVaultHasActiveSessionForApp(NO) && [reason isKindOfClass:[NSString class]]) {
        NSString *r = (NSString *)reason;
        if ([r isEqualToString:@"invalid access token"] ||
            [r isEqualToString:@"invalid mqtt session"] ||
            [r isEqualToString:@"Mailbox nil after Language Pack Download"] ||
            [r isEqualToString:@"Mailbox change after Language Pack Download"]) {
            SRLLog(@"blocked Messenger login window (reason=%@)", r);
            return;
        }
    }
    SRLLog(@"KICK SLIPPED: Messenger login window shown (reason=%@, teardown=%d)", reason, (int)SRLIsSessionTeardownAllowed());
    gOrigPresentLoginWindow(self, _cmd, reason);
}

static BOOL hook_isMissingUUID(id self, SEL _cmd, BOOL arg) {
    if (gIsAppExtension) return NO;
    BOOL missing = gOrigIsMissingUUID(self, _cmd, arg);
    if (missing && !SRLIsSessionTeardownAllowed() && SRLVaultHasActiveSessionForApp(NO)) {
        SRLLog(@"overrode isMissingExpectedUUIDInUserDefaults -> NO");
        return NO;
    }
    return missing;
}

static void hook_fxFetch(id self, SEL _cmd, id request, id completion) {
    SEL ctxSel = sel_registerName("callerContext");
    id ctx = (request && [request respondsToSelector:ctxSel])
        ? ((id (*)(id, SEL))objc_msgSend)(request, ctxSel)
        : nil;
    BOOL isAuthFetch = [ctx isKindOfClass:[NSString class]] && [(NSString *)ctx isEqualToString:kSRLFXAuthCallerCtx];
    if (!isAuthFetch || !completion) {
        gOrigFXFetch(self, _cmd, request, completion);
        return;
    }

    SRLFXFetchCompletion origComp = [(SRLFXFetchCompletion)completion copy];
    SRLFXFetchCompletion wrapped = [^(NSArray *items, NSArray *errors) {
        BOOL hasValid = NO;
        SEL uidSel = sel_registerName("userID");
        SEL tokSel = sel_registerName("authToken");
        if ([items isKindOfClass:[NSArray class]]) {
            for (id item in items) {
                if (![item respondsToSelector:uidSel] || ![item respondsToSelector:tokSel]) continue;
                id uid = ((id (*)(id, SEL))objc_msgSend)(item, uidSel);
                id tok = ((id (*)(id, SEL))objc_msgSend)(item, tokSel);
                if ([uid isKindOfClass:[NSString class]] && [(NSString *)uid length] > 0 &&
                    [tok isKindOfClass:[NSString class]] && [(NSString *)tok length] > 0) {
                    hasValid = YES;
                    break;
                }
            }
        }
        if (hasValid) {
            SRLVaultUpsertFXItems(items);
            origComp(items, errors);
            return;
        }
        if (!SRLIsSessionTeardownAllowed()) {
            NSArray *restored = SRLVaultRestoreFXItems();
            if ([restored count] > 0) {
                SRLLog(@"FX SSO fetch empty; restored %lu account(s) from vault", (unsigned long)[restored count]);
                origComp(restored, @[]);
                return;
            }
        }
        origComp(items, errors);
    } copy];
    [origComp release];

    gOrigFXFetch(self, _cmd, request, wrapped);
    [wrapped release];
}

static void hook_fxRemove(id self, SEL _cmd, id request, id completion) {
    if (!SRLIsSessionTeardownAllowed() && request) {
        SEL logDataSel = sel_registerName("logData");
        id logData = [request respondsToSelector:logDataSel]
            ? ((id (*)(id, SEL))objc_msgSend)(request, logDataSel)
            : nil;
        SEL logLocSel = sel_registerName("logLocation");
        id logLoc = (logData && [logData respondsToSelector:logLocSel])
            ? ((id (*)(id, SEL))objc_msgSend)(logData, logLocSel)
            : nil;
        if ([logLoc isKindOfClass:[NSString class]]) {
            NSString *loc = (NSString *)logLoc;
            BOOL isLSWipe = ([loc rangeOfString:@"LSAuthStorage"].location != NSNotFound &&
                             [loc rangeOfString:@"_removeSavedAccountCredentials"].location == NSNotFound);
            BOOL isFBWipe = [loc isEqualToString:@"FBCachedCredentialsPersister::clearCachedFXCredentials"];
            if (isLSWipe || isFBWipe) {
                SRLLog(@"blocked FX credential wipe (%@)", loc);
                if (completion) {
                    SRLFXRemoveCompletion cbCopy = [(SRLFXRemoveCompletion)completion copy];
                    dispatch_async(dispatch_get_global_queue(QOS_CLASS_DEFAULT, 0), ^{
                        cbCopy(@[]);
                    });
                    [cbCopy release];
                }
                return;
            }
        }
    }
    gOrigFXRemove(self, _cmd, request, completion);
}

static id hook_lsKCQueryAGService(id self, SEL _cmd, id accessGroup, id service) {
    return gOrigLSKCQueryAGService(self, _cmd, SRLNormalizeAccessGroup(accessGroup), service);
}

static id hook_lsKCReadQueryAGService(id self, SEL _cmd, id accessGroup, id service) {
    return gOrigLSKCReadQueryAGService(self, _cmd, SRLNormalizeAccessGroup(accessGroup), service);
}

static OSStatus hook_lsKCDeleteItemAGService(id self, SEL _cmd, id accessGroup, id service) {
    if (!SRLIsSessionTeardownAllowed() && SRLIsVaultedServiceID(service)) {
        SRLLog(@"blocked LSKeychainCommon delete of %@", service);
        return errSecSuccess;
    }
    return gOrigLSKCDeleteItemAGService(self, _cmd, SRLNormalizeAccessGroup(accessGroup), service);
}

static __thread NSData *tPreservedRawDEK = nil;

// Returns +1 retained 32-byte raw DEK NSData if already present in Keychain or Vault for userID, else nil.
static NSData *SRLCopyExistingRawDEKForUserID(NSString *userID) {
    if (![userID isKindOfClass:[NSString class]] || [userID length] == 0) return nil;
    id item = nil;
    Class utilsCls = objc_getClass("MSGDeviceEncryptionKeychainUtils");
    SEL ctrlSel = sel_registerName("keychainControllerWithUserID:");
    SEL loadSel = sel_registerName("loadItem:");
    if (utilsCls && [utilsCls respondsToSelector:ctrlSel]) {
        id ctrl = ((id (*)(id, SEL, id))objc_msgSend)(utilsCls, ctrlSel, userID);
        if (ctrl && [ctrl respondsToSelector:loadSel]) {
            NSError *err = nil;
            item = ((id (*)(id, SEL, NSError **))objc_msgSend)(ctrl, loadSel, &err);
        }
    }
    if (!item) {
        item = SRLVaultRestoreKeychainItem(kSRLServiceDeviceEncKey, userID, NO);
    }
    SEL genSel = sel_registerName("genericData");
    id gen = (item && [item respondsToSelector:genSel]) ? ((id (*)(id, SEL))objc_msgSend)(item, genSel) : nil;
    id b64 = [gen isKindOfClass:[NSDictionary class]] ? [(NSDictionary *)gen objectForKey:kSRLKeyDeviceEncKeySingle] : nil;
    if (![b64 isKindOfClass:[NSString class]] || [(NSString *)b64 length] == 0) return nil;
    NSData *raw = [[NSData alloc] initWithBase64EncodedString:(NSString *)b64 options:0];
    if ([raw length] == 32) return raw;
    [raw release];
    return nil;
}

static id hook_generateRawDeviceKey(id self, SEL _cmd) {
    if (tPreservedRawDEK && [tPreservedRawDEK length] == 32) {
        SRLLog(@"preserved existing 32-byte DEK instead of destructive regeneration");
        return [[tPreservedRawDEK retain] autorelease];
    }
    return gOrigGenerateRawDeviceKey(self, _cmd);
}

static id hook_generateNewDeviceKey(id self, SEL _cmd, id defaults, id userStorageKey, id userID) {
    NSData *existing = (!SRLIsExplicitLogoutActive() && [userID isKindOfClass:[NSString class]])
        ? SRLCopyExistingRawDEKForUserID((NSString *)userID)
        : nil;
    NSData *prev = tPreservedRawDEK;
    tPreservedRawDEK = existing;
    @try {
        return gOrigGenerateNewDeviceKey(self, _cmd, defaults, userStorageKey, userID);
    } @finally {
        tPreservedRawDEK = prev;
        [existing release];
    }
}

static id hook_lsInitPersister(id self, SEL _cmd, id keychainController, NSUInteger availability) {
    // Force availability = 1 (kSecAttrAccessibleAfterFirstUnlock) so background wake/respring stays readable.
    (void)availability;
    return gOrigLSInitPersister(self, _cmd, keychainController, 1);
}

static void hook_lsClearCachedCreds(id self, SEL _cmd, id completion) {
    if (gIsAppExtension || !SRLIsSessionTeardownAllowed()) {
        SRLLog(@"blocked clearCachedCredentialsWithCompletion:");
        if (completion) {
            SRLClearCredsCompletion cbCopy = [(SRLClearCredsCompletion)completion copy];
            dispatch_async(dispatch_get_global_queue(QOS_CLASS_DEFAULT, 0), ^{
                cbCopy(YES, nil);
            });
            [cbCopy release];
        }
        return;
    }
    gOrigLSClearCachedCreds(self, _cmd, completion);
}

static id hook_lsAccessGroup(id self, SEL _cmd) {
    return SRLResolveAccessGroupHook(self, _cmd, gOrigLSAccessGroup);
}
static id hook_lsMultiAccessGroup(id self, SEL _cmd) {
    return SRLResolveAccessGroupHook(self, _cmd, gOrigLSMultiAccessGroup);
}
static id hook_lsLoadItemSync(id self, SEL _cmd, NSError **outError) {
    return SRLHandleLoadItemSync(self, _cmd, outError, gOrigLSLoadItemSync, NO);
}
static void hook_lsLoadItemAsync(id self, SEL _cmd, id q, id ok, id err) {
    SRLHandleLoadItemAsync(self, _cmd, q, ok, err, gOrigLSLoadItemAsync, NO);
}
static BOOL hook_lsCreateItemSync(id self, SEL _cmd, id item, NSError **outError) {
    return SRLHandleSaveOrCreateItemSync(self, _cmd, item, outError, gOrigLSCreateItemSync, NO, YES);
}
static void hook_lsCreateItemAsync(id self, SEL _cmd, id item, id q, id ok, id err) {
    SRLHandleSaveOrCreateItemAsync(self, _cmd, item, q, ok, err, gOrigLSCreateItemAsync, NO, YES);
}
static BOOL hook_lsSaveItemSync(id self, SEL _cmd, id item, NSError **outError) {
    return SRLHandleSaveOrCreateItemSync(self, _cmd, item, outError, gOrigLSSaveItemSync, NO, NO);
}
static void hook_lsSaveItemAsync(id self, SEL _cmd, id item, id q, id ok, id err) {
    SRLHandleSaveOrCreateItemAsync(self, _cmd, item, q, ok, err, gOrigLSSaveItemAsync, NO, NO);
}
static BOOL hook_lsUpdateItemSync(id self, SEL _cmd, id blk, NSError **outError) {
    return SRLHandleUpdateItemSync(self, _cmd, blk, outError, gOrigLSUpdateItemSync, NO);
}
static void hook_lsUpdateItemAsync(id self, SEL _cmd, id blk, id q, id ok, id err) {
    SRLHandleUpdateItemAsync(self, _cmd, blk, q, ok, err, gOrigLSUpdateItemAsync, NO);
}
static BOOL hook_lsRemoveItemSync(id self, SEL _cmd, NSError **outError) {
    return SRLHandleRemoveItemSync(self, _cmd, outError, gOrigLSRemoveItemSync, NO);
}
static void hook_lsRemoveItemAsync(id self, SEL _cmd, id q, id ok, id err) {
    SRLHandleRemoveItemAsync(self, _cmd, q, ok, err, gOrigLSRemoveItemAsync, NO);
}

static id hook_lsAuthSettingsRead(id self, SEL _cmd, id key, id defaultValue) {
    id val = gOrigLSAuthSettingsRead(self, _cmd, key, defaultValue);
    if (![key isKindOfClass:[NSString class]]) return val;
    NSString *k = (NSString *)key;
    if ([k isEqualToString:kSRLDefaultsUUIDKey]) {
        if (!SRLIsSessionTeardownAllowed()) {
            NSString *authUUID = SRLCopyAuthoritativeLoginUUID(NO);
            if ([authUUID length] > 0) return authUUID;
        }
        if ([val isKindOfClass:[NSString class]] && [(NSString *)val length] > 0) {
            SRLVaultSaveUUIDForKey(@"loginUUID", (NSString *)val);
            return val;
        }
        if (!SRLIsSessionTeardownAllowed()) {
            NSString *restored = SRLVaultGetUUIDForKey(@"loginUUID", @"lsItems", kSRLServiceMessenger);
            if ([restored length] > 0) {
                SRLLog(@"LSAuthSettings MSGLoginUUIDKey empty; restored from vault");
                return restored;
            }
        }
    } else if ([k isEqualToString:kSRLDefaultsMachineIDKey]) {
        if ([val isKindOfClass:[NSString class]] && [(NSString *)val length] > 0) {
            SRLVaultSaveUUIDForKey(@"lsMachineID", (NSString *)val);
            return val;
        }
        NSString *restored = SRLVaultGetUUIDForKey(@"lsMachineID", nil, nil);
        if ([restored length] > 0) {
            SRLLog(@"LSAuthSettings LSMachineIDKey empty; restored from vault");
            return restored;
        }
    }
    return val;
}

static void hook_lsAuthSettingsWrite(id self, SEL _cmd, id value, id key) {
    if ([key isKindOfClass:[NSString class]]) {
        NSString *k = (NSString *)key;
        if ([k isEqualToString:kSRLDefaultsUUIDKey]) {
            if ([value isKindOfClass:[NSString class]] && [(NSString *)value length] > 0) {
                SRLSetAuthoritativeLoginUUID((NSString *)value, NO);
                SRLVaultSaveUUIDForKey(@"loginUUID", (NSString *)value);
            } else if (!SRLIsSessionTeardownAllowed()) {
                SRLLog(@"blocked LSAuthSettings clearing MSGLoginUUIDKey");
                return;
            }
        } else if ([k isEqualToString:kSRLDefaultsMachineIDKey]) {
            if ([value isKindOfClass:[NSString class]] && [(NSString *)value length] > 0) {
                SRLVaultSaveUUIDForKey(@"lsMachineID", (NSString *)value);
            } else {
                SRLLog(@"blocked LSAuthSettings clearing LSMachineIDKey");
                return;
            }
        }
    }
    gOrigLSAuthSettingsWrite(self, _cmd, value, key);
}

#pragma mark - Part 2: Facebook Keychain, Session, Logout & UUID Hooks

static id hook_fbAccessGroup(id self, SEL _cmd) {
    return SRLResolveAccessGroupHook(self, _cmd, gOrigFBAccessGroup);
}
static id hook_fbLoadItemSync(id self, SEL _cmd, NSError **outError) {
    return SRLHandleLoadItemSync(self, _cmd, outError, gOrigFBLoadItemSync, YES);
}
static void hook_fbLoadItemAsync(id self, SEL _cmd, id q, id ok, id err) {
    SRLHandleLoadItemAsync(self, _cmd, q, ok, err, gOrigFBLoadItemAsync, YES);
}
static BOOL hook_fbCreateItemSync(id self, SEL _cmd, id item, NSError **outError) {
    return SRLHandleSaveOrCreateItemSync(self, _cmd, item, outError, gOrigFBCreateItemSync, YES, YES);
}
static void hook_fbCreateItemAsync(id self, SEL _cmd, id item, id q, id ok, id err) {
    SRLHandleSaveOrCreateItemAsync(self, _cmd, item, q, ok, err, gOrigFBCreateItemAsync, YES, YES);
}
static BOOL hook_fbSaveItemSync(id self, SEL _cmd, id item, NSError **outError) {
    return SRLHandleSaveOrCreateItemSync(self, _cmd, item, outError, gOrigFBSaveItemSync, YES, NO);
}
static void hook_fbSaveItemAsync(id self, SEL _cmd, id item, id q, id ok, id err) {
    SRLHandleSaveOrCreateItemAsync(self, _cmd, item, q, ok, err, gOrigFBSaveItemAsync, YES, NO);
}
static BOOL hook_fbUpdateItemSync(id self, SEL _cmd, id blk, NSError **outError) {
    return SRLHandleUpdateItemSync(self, _cmd, blk, outError, gOrigFBUpdateItemSync, YES);
}
static void hook_fbUpdateItemAsync(id self, SEL _cmd, id blk, id q, id ok, id err) {
    SRLHandleUpdateItemAsync(self, _cmd, blk, q, ok, err, gOrigFBUpdateItemAsync, YES);
}
static BOOL hook_fbRemoveItemSync(id self, SEL _cmd, NSError **outError) {
    return SRLHandleRemoveItemSync(self, _cmd, outError, gOrigFBRemoveItemSync, YES);
}
static void hook_fbRemoveItemAsync(id self, SEL _cmd, id q, id ok, id err) {
    SRLHandleRemoveItemAsync(self, _cmd, q, ok, err, gOrigFBRemoveItemAsync, YES);
}

static void hook_fbHandleInvalidToken(id self, SEL _cmd, id note) {
    if (!SRLIsExplicitLogoutActive()) {
        SRLLog(@"blocked FB _handleInvalidAccessToken:");
        return;
    }
    gOrigFBHandleInvalidToken(self, _cmd, note);
}

static id hook_fbInitPersister(id self, SEL _cmd, id keychainController, NSUInteger availability) {
    (void)availability;
    return gOrigFBInitPersister(self, _cmd, keychainController, 1);
}

static void hook_fbResetSessionStore(id self, SEL _cmd) {
    if (!SRLIsSessionTeardownAllowed()) {
        SRLLog(@"blocked FB resetSessionStore");
        return;
    }
    gOrigFBResetSessionStore(self, _cmd);
}

static void hook_fbCompletedLogin(
    id self, SEL _cmd,
    id profile, id storageKey, id cookies, id acting, id pageInfo, id underlying, id claim
) {
    SRLCancelExplicitLogout();
    gOrigFBCompletedLogin(self, _cmd, profile, storageKey, cookies, acting, pageInfo, underlying, claim);
}

static void hook_fbCompletedSwitch(
    id self, SEL _cmd,
    id profile, id storageKey, id cookies, id acting, id pageInfo, id underlying, id claim, BOOL didLogin
) {
    SRLCancelExplicitLogout();
    gOrigFBCompletedSwitch(self, _cmd, profile, storageKey, cookies, acting, pageInfo, underlying, claim, didLogin);
}

static BOOL hook_fbDoesUUIDMatch(id self, SEL _cmd, id loginUUID) {
    if (gIsAppExtension) return YES;
    BOOL matches = gOrigFBDoesUUIDMatch(self, _cmd, loginUUID);
    if (matches) {
        if ([loginUUID isKindOfClass:[NSString class]] && [(NSString *)loginUUID length] > 0) {
            SRLVaultSaveUUIDForKey(@"fbLoginUUID", (NSString *)loginUUID);
        }
        return YES;
    }
    if (!SRLIsSessionTeardownAllowed() && [loginUUID isKindOfClass:[NSString class]] && [(NSString *)loginUUID length] > 0) {
        NSString *saved = SRLVaultGetUUIDForKey(@"fbLoginUUID", @"fbItems", kSRLServiceFBGraph);
        if ((saved && [saved isEqualToString:(NSString *)loginUUID]) || SRLVaultHasActiveSessionForApp(YES)) {
            SRLLog(@"forced FB doesLoginUUIDMatchUserDefaults: -> YES");
            return YES;
        }
    }
    return NO;
}

static void hook_fbPersistUUID(id self, SEL _cmd, id loginUUID) {
    if ([loginUUID isKindOfClass:[NSString class]] && [(NSString *)loginUUID length] > 0) {
        SRLSyncLoginUUIDToDefaults((NSString *)loginUUID, YES);
    }
    gOrigFBPersistUUID(self, _cmd, loginUUID);
}

static void hook_fbClearUUID(id self, SEL _cmd) {
    if (gIsAppExtension || !SRLIsSessionTeardownAllowed()) {
        SRLLog(@"blocked FB clearLoginUUIDFromUserDefaults");
        return;
    }
    gOrigFBClearUUID(self, _cmd);
}

static void hook_fbDeleteLoggedInUIDCache(id self, SEL _cmd) {
    if (gIsAppExtension || (!SRLIsSessionTeardownAllowed() && SRLVaultHasActiveSessionForApp(YES))) {
        SRLLog(@"blocked FB deleteLoggedInUserIDFromCache");
        return;
    }
    gOrigFBDeleteLoggedInUIDCache(self, _cmd);
}

static void hook_fbDeletePersistedCookies(id self, SEL _cmd) {
    if (gIsAppExtension || (!SRLIsSessionTeardownAllowed() && SRLVaultHasActiveSessionForApp(YES))) {
        SRLLog(@"blocked FB deletePersistedHTTPCookies");
        return;
    }
    gOrigFBDeletePersistedCookies(self, _cmd);
}

static void SRLRegisterFBSessionStore(id store) {
    if (!store) return;
    os_unfair_lock_lock(&gLogoutLock);
    if (!gWeakFBSessionStores) {
        gWeakFBSessionStores = [[NSHashTable weakObjectsHashTable] retain];
    }
    [gWeakFBSessionStores addObject:store];
    os_unfair_lock_unlock(&gLogoutLock);
}

static id SRLCopyActiveFBSessionStore(void) {
    os_unfair_lock_lock(&gLogoutLock);
    id store = [[gWeakFBSessionStores anyObject] retain];
    os_unfair_lock_unlock(&gLogoutLock);
    return [store autorelease];
}

static id hook_fbInitSessionStoreAppGroup(id self, SEL _cmd, id appGroup) {
    id inst = gOrigFBInitSessionStoreAppGroup(self, _cmd, appGroup);
    if (inst) SRLRegisterFBSessionStore(inst);
    return inst;
}

static id hook_fbInitLoginHelperStore(id self, SEL _cmd, id store, id rootWindow, id app, id delegate) {
    id inst = gOrigFBInitLoginHelperStore(self, _cmd, store, rootWindow, app, delegate);
    if (inst && store) {
        SRLRegisterFBSessionStore(store);
        objc_setAssociatedObject(inst, &kSRLAssocAPISessionStoreKey, store, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    }
    return inst;
}

static void hook_fbPresentLoginUI(id self, SEL _cmd) {
    static __thread BOOL tInFBRelogin = NO;
    if (!gIsAppExtension && !SRLIsSessionTeardownAllowed() && SRLVaultHasActiveSessionForApp(YES)) {
        id store = objc_getAssociatedObject(self, &kSRLAssocAPISessionStoreKey);
        if (!store) store = SRLCopyActiveFBSessionStore();
        if (store) {
            SEL reloadSel = sel_registerName("reloadSessionStoreIfWasLocked");
            if ([store respondsToSelector:reloadSel]) {
                ((VoidNoArgIMP)objc_msgSend)(store, reloadSel);
            }
            SEL tokSel = sel_registerName("accessToken");
            id tok = [store respondsToSelector:tokSel]
                ? ((NoArgObjIMP)objc_msgSend)(store, tokSel)
                : nil;
            if (tok != nil) {
                SEL bgSel = sel_registerName("_performLoginInBackground:");
                if (!tInFBRelogin && [self respondsToSelector:bgSel]) {
                    tInFBRelogin = YES;
                    ((VoidBoolIMP)objc_msgSend)(self, bgSel, NO);
                    tInFBRelogin = NO;
                }
                SRLLog(@"suppressed FB login UI; session store still has a token, retried background login");
                return;
            }
        }
    }
    SRLLog(@"KICK SLIPPED: FB login UI shown (explicitLogout=%d)", (int)SRLIsExplicitLogoutActive());
    gOrigFBPresentLoginUI(self, _cmd);
}

static inline BOOL SRLIsExplicitFBLogoutSource(NSUInteger logoutSource) {
    // Verified FBAuthRequestLogoutSource enum: 2=session_expired, 6=auto_login_logout, 10=device_state_update_failed.
    return logoutSource != 2 && logoutSource != 6 && logoutSource != 10;
}

static id hook_fbLogoutVC5(
    id self, SEL _cmd,
    id accessToken, id logoutReason, NSUInteger logoutSource, id session, id successBlock
) {
    if (SRLIsExplicitFBLogoutSource(logoutSource)) {
        if (SRLIsAccountSwitchActive()) {
            SRLBeginAccountSwitch();
        } else {
            SRLBeginExplicitLogout();
        }
    }
    SRLLog(@"FBLogoutViewController(5) source=%lu reason=%@", (unsigned long)logoutSource, logoutReason);
    return gOrigFBLogoutVC5(self, _cmd, accessToken, logoutReason, logoutSource, session, successBlock);
}

static id hook_fbLogoutVC7(
    id self, SEL _cmd,
    id accessToken, id logoutReason, NSUInteger logoutSource, id session, id successBlock,
    id targetProfileName, id targetProfilePicUrl
) {
    if (SRLIsExplicitFBLogoutSource(logoutSource)) {
        BOOL hasTargetProfile = [targetProfileName isKindOfClass:[NSString class]] && [(NSString *)targetProfileName length] > 0;
        if (hasTargetProfile || SRLIsAccountSwitchActive()) {
            SRLBeginAccountSwitch();
        } else {
            SRLBeginExplicitLogout();
        }
    }
    SRLLog(@"FBLogoutViewController(7) source=%lu reason=%@ target=%@", (unsigned long)logoutSource, logoutReason, targetProfileName);
    return gOrigFBLogoutVC7(self, _cmd, accessToken, logoutReason, logoutSource, session, successBlock, targetProfileName, targetProfilePicUrl);
}

static void hook_fbPerformSwitchUser(id self, SEL _cmd, id context) {
    SRLBeginAccountSwitch();
    gOrigFBPerformSwitchUser(self, _cmd, context);
}

static void hook_fbQueryUserSwitch(id self, SEL _cmd, id context, id loggingData, id userSession) {
    SRLBeginAccountSwitch();
    gOrigFBQueryUserSwitch(self, _cmd, context, loggingData, userSession);
}

static void hook_fbLoginProfileSwitch(id self, SEL _cmd, id params, BOOL didReactivate) {
    SRLBeginAccountSwitch();
    gOrigFBLoginProfileSwitch(self, _cmd, params, didReactivate);
}

static void hook_fbLoginMetaAccount(
    id self, SEL _cmd,
    id metaAccount, id metaToken, id profileID, id profileToken, id claim, BOOL didReactivate
) {
    SRLBeginAccountSwitch();
    gOrigFBLoginMetaAccount(self, _cmd, metaAccount, metaToken, profileID, profileToken, claim, didReactivate);
}

static void hook_fbLoginNewRegUser(id self, SEL _cmd, id user, id nonce, id requestId) {
    SRLBeginAccountSwitch();
    gOrigFBLoginNewRegUser(self, _cmd, user, nonce, requestId);
}


#pragma mark - Installer (Framework-Agnostic for Messenger + Facebook)

static void SRLReplaceMethod(Class cls, const char *selName, IMP replacement, void **outOrig) {
    if (!cls || !selName || !replacement || !outOrig) return;
    SEL sel = sel_registerName(selName);
    Method m = class_getInstanceMethod(cls, sel);
    if (!m) return;
    IMP orig = method_getImplementation(m);
    if (orig == replacement) return;
    // Publish orig before swapping IMP so concurrent callers never observe NULL.
    *outOrig = (void *)orig;
    method_setImplementation(m, replacement);
}

static void SRLReplaceClassMethod(Class cls, const char *selName, IMP replacement, void **outOrig) {
    if (!cls) return;
    SRLReplaceMethod(object_getClass((id)cls), selName, replacement, outOrig);
}

static BOOL gFoundationInstalled   = NO;
static BOOL gMessengerAppInstalled = NO;
static BOOL gMessengerDEKInstalled = NO;
static BOOL gLSAuthUtilsInstalled  = NO;
static BOOL gFXInstalled           = NO;
static BOOL gLSEngineInstalled     = NO;
static BOOL gFBKeychainInstalled   = NO;
static BOOL gFBSessionInstalled    = NO;
static BOOL gFBMainInstalled       = NO;

static void SRLInstallFoundationHooksLocked(void) {
    Class ncCls = object_getClass([NSNotificationCenter defaultCenter]);
    if (!ncCls) ncCls = [NSNotificationCenter class];
    gFoundationInstalled = YES;
    SRLReplaceMethod(ncCls, "postNotification:", (IMP)hook_ncPostNote, (void **)&gOrigNCPostNote);
    SRLReplaceMethod(ncCls, "postNotificationName:object:userInfo:", (IMP)hook_ncPostNameObjInfo, (void **)&gOrigNCPostNameObjInfo);

    Class udCls = [NSUserDefaults class];
    SRLReplaceMethod(udCls, "objectForKey:", (IMP)hook_udObjectForKey, (void **)&gOrigUDObjectForKey);
    SRLReplaceMethod(udCls, "setObject:forKey:", (IMP)hook_udSetObjectForKey, (void **)&gOrigUDSetObjectForKey);
    SRLReplaceMethod(udCls, "removeObjectForKey:", (IMP)hook_udRemoveObjectForKey, (void **)&gOrigUDRemoveObjectForKey);
}


static void SRLInstallMessengerAppHooksLocked(void) {
    Class appDelCls = objc_getClass("LSAppDelegate");
    if (!appDelCls) return;
    gMessengerAppInstalled = YES;

    SRLReplaceMethod(appDelCls, "handleLogOutWithMailbox:entryPoint:shouldRetainSession:passwordlessLoginEnrolled:completion:", (IMP)hook_handleLogOut, (void **)&gOrigHandleLogOut);
    SRLReplaceMethod(appDelCls, "handleSwitchAccountForCAAWithMailbox:entryPoint:shouldRetainSession:parentVC:response:loginSource:", (IMP)hook_handleSwitchCAA, (void **)&gOrigHandleSwitchCAA);
    SRLReplaceMethod(appDelCls, "handleLogoutAndLaunchMSplitRegistrationWithMailbox:entryPoint:msplitCreatorNonce:", (IMP)hook_handleLogoutMSplit, (void **)&gOrigHandleLogoutMSplit);
    SRLReplaceMethod(appDelCls, "_logOutDifferentActiveUserBeforeCAAPostLoginWithAuthData:completion:", (IMP)hook_logOutDiffActiveUser, (void **)&gOrigLogOutDiffActiveUser);
    SRLReplaceMethod(appDelCls, "handleLoadAuthDataForSwitchAccountWithDeviceID:familyDeviceID:machineID:userID:completion:completionContext:", (IMP)hook_handleLoadAuthSwitch, (void **)&gOrigHandleLoadAuthSwitch);
    SRLReplaceMethod(appDelCls, "handlePostLoginForSwitchAccountWithAuthData:userStorageKey:previousUserStorageKey:dismissLoadingToastBlock:backgroundAccountSwitchContext:", (IMP)hook_handlePostLoginSwitch, (void **)&gOrigHandlePostLoginSwitch);
    SRLReplaceMethod(appDelCls, "stageUnifiedAccountSwitchContinuation:", (IMP)hook_stageUnifiedSwitch, (void **)&gOrigStageUnifiedSwitch);
    SRLReplaceMethod(appDelCls, "postLoginFlowDidRequestToPresentApplicationWindow:didSwitchAccount:withCompletion:", (IMP)hook_presentAppWinSwitch, (void **)&gOrigPresentAppWinSwitch);
    SRLReplaceMethod(appDelCls, "_completeLogin:authDataContext:authData:didSwitchAccount:dependencies:withCompletion:", (IMP)hook_completeLoginSwitch, (void **)&gOrigCompleteLoginSwitch);
    SRLReplaceMethod(appDelCls, "authStorage:willInvalidateAccessToken:", (IMP)hook_willInvalidateToken, (void **)&gOrigWillInvalidateToken);
    SRLReplaceMethod(appDelCls, "authStorage:didInvalidateAccessToken:authStorageAccountType:", (IMP)hook_didInvalidateToken, (void **)&gOrigDidInvalidateToken);
    SRLReplaceMethod(appDelCls, "presentLoginWindowWithReason:", (IMP)hook_presentLoginWindow, (void **)&gOrigPresentLoginWindow);

    Class swAuthCls = objc_getClass("MSGSwitchAccountAuthenticator");
    SRLReplaceMethod(swAuthCls, "authenticateViaSSOWithAuthData:authSession:loginSource:successBlock:failureBlock:", (IMP)hook_switchAuthSSO, (void **)&gOrigSwitchAuthSSO);
    SRLReplaceMethod(swAuthCls, "authenticateViaDBLWithAuthData:authSession:loginSource:userId:nonce:currentLoggedInUserId:successBlock:failureBlock:", (IMP)hook_switchAuthDBL, (void **)&gOrigSwitchAuthDBL);

    Class pfAuthCls = objc_getClass("_TtC37MSGSwitchAccountPrefetchAuthenticator37MSGSwitchAccountPrefetchAuthenticator");
    SRLReplaceMethod(pfAuthCls, "authenticateViaSSOWithAuthData:authSession:loginSource:successBlock:failureBlock:", (IMP)hook_prefetchAuthSSO, (void **)&gOrigPrefetchAuthSSO);
    SRLReplaceMethod(pfAuthCls, "authenticateViaDBLWithAuthData:authSession:loginSource:userId:nonce:currentLoggedInUserId:successBlock:failureBlock:", (IMP)hook_prefetchAuthDBL, (void **)&gOrigPrefetchAuthDBL);

    Class unAuthCls = objc_getClass("_TtC36MSGSwitchAccountUnifiedAuthenticator36MSGSwitchAccountUnifiedAuthenticator");
    SRLReplaceMethod(unAuthCls, "authenticateViaSSOWithAuthData:authSession:loginSource:successBlock:failureBlock:", (IMP)hook_unifiedAuthSSO, (void **)&gOrigUnifiedAuthSSO);
    SRLReplaceMethod(unAuthCls, "authenticateViaDBLWithAuthData:authSession:loginSource:userId:nonce:currentLoggedInUserId:successBlock:failureBlock:", (IMP)hook_unifiedAuthDBL, (void **)&gOrigUnifiedAuthDBL);
}

static void SRLInstallMessengerDEKHooksLocked(void) {
    Class dekGenCls = objc_getClass("MSGDeviceEncryptionKeyGeneration");
    if (!dekGenCls) return;
    gMessengerDEKInstalled = YES;
    SRLReplaceClassMethod(dekGenCls, "_generateDeviceEncryptionKey", (IMP)hook_generateRawDeviceKey, (void **)&gOrigGenerateRawDeviceKey);
    SRLReplaceClassMethod(dekGenCls, "generateNewDeviceKeyWithDefaults:userStorageKey:userID:", (IMP)hook_generateNewDeviceKey, (void **)&gOrigGenerateNewDeviceKey);
}

static void SRLInstallLSAuthUtilsHooksLocked(void) {
    Class authUtilsCls = objc_getClass("LSAuthStorageUtils");
    if (!authUtilsCls) return;
    gLSAuthUtilsInstalled = YES;
    SRLReplaceClassMethod(authUtilsCls, "isMissingExpectedUUIDInUserDefaults:", (IMP)hook_isMissingUUID, (void **)&gOrigIsMissingUUID);
}

static void SRLInstallFXHooksLocked(void) {
    Class fxLibCls = objc_getClass("FXAccessLibrary");
    if (!fxLibCls) return;
    gFXInstalled = YES;
    SRLReplaceMethod(fxLibCls, "fetch:completion:", (IMP)hook_fxFetch, (void **)&gOrigFXFetch);
    SRLReplaceMethod(fxLibCls, "remove:completion:", (IMP)hook_fxRemove, (void **)&gOrigFXRemove);
}

static void SRLInstallLSEngineHooksLocked(void) {
    Class kcCtrlCls = objc_getClass("LSKeychainItemController");
    if (!kcCtrlCls) return;
    gLSEngineInstalled = YES;

    Class persisterCls = objc_getClass("LSCachedCredentialsPersister");
    SRLReplaceMethod(persisterCls, "initWithKeychainController:availability:", (IMP)hook_lsInitPersister, (void **)&gOrigLSInitPersister);
    SRLReplaceMethod(persisterCls, "clearCachedCredentialsWithCompletion:", (IMP)hook_lsClearCachedCreds, (void **)&gOrigLSClearCachedCreds);

    SRLReplaceMethod(kcCtrlCls, "accessGroup", (IMP)hook_lsAccessGroup, (void **)&gOrigLSAccessGroup);
    SRLReplaceMethod(kcCtrlCls, "loadItem:", (IMP)hook_lsLoadItemSync, (void **)&gOrigLSLoadItemSync);
    SRLReplaceMethod(kcCtrlCls, "loadItemWithTargetQueue:onSuccess:onError:", (IMP)hook_lsLoadItemAsync, (void **)&gOrigLSLoadItemAsync);
    SRLReplaceMethod(kcCtrlCls, "createItem:error:", (IMP)hook_lsCreateItemSync, (void **)&gOrigLSCreateItemSync);
    SRLReplaceMethod(kcCtrlCls, "createItem:withTargetQueue:onSuccess:onError:", (IMP)hook_lsCreateItemAsync, (void **)&gOrigLSCreateItemAsync);
    SRLReplaceMethod(kcCtrlCls, "saveItem:error:", (IMP)hook_lsSaveItemSync, (void **)&gOrigLSSaveItemSync);
    SRLReplaceMethod(kcCtrlCls, "saveItem:withTargetQueue:onSuccess:onError:", (IMP)hook_lsSaveItemAsync, (void **)&gOrigLSSaveItemAsync);
    SRLReplaceMethod(kcCtrlCls, "updateItem:error:", (IMP)hook_lsUpdateItemSync, (void **)&gOrigLSUpdateItemSync);
    SRLReplaceMethod(kcCtrlCls, "updateItem:withTargetQueue:onSuccess:onError:", (IMP)hook_lsUpdateItemAsync, (void **)&gOrigLSUpdateItemAsync);
    SRLReplaceMethod(kcCtrlCls, "removeItem:", (IMP)hook_lsRemoveItemSync, (void **)&gOrigLSRemoveItemSync);
    SRLReplaceMethod(kcCtrlCls, "removeItemWithTargetQueue:onSuccess:onError:", (IMP)hook_lsRemoveItemAsync, (void **)&gOrigLSRemoveItemAsync);

    Class kcMultiCls = objc_getClass("LSKeychainMultiItemController");
    SRLReplaceMethod(kcMultiCls, "accessGroup", (IMP)hook_lsMultiAccessGroup, (void **)&gOrigLSMultiAccessGroup);
    SRLReplaceMethod(kcMultiCls, "loadItemsWithTargetQueue:onSuccess:onError:", (IMP)hook_lsMultiLoadItemsAsync, (void **)&gOrigLSMultiLoadItemsAsync);

    Class lsKCCommonCls = objc_getClass("LSKeychainCommon");
    if (lsKCCommonCls) {
        SRLReplaceClassMethod(lsKCCommonCls, "queryForAccessGroup:service:", (IMP)hook_lsKCQueryAGService, (void **)&gOrigLSKCQueryAGService);
        SRLReplaceClassMethod(lsKCCommonCls, "readQueryForAccessGroup:service:", (IMP)hook_lsKCReadQueryAGService, (void **)&gOrigLSKCReadQueryAGService);
        SRLReplaceClassMethod(lsKCCommonCls, "deleteItemWithAccessGroup:service:", (IMP)hook_lsKCDeleteItemAGService, (void **)&gOrigLSKCDeleteItemAGService);
    }

    Class authSettingsCls = objc_getClass("_TtC14LightSpeedAuth14LSAuthSettings");
    SRLReplaceClassMethod(authSettingsCls, "readStringForKey:defaultValue:", (IMP)hook_lsAuthSettingsRead, (void **)&gOrigLSAuthSettingsRead);
    SRLReplaceClassMethod(authSettingsCls, "writeString:forKey:", (IMP)hook_lsAuthSettingsWrite, (void **)&gOrigLSAuthSettingsWrite);
}

static void SRLInstallFBKeychainHooksLocked(void) {
    Class fbKcCls = objc_getClass("FBKeychainItemController");
    if (!fbKcCls) return;
    gFBKeychainInstalled = YES;

    SRLReplaceMethod(fbKcCls, "accessGroup", (IMP)hook_fbAccessGroup, (void **)&gOrigFBAccessGroup);
    SRLReplaceMethod(fbKcCls, "loadItem:", (IMP)hook_fbLoadItemSync, (void **)&gOrigFBLoadItemSync);
    SRLReplaceMethod(fbKcCls, "loadItemWithTargetQueue:onSuccess:onError:", (IMP)hook_fbLoadItemAsync, (void **)&gOrigFBLoadItemAsync);
    SRLReplaceMethod(fbKcCls, "createItem:error:", (IMP)hook_fbCreateItemSync, (void **)&gOrigFBCreateItemSync);
    SRLReplaceMethod(fbKcCls, "createItem:withTargetQueue:onSuccess:onError:", (IMP)hook_fbCreateItemAsync, (void **)&gOrigFBCreateItemAsync);
    SRLReplaceMethod(fbKcCls, "saveItem:error:", (IMP)hook_fbSaveItemSync, (void **)&gOrigFBSaveItemSync);
    SRLReplaceMethod(fbKcCls, "saveItem:withTargetQueue:onSuccess:onError:", (IMP)hook_fbSaveItemAsync, (void **)&gOrigFBSaveItemAsync);
    SRLReplaceMethod(fbKcCls, "updateItem:error:", (IMP)hook_fbUpdateItemSync, (void **)&gOrigFBUpdateItemSync);
    SRLReplaceMethod(fbKcCls, "updateItem:withTargetQueue:onSuccess:onError:", (IMP)hook_fbUpdateItemAsync, (void **)&gOrigFBUpdateItemAsync);
    SRLReplaceMethod(fbKcCls, "removeItem:", (IMP)hook_fbRemoveItemSync, (void **)&gOrigFBRemoveItemSync);
    SRLReplaceMethod(fbKcCls, "removeItemWithTargetQueue:onSuccess:onError:", (IMP)hook_fbRemoveItemAsync, (void **)&gOrigFBRemoveItemAsync);
}

static void SRLInstallFBSessionHooksLocked(void) {
    Class storeCls = objc_getClass("FBAPISessionStore");
    if (!storeCls) return;
    gFBSessionInstalled = YES;

    Class fbPersisterCls = objc_getClass("FBCachedCredentialsPersister");
    SRLReplaceMethod(fbPersisterCls, "initWithKeychainController:availability:", (IMP)hook_fbInitPersister, (void **)&gOrigFBInitPersister);

    SRLReplaceMethod(storeCls, "initWithAppGroup:", (IMP)hook_fbInitSessionStoreAppGroup, (void **)&gOrigFBInitSessionStoreAppGroup);
    SRLReplaceMethod(storeCls, "resetSessionStore", (IMP)hook_fbResetSessionStore, (void **)&gOrigFBResetSessionStore);
    SRLReplaceMethod(storeCls, "completedLoginWithProfile:userStorageServerKey:httpCookies:actingViewerInfo:delegatePageViewerInfo:underlyingAccountUser:analyticsClaim:", (IMP)hook_fbCompletedLogin, (void **)&gOrigFBCompletedLogin);
    SRLReplaceMethod(storeCls, "completedSwitchProfileWithProfile:userStorageServerKey:httpCookies:actingViewerInfo:delegatePageViewerInfo:underlyingAccountUser:analyticsClaim:didLogin:", (IMP)hook_fbCompletedSwitch, (void **)&gOrigFBCompletedSwitch);

    Class uuidMgrCls = objc_getClass("FBAPISessionLoginUUIDManager");
    SRLReplaceMethod(uuidMgrCls, "doesLoginUUIDMatchUserDefaults:", (IMP)hook_fbDoesUUIDMatch, (void **)&gOrigFBDoesUUIDMatch);
    SRLReplaceMethod(uuidMgrCls, "persistLoginUUIDToUserDefaults:", (IMP)hook_fbPersistUUID, (void **)&gOrigFBPersistUUID);
    SRLReplaceMethod(uuidMgrCls, "clearLoginUUIDFromUserDefaults", (IMP)hook_fbClearUUID, (void **)&gOrigFBClearUUID);

    Class uidCacheCls = objc_getClass("FBAPISessionLoggedInUserIDCache");
    SRLReplaceMethod(uidCacheCls, "deleteLoggedInUserIDFromCache", (IMP)hook_fbDeleteLoggedInUIDCache, (void **)&gOrigFBDeleteLoggedInUIDCache);
    Class cookiesMgrCls = objc_getClass("FBAPISessionHTTPCookiesManager");
    SRLReplaceMethod(cookiesMgrCls, "deletePersistedHTTPCookies", (IMP)hook_fbDeletePersistedCookies, (void **)&gOrigFBDeletePersistedCookies);

    Class logoutVCCls = objc_getClass("FBLogoutViewController");
    SRLReplaceMethod(logoutVCCls, "initWithAccessToken:logoutReason:logoutSource:session:logoutSuccessfulBlock:", (IMP)hook_fbLogoutVC5, (void **)&gOrigFBLogoutVC5);
    SRLReplaceMethod(logoutVCCls, "initWithAccessToken:logoutReason:logoutSource:session:logoutSuccessfulBlock:targetProfileName:targetProfilePicUrl:", (IMP)hook_fbLogoutVC7, (void **)&gOrigFBLogoutVC7);

    Class loginHelperCls = objc_getClass("FBAppSessionLoginHelper");
    SRLReplaceMethod(loginHelperCls, "initWithAPISessionStore:rootWindow:application:delegate:", (IMP)hook_fbInitLoginHelperStore, (void **)&gOrigFBInitLoginHelperStore);
    SRLReplaceMethod(loginHelperCls, "presentLoginUIFromRootWindow", (IMP)hook_fbPresentLoginUI, (void **)&gOrigFBPresentLoginUI);
    SRLReplaceMethod(loginHelperCls, "performSwitchUserWithContext:", (IMP)hook_fbPerformSwitchUser, (void **)&gOrigFBPerformSwitchUser);
    SRLReplaceMethod(loginHelperCls, "queryUserSwitchWithContext:horizontalSwitchLoggingData:userSession:", (IMP)hook_fbQueryUserSwitch, (void **)&gOrigFBQueryUserSwitch);
    SRLReplaceMethod(loginHelperCls, "loginUserWithProfileSwitchParameters:didReactivateCachedUserSession:", (IMP)hook_fbLoginProfileSwitch, (void **)&gOrigFBLoginProfileSwitch);
    SRLReplaceMethod(loginHelperCls, "loginUserWithMetaAccount:metaToken:profileID:profileToken:claim:didReactivateCachedUserSession:", (IMP)hook_fbLoginMetaAccount, (void **)&gOrigFBLoginMetaAccount);
    SRLReplaceMethod(loginHelperCls, "loginNewlyRegisteredUser:nonce:ssoServerRequestId:", (IMP)hook_fbLoginNewRegUser, (void **)&gOrigFBLoginNewRegUser);
}

static void SRLInstallFBMainHooksLocked(void) {
    Class legacyCtrlCls = objc_getClass("FBLegacyAppSessionController");
    if (!legacyCtrlCls) return;
    gFBMainInstalled = YES;
    SRLReplaceMethod(legacyCtrlCls, "_handleInvalidAccessToken:", (IMP)hook_fbHandleInvalidToken, (void **)&gOrigFBHandleInvalidToken);
}


static void W00TAntiInstallHooksIfReady(void) {
    os_unfair_lock_lock(&gInstallLock);
    if (!gFoundationInstalled)   SRLInstallFoundationHooksLocked();
    if (!gMessengerAppInstalled) SRLInstallMessengerAppHooksLocked();
    if (!gMessengerDEKInstalled) SRLInstallMessengerDEKHooksLocked();
    if (!gLSAuthUtilsInstalled)  SRLInstallLSAuthUtilsHooksLocked();
    if (!gFXInstalled)           SRLInstallFXHooksLocked();
    if (!gLSEngineInstalled)     SRLInstallLSEngineHooksLocked();
    if (!gFBKeychainInstalled)   SRLInstallFBKeychainHooksLocked();
    if (!gFBSessionInstalled)    SRLInstallFBSessionHooksLocked();
    if (!gFBMainInstalled)       SRLInstallFBMainHooksLocked();
    SRLInstallMsysFunctionHooksLocked();
    os_unfair_lock_unlock(&gInstallLock);
}

static void W00TAntiImageAddedCallback(const struct mach_header *mh, intptr_t vmaddr_slide) {
    W00TAntiInstallHooksIfReady();
    SRLRebindImageMsysSymbols(mh, vmaddr_slide);
}

__attribute__((constructor))
static void W00TAntiInit(void) {
    @autoreleasepool {
        NSString *bundlePath = [[NSBundle mainBundle] bundlePath];
        gIsAppExtension = [bundlePath hasSuffix:@".appex"];
        // Extensions share the keychain but not the app sandbox/vault, so leave them untouched.
        if (gIsAppExtension) return;
        W00TAntiInstallHooksIfReady();
        // Always register dyld image callback so lazy-loaded frameworks get hooked on load.
        _dyld_register_func_for_add_image(W00TAntiImageAddedCallback);
        SRLLog(@"w00tanti loaded in %@", [[NSBundle mainBundle] bundleIdentifier]);
        // Flush pending vault writes before the app can be suspended or killed from the switcher.
        for (NSString *flushName in @[@"UIApplicationWillResignActiveNotification",
                                      @"UIApplicationDidEnterBackgroundNotification",
                                      @"UIApplicationWillTerminateNotification"]) {
            [[NSNotificationCenter defaultCenter] addObserverForName:flushName
                                                              object:nil
                                                               queue:nil
                                                          usingBlock:^(NSNotification *note) {
                (void)note;
                dispatch_sync(SRLVaultQueue(), ^{
                    @autoreleasepool {
                        SRLFlushVaultLocked();
                    }
                });
                dispatch_async(SRLLogQueue(), ^{
                    @autoreleasepool {
                        SRLFlushLogLocked();
                    }
                });
            }];
        }
        {
            [[NSNotificationCenter defaultCenter] addObserverForName:kSRLNotifProtectedDataAv
                                                              object:nil
                                                               queue:nil
                                                          usingBlock:^(NSNotification *note) {
                (void)note;
                dispatch_async(SRLVaultQueue(), ^{
                    @autoreleasepool {
                        (void)SRLLoadVaultLocked();
                    }
                    if (!SRLIsSessionTeardownAllowed()) {
                        dispatch_async(dispatch_get_global_queue(QOS_CLASS_UTILITY, 0), ^{
                            @autoreleasepool {
                                NSString *lsUUID = SRLVaultGetUUIDForKey(@"loginUUID", @"lsItems", kSRLServiceMessenger);
                                if ([lsUUID length] > 0) SRLSyncLoginUUIDToDefaults(lsUUID, NO);
                                NSString *fbUUID = SRLVaultGetUUIDForKey(@"fbLoginUUID", @"fbItems", kSRLServiceFBGraph);
                                if ([fbUUID length] > 0) SRLSyncLoginUUIDToDefaults(fbUUID, YES);
                            }
                        });
                    }
                });
            }];
        }
    }
}
