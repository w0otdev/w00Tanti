#pragma once

#import <UIKit/UIKit.h>
#import <objc/runtime.h>
#import <stdatomic.h>

// Design values derived from RegramDev/Regram-ios (Telegram iOS Liquid Glass).
// Re-implemented independently in Objective-C for Messenger 591.

typedef NS_ENUM(NSInteger, W00TRezaThemePreset) {
    W00TRezaThemeDayClassic = 0, // Green outgoing (#E1FFC7) + 4-color gradient wallpaper (Reza default)
    W00TRezaThemeDayBlue    = 1, // Blue gradient outgoing (#57B2E0 -> #0088FF) + clean canvas
    W00TRezaThemeBubbleless = 2, // Minimalist plain page (#F9F9FB / #141415), soft outgoing tint
};

typedef NS_OPTIONS(uint32_t, W00TRezaFeatureFlags) {
    W00TRezaEnabled            = 1u << 0,
    W00TRezaFontSFPro          = 1u << 1,
    W00TRezaPalette            = 1u << 2,
    W00TRezaBubbles            = 1u << 3,
    W00TRezaBubbleTail         = 1u << 4,
    W00TRezaInBubbleStatus     = 1u << 5,
    W00TRezaWallpaper          = 1u << 6,
    W00TRezaWallpaperPattern   = 1u << 7,
    W00TRezaForceThemeOverride = 1u << 8,
    W00TRezaInboxStyle         = 1u << 9,
    W00TRezaInboxSeparators    = 1u << 10,
    W00TRezaInboxCompact       = 1u << 11,
    W00TRezaInboxHideTray      = 1u << 12,
    W00TRezaInboxChatsTitle    = 1u << 13,
    W00TRezaThreadHeader       = 1u << 14,
    W00TRezaComposer           = 1u << 15,
    W00TRezaTabBar             = 1u << 16,
    W00TRezaTabBarCompact      = 1u << 17,
    W00TRezaTabBarHideLabels   = 1u << 18,
};

static NSString *const kW00TRezaDefaultsKey     = @"W00TRezaConfig_v1";
static NSString *const kW00TRezaDidChangeNotif  = @"W00TRezaConfigDidChangeNotification";

static const uint32_t kW00TRezaDefaultFlags =
    W00TRezaEnabled |
    W00TRezaFontSFPro |
    W00TRezaPalette |
    W00TRezaBubbles |
    W00TRezaBubbleTail |
    W00TRezaInBubbleStatus |
    W00TRezaWallpaper |
    W00TRezaWallpaperPattern |
    W00TRezaInboxStyle |
    W00TRezaInboxSeparators |
    W00TRezaInboxChatsTitle |
    W00TRezaThreadHeader |
    W00TRezaComposer |
    W00TRezaTabBar;

static _Atomic(uint32_t) gRezaFlags;
static _Atomic(NSInteger) gRezaPreset;
static _Atomic(uint32_t) gRezaConfigRevision;

// Diagnostic log of installed vs skipped hooks (shown in Reza Settings).
static NSMutableArray<NSString *> *W00TRezaHookLog(void) {
    static NSMutableArray<NSString *> *log;
    static dispatch_once_t once;
    dispatch_once(&once, ^{ log = [NSMutableArray array]; });
    return log;
}

static _Atomic(int32_t) gRezaHooksOK;
static _Atomic(int32_t) gRezaHooksSkipped;

static void W00TRezaRecordHook(NSString *label, BOOL ok, NSString *reason) {
    if (ok) atomic_fetch_add_explicit(&gRezaHooksOK, 1, memory_order_relaxed);
    else atomic_fetch_add_explicit(&gRezaHooksSkipped, 1, memory_order_relaxed);
    NSMutableArray *log = W00TRezaHookLog();
    @synchronized (log) {
        NSString *line = ok
            ? [NSString stringWithFormat:@"[OK] %@", label]
            : [NSString stringWithFormat:@"[SKIP] %@ (%@)", label, reason ?: @"mismatch"];
        [log addObject:line];
    }
}

static NSURL *W00TRezaBackupURL(void) {
    NSURL *lib = [NSFileManager.defaultManager URLsForDirectory:NSLibraryDirectory
                                                      inDomains:NSUserDomainMask].firstObject;
    return [lib URLByAppendingPathComponent:@"W00TReza.plist"];
}

static void W00TRezaLoadConfig(void) {
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        NSDictionary *dict = [NSUserDefaults.standardUserDefaults dictionaryForKey:kW00TRezaDefaultsKey];
        if (![dict isKindOfClass:NSDictionary.class]) {
            dict = [NSDictionary dictionaryWithContentsOfURL:W00TRezaBackupURL() error:nil];
            if ([dict isKindOfClass:NSDictionary.class]) {
                [NSUserDefaults.standardUserDefaults setObject:dict forKey:kW00TRezaDefaultsKey];
            }
        }
        uint32_t flags = kW00TRezaDefaultFlags;
        NSInteger preset = W00TRezaThemeDayClassic;
        if ([dict isKindOfClass:NSDictionary.class]) {
            if ([dict[@"flags"] isKindOfClass:NSNumber.class]) flags = [dict[@"flags"] unsignedIntValue];
            if ([dict[@"preset"] isKindOfClass:NSNumber.class]) preset = [dict[@"preset"] integerValue];
        }
        if (preset < W00TRezaThemeDayClassic || preset > W00TRezaThemeBubbleless) preset = W00TRezaThemeDayClassic;
        atomic_store_explicit(&gRezaFlags, flags, memory_order_relaxed);
        atomic_store_explicit(&gRezaPreset, preset, memory_order_relaxed);
        atomic_store_explicit(&gRezaConfigRevision, 1, memory_order_relaxed);
    });
}

static void W00TRezaSaveConfig(uint32_t flags, NSInteger preset) {
    atomic_store_explicit(&gRezaFlags, flags, memory_order_relaxed);
    atomic_store_explicit(&gRezaPreset, preset, memory_order_relaxed);
    atomic_fetch_add_explicit(&gRezaConfigRevision, 1, memory_order_relaxed);
    NSDictionary *dict = @{@"flags": @(flags), @"preset": @(preset)};
    [NSUserDefaults.standardUserDefaults setObject:dict forKey:kW00TRezaDefaultsKey];
    [dict writeToURL:W00TRezaBackupURL() error:nil];
    dispatch_async(dispatch_get_main_queue(), ^{
        [NSNotificationCenter.defaultCenter postNotificationName:kW00TRezaDidChangeNotif object:nil];
    });
}

static inline uint32_t W00TRezaFlags(void) {
    return atomic_load_explicit(&gRezaFlags, memory_order_relaxed);
}

static inline BOOL W00TRezaMasterOn(void) {
    return (W00TRezaFlags() & W00TRezaEnabled) != 0;
}

static inline BOOL W00TRezaHas(W00TRezaFeatureFlags flag) {
    uint32_t f = W00TRezaFlags();
    return (f & W00TRezaEnabled) != 0 && (f & flag) != 0;
}

static inline W00TRezaThemePreset W00TRezaPreset(void) {
    return (W00TRezaThemePreset)atomic_load_explicit(&gRezaPreset, memory_order_relaxed);
}

static inline uint32_t W00TRezaRevision(void) {
    return atomic_load_explicit(&gRezaConfigRevision, memory_order_relaxed);
}

static inline UIColor *W00TRezaHex(uint32_t rgb, CGFloat alpha) {
    return [UIColor colorWithRed:((rgb >> 16) & 0xFF) / 255.0
                           green:((rgb >> 8) & 0xFF) / 255.0
                            blue:(rgb & 0xFF) / 255.0
                           alpha:alpha];
}

static inline BOOL W00TRezaIsDark(UITraitCollection *traits) {
    if (traits && traits.userInterfaceStyle != UIUserInterfaceStyleUnspecified) {
        return traits.userInterfaceStyle == UIUserInterfaceStyleDark;
    }
    UIUserInterfaceStyle cur = UITraitCollection.currentTraitCollection.userInterfaceStyle;
    if (cur != UIUserInterfaceStyleUnspecified) return cur == UIUserInterfaceStyleDark;
    if (NSThread.isMainThread) {
        for (UIScene *s in UIApplication.sharedApplication.connectedScenes) {
            if (![s isKindOfClass:UIWindowScene.class]) continue;
            for (UIWindow *w in ((UIWindowScene *)s).windows) {
                if (w.isKeyWindow && w.traitCollection.userInterfaceStyle != UIUserInterfaceStyleUnspecified) {
                    return w.traitCollection.userInterfaceStyle == UIUserInterfaceStyleDark;
                }
            }
        }
    }
    return NO;
}

// --- Reza / Telegram iOS exact palette helpers ---

static inline UIColor *W00TRezaAccentColor(BOOL dark) {
    return dark ? UIColor.whiteColor : W00TRezaHex(0x0088FF, 1.0);
}

// Primary filled buttons in Messenger always render white text (text.alwaysWhite)
// on top of button.primary, so keep a high-contrast Telegram blue in dark mode too.
static inline UIColor *W00TRezaButtonPrimaryColor(BOOL dark) {
    return dark ? W00TRezaHex(0x2E89FF, 1.0) : W00TRezaHex(0x0088FF, 1.0);
}

static inline UIColor *W00TRezaRootBg(BOOL dark) {
    if (W00TRezaPreset() == W00TRezaThemeBubbleless) {
        return dark ? W00TRezaHex(0x141415, 1.0) : W00TRezaHex(0xF9F9FB, 1.0);
    }
    return dark ? UIColor.blackColor : UIColor.whiteColor;
}

static inline UIColor *W00TRezaGroupedBg(BOOL dark) {
    return dark ? UIColor.blackColor : W00TRezaHex(0xEFEFF4, 1.0);
}

static inline UIColor *W00TRezaNavBg(BOOL dark) {
    return dark ? W00TRezaHex(0x1D1D1D, 0.90) : W00TRezaHex(0xF2F2F2, 0.90);
}

static inline UIColor *W00TRezaSeparatorColor(BOOL dark) {
    return dark ? W00TRezaHex(0x545458, 0.55) : W00TRezaHex(0xC8C7CC, 1.0);
}

static inline UIColor *W00TRezaPrimaryText(BOOL dark) {
    return dark ? UIColor.whiteColor : UIColor.blackColor;
}

static inline UIColor *W00TRezaSecondaryText(BOOL dark) {
    return dark ? W00TRezaHex(0x8D8D93, 1.0) : W00TRezaHex(0x8E8E93, 1.0);
}

static inline UIColor *W00TRezaNavSubtitleText(BOOL dark) {
    return dark ? W00TRezaHex(0xFFFFFF, 0.50) : W00TRezaHex(0x787878, 1.0);
}

static inline UIColor *W00TRezaOnlineDotColor(void) {
    return W00TRezaHex(0x4CC91F, 1.0);
}

static inline UIColor *W00TRezaBadgeBg(BOOL dark) {
    return dark ? UIColor.whiteColor : W00TRezaHex(0x0088FF, 1.0);
}

static inline UIColor *W00TRezaBadgeText(BOOL dark) {
    return dark ? UIColor.blackColor : UIColor.whiteColor;
}

static inline UIColor *W00TRezaIncomingBubbleFill(BOOL dark) {
    if (dark) return W00TRezaHex(0x1D1D1D, 0.92);
    return W00TRezaPreset() == W00TRezaThemeDayBlue ? W00TRezaHex(0xF1F1F4, 1.0) : UIColor.whiteColor;
}

// Returns array of 2 UIColors [top, bottom] for outgoing bubble gradient (solid when equal).
static inline NSArray<UIColor *> *W00TRezaOutgoingBubbleGradient(BOOL dark) {
    W00TRezaThemePreset preset = W00TRezaPreset();
    if (preset == W00TRezaThemeBubbleless) {
        UIColor *c = dark ? W00TRezaHex(0x2B5435, 1.0) : W00TRezaHex(0xE1FFC7, 1.0);
        return @[c, c];
    }
    if (dark) {
        return @[W00TRezaHex(0x61BCF9, 1.0), W00TRezaHex(0x0088FF, 1.0)];
    }
    if (preset == W00TRezaThemeDayBlue) {
        return @[W00TRezaHex(0x57B2E0, 1.0), W00TRezaHex(0x0088FF, 1.0)];
    }
    UIColor *classic = W00TRezaHex(0xE1FFC7, 1.0);
    return @[classic, classic];
}

static inline UIColor *W00TRezaBubbleStrokeColor(BOOL dark) {
    if (dark) return nil;
    return W00TRezaPreset() == W00TRezaThemeDayClassic ? W00TRezaHex(0x000000, 0.14) : nil;
}

static inline UIColor *W00TRezaBubbleTextColor(BOOL dark, BOOL isSelfSent) {
    if (dark) return UIColor.whiteColor;
    if (isSelfSent && W00TRezaPreset() == W00TRezaThemeDayBlue) return UIColor.whiteColor;
    return UIColor.blackColor;
}

static inline UIColor *W00TRezaBubbleTimestampColor(BOOL dark, BOOL isSelfSent) {
    if (dark) return W00TRezaHex(0xFFFFFF, 0.55);
    if (isSelfSent) {
        if (W00TRezaPreset() == W00TRezaThemeDayBlue) return W00TRezaHex(0xFFFFFF, 0.72);
        return W00TRezaHex(0x008C09, 0.80);
    }
    return W00TRezaHex(0x77828C, 1.0);
}

static inline UIColor *W00TRezaBubbleCheckColor(BOOL dark) {
    if (dark) return UIColor.whiteColor;
    return W00TRezaPreset() == W00TRezaThemeDayBlue ? UIColor.whiteColor : W00TRezaHex(0x19C700, 1.0);
}

static inline UIColor *W00TRezaInputPanelBg(BOOL dark, BOOL hasWallpaper) {
    if (dark) return hasWallpaper ? W00TRezaHex(0x1D1D1D, 0.90) : UIColor.blackColor;
    return hasWallpaper ? W00TRezaHex(0xF2F2F2, 0.90) : UIColor.whiteColor;
}

static inline UIColor *W00TRezaInputFieldBg(BOOL dark) {
    return dark ? W00TRezaHex(0xFFFFFF, 0.14) : W00TRezaHex(0xFFFFFF, 0.85);
}

static inline UIColor *W00TRezaInputFieldStroke(BOOL dark) {
    return dark ? W00TRezaHex(0xFFFFFF, 0.12) : W00TRezaHex(0x000000, 0.10);
}

static inline UIColor *W00TRezaInputPlaceholder(BOOL dark) {
    return dark ? W00TRezaHex(0xFFFFFF, 0.48) : W00TRezaHex(0x000000, 0.40);
}

static inline UIColor *W00TRezaSendButtonBg(BOOL dark) {
    return dark ? UIColor.whiteColor : W00TRezaHex(0x0088FF, 1.0);
}

static inline UIColor *W00TRezaSendButtonGlyph(BOOL dark) {
    return dark ? UIColor.blackColor : UIColor.whiteColor;
}

// Forward declaration implemented in W00TReza.m to refresh visible windows immediately.
static void W00TRezaRefreshAllWindows(void);
