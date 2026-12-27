// W00TReza.dylib — Reza (Telegram iOS Liquid Glass) skin for Messenger 591.
// Standalone ARC dylib; chains all original implementations so it coexists
// cleanly with W00TW34K.dylib, w00tanti.dylib, and MessengerPlus.dylib (LEM).

#import <UIKit/UIKit.h>
#import <QuartzCore/QuartzCore.h>
#import <mach-o/dyld.h>
#import <objc/message.h>
#import <objc/runtime.h>
#import <os/lock.h>
#import <stdatomic.h>
#import <string.h>

#import "W00TRezaConfig.h"
#import "W00TRezaSettings.h"

// ============================================================================
// 0. Runtime helpers & safe ABI-checked hook installer
// ============================================================================

static os_unfair_lock gRezaInstallLock = OS_UNFAIR_LOCK_INIT;
static BOOL gRezaHooksInstalled = NO;
static _Atomic(BOOL) gRezaWatchImages = NO;

static BOOL W00TRezaIsMessengerApp(void) {
    if ([NSBundle.mainBundle.bundlePath hasSuffix:@".appex"]) return NO;
    return objc_getClass("LSAppDelegate") != Nil && objc_getClass("MSGInboxViewController") != Nil;
}

static BOOL W00TRezaHookOnClass(Class target, BOOL isClassMethod, const char *selName,
                                const char *expectedEncoding, IMP replacement, void **origOut) {
    NSString *label = [NSString stringWithFormat:@"%c[%s %s]",
                       isClassMethod ? '+' : '-',
                       target ? class_getName(target) : "(nil)", selName];
    if (!target) {
        W00TRezaRecordHook(label, NO, @"class missing");
        return NO;
    }
    if (*origOut) return YES;
    Class cls = isClassMethod ? object_getClass(target) : target;
    SEL sel = sel_registerName(selName);
    Method m = class_getInstanceMethod(cls, sel);
    if (!m) {
        W00TRezaRecordHook(label, NO, @"method missing");
        return NO;
    }
    if (m == class_getInstanceMethod(class_getSuperclass(cls), sel)) {
        W00TRezaRecordHook(label, NO, @"inherited only");
        return NO;
    }
    const char *enc = method_getTypeEncoding(m);
    if (expectedEncoding && (!enc || strcmp(enc, expectedEncoding) != 0)) {
        W00TRezaRecordHook(label, NO, [NSString stringWithFormat:@"enc=%s", enc ?: "null"]);
        return NO;
    }
    *origOut = (void *)method_setImplementation(m, replacement);
    W00TRezaRecordHook(label, YES, nil);
    return YES;
}

static inline BOOL W00TRezaHook(Class cls, const char *sel, const char *enc, IMP rep, void **orig) {
    return W00TRezaHookOnClass(cls, NO, sel, enc, rep, orig);
}

static inline BOOL W00TRezaHookClass(Class cls, const char *sel, const char *enc, IMP rep, void **orig) {
    return W00TRezaHookOnClass(cls, YES, sel, enc, rep, orig);
}

static Ivar W00TRezaCheckedIvar(Class cls, const char *name, const char *expectedPrefix) {
    if (!cls) return NULL;
    Ivar iv = class_getInstanceVariable(cls, name);
    if (!iv) return NULL;
    if (expectedPrefix) {
        const char *enc = ivar_getTypeEncoding(iv);
        if (!enc || strncmp(enc, expectedPrefix, strlen(expectedPrefix)) != 0) return NULL;
    }
    return iv;
}

static inline id W00TRezaGetObjIvar(id obj, Ivar iv) {
    return (obj && iv) ? object_getIvar(obj, iv) : nil;
}

static inline BOOL W00TRezaGetBoolIvar(id obj, Ivar iv) {
    if (!obj || !iv) return NO;
    BOOL val = NO;
    memcpy(&val, (const uint8_t *)(__bridge const void *)obj + ivar_getOffset(iv), sizeof(val));
    return val;
}

static BOOL W00TRezaThemeIsDark(id mdsTheme, UITraitCollection *traits) {
    if (mdsTheme) {
        SEL optSel = sel_registerName("themeOption");
        if ([mdsTheme respondsToSelector:optSel]) {
            NSInteger opt = ((NSInteger (*)(id, SEL))objc_msgSend)(mdsTheme, optSel);
            if (opt == 1) return YES;
            if (opt == 0) {
                // Respect explicit dark traits on modal/system sheets even when themeOption reports 0.
                if (traits && traits.userInterfaceStyle == UIUserInterfaceStyleDark) return YES;
                return NO;
            }
        }
    }
    return W00TRezaIsDark(traits);
}

static BOOL W00TRezaThreadThemeIsCustom(id lsThreadTheme) {
    if (!lsThreadTheme) return NO;
    SEL customSel = sel_registerName("hasCustomizedBackground");
    if ([lsThreadTheme respondsToSelector:customSel]) {
        if (((BOOL (*)(id, SEL))objc_msgSend)(lsThreadTheme, customSel)) return YES;
    }
    return NO;
}

static BOOL W00TRezaShouldStyleThreadTheme(id lsThreadTheme) {
    if (W00TRezaHas(W00TRezaForceThemeOverride)) return YES;
    return !W00TRezaThreadThemeIsCustom(lsThreadTheme);
}

// ============================================================================
// 1. Typography: swap Messenger's Optimistic / Facebook Sans to SF Pro
// ============================================================================

static UIFont *(*gOrigFontWithName)(id, SEL, NSString *, CGFloat);
static UIFont *(*gOrigFontWithDescriptor)(id, SEL, UIFontDescriptor *, CGFloat);
static _Thread_local BOOL gRezaInFontHook = NO;

static BOOL W00TRezaIsMessengerFontName(NSString *name) {
    if (![name isKindOfClass:NSString.class] || !name.length) return NO;
    NSRange rOpt = [name rangeOfString:@"Optimistic" options:NSCaseInsensitiveSearch];
    if (rOpt.location != NSNotFound) return YES;
    NSRange rFB = [name rangeOfString:@"Facebook" options:NSCaseInsensitiveSearch];
    return rFB.location != NSNotFound;
}

static UIFontWeight W00TRezaWeightFromFontName(NSString *name) {
    if ([name rangeOfString:@"Black" options:NSCaseInsensitiveSearch].location != NSNotFound) return UIFontWeightBlack;
    if ([name rangeOfString:@"Heavy" options:NSCaseInsensitiveSearch].location != NSNotFound) return UIFontWeightHeavy;
    if ([name rangeOfString:@"Semibold" options:NSCaseInsensitiveSearch].location != NSNotFound ||
        [name rangeOfString:@"SemiBold" options:NSCaseInsensitiveSearch].location != NSNotFound ||
        [name rangeOfString:@"Demi" options:NSCaseInsensitiveSearch].location != NSNotFound) return UIFontWeightSemibold;
    if ([name rangeOfString:@"Bold" options:NSCaseInsensitiveSearch].location != NSNotFound ||
        [name rangeOfString:@"_Bd" options:NSCaseInsensitiveSearch].location != NSNotFound) return UIFontWeightBold;
    if ([name rangeOfString:@"Medium" options:NSCaseInsensitiveSearch].location != NSNotFound) return UIFontWeightMedium;
    if ([name rangeOfString:@"Light" options:NSCaseInsensitiveSearch].location != NSNotFound) return UIFontWeightLight;
    if ([name rangeOfString:@"Thin" options:NSCaseInsensitiveSearch].location != NSNotFound) return UIFontWeightThin;
    return UIFontWeightRegular;
}

static UIFont *W00TRezaSFProFont(CGFloat size, UIFontWeight weight, BOOL italic) {
    UIFont *base = [UIFont systemFontOfSize:size weight:weight];
    if (!italic) return base;
    UIFontDescriptor *desc = [base.fontDescriptor fontDescriptorWithSymbolicTraits:UIFontDescriptorTraitItalic];
    if (!desc) return base;
    return gOrigFontWithDescriptor
        ? gOrigFontWithDescriptor(UIFont.class, @selector(fontWithDescriptor:size:), desc, size)
        : [UIFont fontWithDescriptor:desc size:size];
}

static UIFont *hook_fontWithName(id cls, SEL cmd, NSString *name, CGFloat size) {
    if (gRezaInFontHook || !W00TRezaHas(W00TRezaFontSFPro) || !W00TRezaIsMessengerFontName(name)) {
        return gOrigFontWithName(cls, cmd, name, size);
    }
    gRezaInFontHook = YES;
    BOOL italic = [name rangeOfString:@"Italic" options:NSCaseInsensitiveSearch].location != NSNotFound ||
                  [name rangeOfString:@"Oblique" options:NSCaseInsensitiveSearch].location != NSNotFound;
    UIFont *result = W00TRezaSFProFont(size > 0 ? size : 17.0, W00TRezaWeightFromFontName(name), italic);
    gRezaInFontHook = NO;
    return result ?: gOrigFontWithName(cls, cmd, name, size);
}

static UIFont *hook_fontWithDescriptor(id cls, SEL cmd, UIFontDescriptor *descriptor, CGFloat size) {
    if (gRezaInFontHook || !W00TRezaHas(W00TRezaFontSFPro) || !descriptor) {
        return gOrigFontWithDescriptor(cls, cmd, descriptor, size);
    }
    NSString *psName = descriptor.postscriptName;
    NSString *family = descriptor.fontAttributes[UIFontDescriptorFamilyAttribute];
    if (!W00TRezaIsMessengerFontName(psName) && !W00TRezaIsMessengerFontName(family)) {
        return gOrigFontWithDescriptor(cls, cmd, descriptor, size);
    }
    gRezaInFontHook = YES;
    CGFloat pt = size > 0 ? size : (descriptor.pointSize > 0 ? descriptor.pointSize : 17.0);
    NSDictionary *traits = descriptor.fontAttributes[UIFontDescriptorTraitsAttribute];
    NSNumber *weightNum = [traits isKindOfClass:NSDictionary.class] ? traits[UIFontWeightTrait] : nil;
    UIFontWeight weight = [weightNum isKindOfClass:NSNumber.class]
        ? (UIFontWeight)weightNum.doubleValue
        : W00TRezaWeightFromFontName(psName ?: family ?: @"");
    BOOL italic = (descriptor.symbolicTraits & UIFontDescriptorTraitItalic) != 0;
    UIFont *result = W00TRezaSFProFont(pt, weight, italic);
    gRezaInFontHook = NO;
    return result ?: gOrigFontWithDescriptor(cls, cmd, descriptor, size);
}

// ============================================================================
// 2. Global Palette: dynamic MDSColorBloks token map + MDSTheme hooks
// ============================================================================

typedef NS_ENUM(uint8_t, W00TRezaColorRole) {
    W00TRezaRoleNone = 0,
    W00TRezaRoleAccent,
    W00TRezaRoleButtonPrimary,
    W00TRezaRoleOnlineDot,
    W00TRezaRoleRootBg,
    W00TRezaRoleGroupedBg,
    W00TRezaRoleElevatedBg,
    W00TRezaRoleSelectedBg,
    W00TRezaRoleSeparator,
    W00TRezaRoleTextPrimary,
    W00TRezaRoleTextSecondary,
    W00TRezaRoleTextPlaceholder,
    W00TRezaRoleIconInactive,
    W00TRezaRoleDestructive,
};

static NSDictionary<NSNumber *, NSNumber *> *gRezaColorRoleMap;
static Class gRezaAppThemeClass;
static Class gRezaThreadThemeClass;
static Class gRezaLSThreadThemeClass;
static Ivar gRezaDefaultChromeIvar;

static UIColor *(*gOrigMDSColor)(id, SEL, NSInteger, UITraitCollection *);
static id (*gOrigMDSCacheKey)(id, SEL);
static id (*gOrigMDSCacheKeyForView)(id, SEL, UIView *);

static void W00TRezaBuildColorRoleMap(void) {
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        Class bloks = objc_getClass("MDSColorBloks");
        SEL mapSel = sel_registerName("serverStringToMDSColorDictionary");
        Method m = bloks ? class_getClassMethod(bloks, mapSel) : NULL;
        if (!m || strcmp(method_getTypeEncoding(m), "@16@0:8") != 0) return;
        NSDictionary *serverMap = ((id (*)(id, SEL))objc_msgSend)(bloks, mapSel);
        if (![serverMap isKindOfClass:NSDictionary.class]) return;

        NSDictionary<NSString *, NSNumber *> *semanticRoles = @{
            @"button.primary":       @(W00TRezaRoleButtonPrimary),
            @"icon.accent":          @(W00TRezaRoleAccent),
            @"icon.selected":        @(W00TRezaRoleAccent),
            @"badge.accent":         @(W00TRezaRoleAccent),
            @"badge.active":         @(W00TRezaRoleOnlineDot),
            @"background.surface":   @(W00TRezaRoleRootBg),
            @"background.tableView": @(W00TRezaRoleRootBg),
            @"background.wash":      @(W00TRezaRoleGroupedBg),
            @"background.elevation": @(W00TRezaRoleElevatedBg),
            @"background.card":      @(W00TRezaRoleElevatedBg),
            @"background.selected":  @(W00TRezaRoleSelectedBg),
            @"background.line":      @(W00TRezaRoleSeparator),
            @"text.primary":         @(W00TRezaRoleTextPrimary),
            @"text.secondary":       @(W00TRezaRoleTextSecondary),
            @"text.tertiary":        @(W00TRezaRoleTextSecondary),
            @"text.placeholder":     @(W00TRezaRoleTextPlaceholder),
            @"icon.inactive":        @(W00TRezaRoleIconInactive),
            @"badge.red":            @(W00TRezaRoleDestructive),
            @"button.destructive":   @(W00TRezaRoleDestructive),
            @"icon.destructive":     @(W00TRezaRoleDestructive),
        };
        NSMutableDictionary<NSNumber *, NSNumber *> *byID = [NSMutableDictionary dictionary];
        for (NSString *key in semanticRoles) {
            NSNumber *tokenID = serverMap[key];
            if ([tokenID isKindOfClass:NSNumber.class]) {
                byID[tokenID] = semanticRoles[key];
            }
        }
        gRezaColorRoleMap = [byID copy];
    });
}

static BOOL W00TRezaThemeAllowsOverride(id theme) {
    if (!theme) return NO;
    if (object_getClass(theme) == gRezaAppThemeClass) return YES;
    if (object_getClass(theme) != gRezaThreadThemeClass) return NO;
    if (W00TRezaHas(W00TRezaForceThemeOverride)) return YES;
    SEL ttSel = sel_registerName("threadTheme");
    if (![theme respondsToSelector:ttSel]) return NO;
    id lsTheme = ((id (*)(id, SEL))objc_msgSend)(theme, ttSel);
    if (![lsTheme isKindOfClass:gRezaLSThreadThemeClass]) return NO;
    if (gRezaDefaultChromeIvar && !W00TRezaGetBoolIvar(lsTheme, gRezaDefaultChromeIvar)) return NO;
    return !W00TRezaThreadThemeIsCustom(lsTheme);
}

static UIColor *W00TRezaColorForRole(W00TRezaColorRole role, BOOL dark) {
    switch (role) {
        case W00TRezaRoleAccent:          return W00TRezaAccentColor(dark);
        case W00TRezaRoleButtonPrimary:   return W00TRezaButtonPrimaryColor(dark);
        case W00TRezaRoleOnlineDot:       return W00TRezaOnlineDotColor();
        case W00TRezaRoleRootBg:          return W00TRezaRootBg(dark);
        case W00TRezaRoleGroupedBg:       return W00TRezaGroupedBg(dark);
        case W00TRezaRoleElevatedBg:      return dark ? W00TRezaHex(0x1C1C1D, 1.0) : UIColor.whiteColor;
        case W00TRezaRoleSelectedBg:      return dark ? W00TRezaHex(0x2C2C2E, 1.0) : W00TRezaHex(0xE5E5EA, 1.0);
        case W00TRezaRoleSeparator:       return W00TRezaSeparatorColor(dark);
        case W00TRezaRoleTextPrimary:     return W00TRezaPrimaryText(dark);
        case W00TRezaRoleTextSecondary:   return W00TRezaSecondaryText(dark);
        case W00TRezaRoleTextPlaceholder: return W00TRezaInputPlaceholder(dark);
        case W00TRezaRoleIconInactive:    return dark ? W00TRezaHex(0x8D8D93, 1.0) : W00TRezaHex(0x959595, 1.0);
        case W00TRezaRoleDestructive:     return dark ? W00TRezaHex(0xEB5545, 1.0) : W00TRezaHex(0xFF3B30, 1.0);
        default: return nil;
    }
}

static UIColor *hook_MDSColor(id theme, SEL cmd, NSInteger token, UITraitCollection *traits) {
    if (W00TRezaHas(W00TRezaPalette) && W00TRezaThemeAllowsOverride(theme)) {
        if (!gRezaColorRoleMap) W00TRezaBuildColorRoleMap();
        NSNumber *roleNum = gRezaColorRoleMap[@(token)];
        if (roleNum) {
            BOOL dark = W00TRezaThemeIsDark(theme, traits);
            UIColor *c = W00TRezaColorForRole((W00TRezaColorRole)roleNum.unsignedCharValue, dark);
            if (c) return c;
        }
    }
    return gOrigMDSColor(theme, cmd, token, traits);
}

static id W00TRezaTagCacheKey(id theme, id key) {
    if (!key || !W00TRezaHas(W00TRezaPalette) || !W00TRezaThemeAllowsOverride(theme)) return key;
    uint32_t rev = W00TRezaRevision();
    if ([key isKindOfClass:NSString.class]) {
        return [key stringByAppendingFormat:@"-reza-%u-%ld", rev, (long)W00TRezaPreset()];
    }
    if ([key isKindOfClass:objc_getClass("MDSThemeValueCacheKey")]) {
        return @[key, @"reza", @(rev), @(W00TRezaPreset())];
    }
    return key;
}

static id hook_MDSCacheKey(id theme, SEL cmd) {
    return W00TRezaTagCacheKey(theme, gOrigMDSCacheKey(theme, cmd));
}

static id hook_MDSCacheKeyForView(id theme, SEL cmd, UIView *view) {
    return W00TRezaTagCacheKey(theme, gOrigMDSCacheKeyForView(theme, cmd, view));
}

// ============================================================================
// 3. Message Bubbles, Concave Telegram Tail, In-Bubble Status & Wallpaper
// ============================================================================

@interface W00TRezaRowMeta : NSObject
@property (nonatomic, assign) BOOL isSelfSent;
@property (nonatomic, assign) BOOL groupsPrev;
@property (nonatomic, assign) BOOL groupsNext;
@property (nonatomic, assign) BOOL isAdmin;
@property (nonatomic, assign) BOOL known;
@end

@implementation W00TRezaRowMeta
@end

static char kRezaRowMetaKey;
static char kRezaBubbleFillLayerKey;
static char kRezaBubbleStrokeLayerKey;
static char kRezaBubbleStatusViewKey;
static char kRezaWallpaperViewKey;

static Class gRowCellClass;
static Class gBubbleViewClass;
static Class gRowExtrasClass;
static Class gSeenHeadsClass;
static Ivar gRowCellBubbleIvar;
static Ivar gRowCellBodyIvar;
static Ivar gRowCellTimestampIvar;
static Ivar gRowCellUnderMsgIvar;
static Ivar gRowCellThreadThemeIvar;
static Ivar gBubbleGradViewIvar;
static Ivar gBubbleOverlayViewIvar;

static double (*gOrigSmallRadius)(id, SEL);
static double (*gOrigLargeRadius)(id, SEL);
static UIColor *(*gOrigBubbleTextColor)(id, SEL, id, id, id, id, id, BOOL);
static void (*gOrigDidBindRow)(id, SEL, id, id, id);
static void (*gOrigRowPrepareForReuse)(id, SEL);
static void (*gOrigRowLayout)(id, SEL);
static void (*gOrigBubbleLayout)(id, SEL);
static void (*gOrigThreadSetBgView)(id, SEL, UIView *);
static void (*gOrigThreadViewLayout)(id, SEL);

static double hook_smallCornerRadius(id self, SEL cmd) {
    if (W00TRezaHas(W00TRezaBubbles) && W00TRezaShouldStyleThreadTheme(self)) return 8.0;
    return gOrigSmallRadius(self, cmd);
}

static double hook_largeCornerRadius(id self, SEL cmd) {
    if (W00TRezaHas(W00TRezaBubbles) && W00TRezaShouldStyleThreadTheme(self)) return 16.0;
    return gOrigLargeRadius(self, cmd);
}

static UIColor *hook_bubbleTextForegroundColor(id cls, SEL cmd, id mailbox, id messageModel,
                                               id sessionId, id threadTheme, id appTheme, BOOL isSelfSent) {
    if (W00TRezaHas(W00TRezaBubbles) && W00TRezaShouldStyleThreadTheme(threadTheme)) {
        BOOL dark = W00TRezaThemeIsDark(appTheme, nil);
        return W00TRezaBubbleTextColor(dark, isSelfSent);
    }
    return gOrigBubbleTextColor(cls, cmd, mailbox, messageModel, sessionId, threadTheme, appTheme, isSelfSent);
}

static W00TRezaRowMeta *W00TRezaExtractRowMeta(id row) {
    if (!row || !gRowExtrasClass) return nil;
    if (![row respondsToSelector:sel_registerName("options")]) return nil;
    W00TRezaRowMeta *meta = [W00TRezaRowMeta new];
    SEL sSelf = sel_registerName("isSelfSentForRow:");
    SEL sPrev = sel_registerName("bubbleGroupsPreviousForRow:");
    SEL sNext = sel_registerName("bubbleGroupsNextForRow:");
    SEL sAdmin = sel_registerName("isAdminMessageForRow:");
    if ([gRowExtrasClass respondsToSelector:sSelf])
        meta.isSelfSent = ((BOOL (*)(id, SEL, id))objc_msgSend)(gRowExtrasClass, sSelf, row);
    if ([gRowExtrasClass respondsToSelector:sPrev])
        meta.groupsPrev = ((BOOL (*)(id, SEL, id))objc_msgSend)(gRowExtrasClass, sPrev, row);
    if ([gRowExtrasClass respondsToSelector:sNext])
        meta.groupsNext = ((BOOL (*)(id, SEL, id))objc_msgSend)(gRowExtrasClass, sNext, row);
    if ([gRowExtrasClass respondsToSelector:sAdmin])
        meta.isAdmin = ((BOOL (*)(id, SEL, id))objc_msgSend)(gRowExtrasClass, sAdmin, row);
    meta.known = YES;
    return meta;
}

static void hook_didBindRow(id self, SEL cmd, id listVC, id row, id cell) {
    gOrigDidBindRow(self, cmd, listVC, row, cell);
    if (!cell || !W00TRezaHas(W00TRezaBubbles)) return;
    W00TRezaRowMeta *meta = W00TRezaExtractRowMeta(row);
    if (meta) {
        objc_setAssociatedObject(cell, &kRezaRowMetaKey, meta, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        if (gRowCellClass && [cell isKindOfClass:gRowCellClass]) {
            UIView *bubble = W00TRezaGetObjIvar(cell, gRowCellBubbleIvar);
            if (bubble) {
                objc_setAssociatedObject(bubble, &kRezaRowMetaKey, meta, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
                [bubble setNeedsLayout];
            }
        }
    }
}

static void hook_rowPrepareForReuse(id self, SEL cmd) {
    objc_setAssociatedObject(self, &kRezaRowMetaKey, nil, OBJC_ASSOCIATION_ASSIGN);
    UIView *bubble = W00TRezaGetObjIvar(self, gRowCellBubbleIvar);
    if (bubble) objc_setAssociatedObject(bubble, &kRezaRowMetaKey, nil, OBJC_ASSOCIATION_ASSIGN);
    gOrigRowPrepareForReuse(self, cmd);
}

// Continuous rounded rectangle with an optional concave Telegram tail extending
// 5.5 pt past the trailing (outgoing) or leading (incoming) bottom edge.
static UIBezierPath *W00TRezaBubblePath(CGRect body, BOOL trailingTail, BOOL groupsPrev,
                                        BOOL groupsNext, BOOL showTail) {
    CGFloat w = body.size.width;
    CGFloat h = body.size.height;
    CGFloat maxR = MIN(w, h) * 0.5;
    CGFloat rLarge = MIN(16.0, maxR);
    CGFloat rSmall = MIN(8.0, maxR);

    CGFloat tl = (!trailingTail && groupsPrev) ? rSmall : rLarge;
    CGFloat tr = (trailingTail && groupsPrev)  ? rSmall : rLarge;
    CGFloat bl = (!trailingTail && groupsNext) ? rSmall : rLarge;
    CGFloat br = (trailingTail && groupsNext)  ? rSmall : rLarge;

    BOOL drawTail = showTail && !groupsNext && h >= 28.0 && w >= 32.0;
    CGFloat tailW = 5.5;
    CGFloat minX = CGRectGetMinX(body), maxX = CGRectGetMaxX(body);
    CGFloat minY = CGRectGetMinY(body), maxY = CGRectGetMaxY(body);

    UIBezierPath *p = [UIBezierPath bezierPath];
    // Start at top-left after corner arc
    [p moveToPoint:CGPointMake(minX + tl, minY)];
    // Top edge + top-right corner
    [p addLineToPoint:CGPointMake(maxX - tr, minY)];
    [p addQuadCurveToPoint:CGPointMake(maxX, minY + tr) controlPoint:CGPointMake(maxX, minY)];

    if (drawTail && trailingTail) {
        // Right edge down to tail start, concave sweep out to tip, curve into bottom
        CGFloat tailStartY = MAX(minY + tr, maxY - 14.0);
        [p addLineToPoint:CGPointMake(maxX, tailStartY)];
        [p addCurveToPoint:CGPointMake(maxX + tailW, maxY - 0.5)
             controlPoint1:CGPointMake(maxX, maxY - 6.0)
             controlPoint2:CGPointMake(maxX + tailW * 0.35, maxY - 1.5)];
        [p addQuadCurveToPoint:CGPointMake(maxX - 9.0, maxY)
                  controlPoint:CGPointMake(maxX + 0.5, maxY)];
    } else {
        // Standard right edge + bottom-right corner
        [p addLineToPoint:CGPointMake(maxX, maxY - br)];
        [p addQuadCurveToPoint:CGPointMake(maxX - br, maxY) controlPoint:CGPointMake(maxX, maxY)];
    }

    if (drawTail && !trailingTail) {
        // Bottom edge to incoming tail on bottom-left
        CGFloat tailStartY = MAX(minY + tl, maxY - 14.0);
        [p addLineToPoint:CGPointMake(minX + 9.0, maxY)];
        [p addQuadCurveToPoint:CGPointMake(minX - tailW, maxY - 0.5)
                  controlPoint:CGPointMake(minX - 0.5, maxY)];
        [p addCurveToPoint:CGPointMake(minX, tailStartY)
             controlPoint1:CGPointMake(minX - tailW * 0.35, maxY - 1.5)
             controlPoint2:CGPointMake(minX, maxY - 6.0)];
    } else {
        // Bottom edge + bottom-left corner
        [p addLineToPoint:CGPointMake(minX + bl, maxY)];
        [p addQuadCurveToPoint:CGPointMake(minX, maxY - bl) controlPoint:CGPointMake(minX, maxY)];
    }

    // Left edge + top-left corner
    [p addLineToPoint:CGPointMake(minX, minY + tl)];
    [p addQuadCurveToPoint:CGPointMake(minX + tl, minY) controlPoint:CGPointMake(minX, minY)];
    [p closePath];
    return p;
}

// Compact in-bubble timestamp + Telegram vector checkmarks view.
@interface W00TRezaStatusView : UIView
@property (nonatomic, strong) UILabel *timeLabel;
@property (nonatomic, assign) BOOL showChecks;
@property (nonatomic, assign) BOOL isDoubleCheck;
@property (nonatomic, strong) UIColor *checkColor;
@end

@implementation W00TRezaStatusView
- (instancetype)initWithFrame:(CGRect)frame {
    if ((self = [super initWithFrame:frame])) {
        self.userInteractionEnabled = NO;
        self.opaque = NO;
        self.backgroundColor = UIColor.clearColor;
        _timeLabel = [UILabel new];
        _timeLabel.font = [UIFont systemFontOfSize:11.0 weight:UIFontWeightRegular];
        _timeLabel.textAlignment = NSTextAlignmentRight;
        [self addSubview:_timeLabel];
    }
    return self;
}

- (void)configureTime:(NSString *)time textColor:(UIColor *)tc
           showChecks:(BOOL)checks doubleCheck:(BOOL)dbl checkColor:(UIColor *)cc {
    self.timeLabel.text = time ?: @"";
    self.timeLabel.textColor = tc;
    self.showChecks = checks;
    self.isDoubleCheck = dbl;
    self.checkColor = cc;
    [self.timeLabel sizeToFit];
    CGSize ts = self.timeLabel.bounds.size;
    CGFloat checkW = checks ? (dbl ? 16.0 : 12.0) : 0.0;
    CGFloat gap = (time.length && checks) ? 3.0 : 0.0;
    CGFloat totalW = ceil(ts.width + gap + checkW);
    CGFloat totalH = MAX(ceil(ts.height), 13.0);
    self.timeLabel.frame = CGRectMake(0, (totalH - ts.height) * 0.5, ts.width, ts.height);
    self.bounds = CGRectMake(0, 0, totalW, totalH);
    [self setNeedsDisplay];
}

- (void)drawRect:(CGRect)rect {
    (void)rect;
    if (!self.showChecks || !self.checkColor) return;
    CGContextRef ctx = UIGraphicsGetCurrentContext();
    if (!ctx) return;
    CGContextSaveGState(ctx);
    CGContextSetStrokeColorWithColor(ctx, self.checkColor.CGColor);
    CGContextSetLineWidth(ctx, 1.25);
    CGContextSetLineCap(ctx, kCGLineCapRound);
    CGContextSetLineJoin(ctx, kCGLineJoinRound);

    CGFloat right = self.bounds.size.width;
    CGFloat cy = self.bounds.size.height * 0.5 + 0.5;
    // Primary check (10x7)
    CGFloat x0 = self.isDoubleCheck ? (right - 14.5) : (right - 10.5);
    CGContextBeginPath(ctx);
    CGContextMoveToPoint(ctx, x0, cy + 0.3);
    CGContextAddLineToPoint(ctx, x0 + 2.8, cy + 3.1);
    CGContextAddLineToPoint(ctx, x0 + 8.5, cy - 3.2);
    CGContextStrokePath(ctx);

    if (self.isDoubleCheck) {
        // Second check shifted 4.2 pt right (partial second stroke like Telegram)
        CGFloat x1 = x0 + 4.2;
        CGContextBeginPath(ctx);
        CGContextMoveToPoint(ctx, x1 + 1.8, cy + 1.8);
        CGContextAddLineToPoint(ctx, x1 + 2.8, cy + 3.1);
        CGContextAddLineToPoint(ctx, x1 + 8.5, cy - 3.2);
        CGContextStrokePath(ctx);
    }
    CGContextRestoreGState(ctx);
}
@end

static UIView *W00TRezaFindParentRowCell(UIView *view) {
    if (!gRowCellClass) return nil;
    for (UIView *v = view.superview; v; v = v.superview) {
        if ([v isKindOfClass:gRowCellClass]) return v;
    }
    return nil;
}

static BOOL W00TRezaHasVisibleSeenIndicator(UIView *underView) {
    if (!underView || underView.hidden || underView.alpha < 0.01 || underView.bounds.size.height < 2.0) return NO;
    if (gSeenHeadsClass && [underView isKindOfClass:gSeenHeadsClass]) return YES;
    for (UIView *sub in underView.subviews) {
        if (W00TRezaHasVisibleSeenIndicator(sub)) return YES;
    }
    return NO;
}

static BOOL W00TRezaColorIsNearWhite(UIColor *color) {
    if (!color) return NO;
    CGFloat r = 0, g = 0, b = 0, a = 0;
    if ([color getRed:&r green:&g blue:&b alpha:&a]) {
        return a > 0.5 && r > 0.88 && g > 0.88 && b > 0.88;
    }
    CGFloat w = 0;
    if ([color getWhite:&w alpha:&a]) {
        return a > 0.5 && w > 0.88;
    }
    return NO;
}

static void W00TRezaFixDayClassicTextColor(UIView *root, UIColor *targetColor) {
    if (!root || !targetColor) return;
    if ([root isKindOfClass:UITextView.class]) {
        UITextView *tv = (UITextView *)root;
        if (tv.attributedText.length) {
            UIColor *existing = [tv.attributedText attribute:NSForegroundColorAttributeName atIndex:0 effectiveRange:nil];
            if (W00TRezaColorIsNearWhite(existing)) {
                NSMutableAttributedString *mut = [tv.attributedText mutableCopy];
                [mut addAttribute:NSForegroundColorAttributeName value:targetColor range:NSMakeRange(0, mut.length)];
                tv.attributedText = mut;
            }
        } else if (W00TRezaColorIsNearWhite(tv.textColor)) {
            tv.textColor = targetColor;
        }
        return;
    }
    if ([root isKindOfClass:UILabel.class]) {
        UILabel *lbl = (UILabel *)root;
        if (W00TRezaColorIsNearWhite(lbl.textColor)) {
            lbl.textColor = targetColor;
        }
        return;
    }
    for (UIView *sub in root.subviews) {
        W00TRezaFixDayClassicTextColor(sub, targetColor);
    }
}

static void W00TRezaCleanupBubble(UIView *bubble) {
    CALayer *fill = objc_getAssociatedObject(bubble, &kRezaBubbleFillLayerKey);
    if (fill) { [fill removeFromSuperlayer]; objc_setAssociatedObject(bubble, &kRezaBubbleFillLayerKey, nil, OBJC_ASSOCIATION_ASSIGN); }
    CALayer *stroke = objc_getAssociatedObject(bubble, &kRezaBubbleStrokeLayerKey);
    if (stroke) { [stroke removeFromSuperlayer]; objc_setAssociatedObject(bubble, &kRezaBubbleStrokeLayerKey, nil, OBJC_ASSOCIATION_ASSIGN); }
    UIView *status = objc_getAssociatedObject(bubble, &kRezaBubbleStatusViewKey);
    if (status) { [status removeFromSuperview]; objc_setAssociatedObject(bubble, &kRezaBubbleStatusViewKey, nil, OBJC_ASSOCIATION_ASSIGN); }
    UIView *grad = W00TRezaGetObjIvar(bubble, gBubbleGradViewIvar);
    UIView *ovl  = W00TRezaGetObjIvar(bubble, gBubbleOverlayViewIvar);
    if (grad) grad.hidden = NO;
    if (ovl)  ovl.hidden  = NO;
}

static void W00TRezaStyleBubble(UIView *bubble) {
    if (!bubble) return;
    if (!W00TRezaHas(W00TRezaBubbles)) {
        W00TRezaCleanupBubble(bubble);
        return;
    }
    CGRect bounds = bubble.bounds;
    if (bounds.size.width < 26.0 || bounds.size.height < 22.0 || bubble.hidden || bubble.alpha < 0.01) {
        W00TRezaCleanupBubble(bubble);
        return;
    }

    UIView *cell = W00TRezaFindParentRowCell(bubble);
    id lsThreadTheme = cell ? W00TRezaGetObjIvar(cell, gRowCellThreadThemeIvar) : nil;
    if (lsThreadTheme && !W00TRezaShouldStyleThreadTheme(lsThreadTheme)) {
        W00TRezaCleanupBubble(bubble);
        return;
    }

    W00TRezaRowMeta *meta = objc_getAssociatedObject(bubble, &kRezaRowMetaKey)
                         ?: (cell ? objc_getAssociatedObject(cell, &kRezaRowMetaKey) : nil);
    if (meta && meta.isAdmin) {
        W00TRezaCleanupBubble(bubble);
        return;
    }

    BOOL rtl = bubble.effectiveUserInterfaceLayoutDirection == UIUserInterfaceLayoutDirectionRightToLeft;
    BOOL isSelf = NO;
    BOOL groupsPrev = NO;
    BOOL groupsNext = NO;
    if (meta && meta.known) {
        isSelf = meta.isSelfSent;
        groupsPrev = meta.groupsPrev;
        groupsNext = meta.groupsNext;
    } else if (cell && cell.bounds.size.width > 0) {
        CGRect fInCell = [bubble convertRect:bounds toView:cell];
        BOOL onRight = CGRectGetMidX(fInCell) > CGRectGetMidX(cell.bounds);
        isSelf = rtl ? !onRight : onRight;
    }

    BOOL dark = W00TRezaIsDark(bubble.traitCollection);
    BOOL trailingTail = rtl ? !isSelf : isSelf;
    BOOL showTail = W00TRezaHas(W00TRezaBubbleTail) && (W00TRezaPreset() != W00TRezaThemeBubbleless);

    // Hide native sublayers cleanly while Reza renders the Telegram bubble.
    UIView *grad = W00TRezaGetObjIvar(bubble, gBubbleGradViewIvar);
    UIView *ovl  = W00TRezaGetObjIvar(bubble, gBubbleOverlayViewIvar);
    if (grad) grad.hidden = YES;
    if (ovl)  ovl.hidden  = YES;

    bubble.clipsToBounds = NO;
    bubble.layer.masksToBounds = NO;
    if (bubble.superview) bubble.superview.clipsToBounds = NO;
    if (cell) cell.clipsToBounds = NO;

    CGFloat padX = 7.0, padY = 1.0;
    CGRect canvasFrame = CGRectMake(-padX, -padY, bounds.size.width + padX * 2.0, bounds.size.height + padY * 2.0);
    CGRect bodyInCanvas = CGRectMake(padX, padY, bounds.size.width, bounds.size.height);
    UIBezierPath *path = W00TRezaBubblePath(bodyInCanvas, trailingTail, groupsPrev, groupsNext, showTail);

    CAGradientLayer *fillLayer = objc_getAssociatedObject(bubble, &kRezaBubbleFillLayerKey);
    if (!fillLayer) {
        fillLayer = [CAGradientLayer layer];
        fillLayer.startPoint = CGPointMake(0.5, 0.0);
        fillLayer.endPoint   = CGPointMake(0.5, 1.0);
        fillLayer.mask = [CAShapeLayer layer];
        [bubble.layer insertSublayer:fillLayer atIndex:0];
        objc_setAssociatedObject(bubble, &kRezaBubbleFillLayerKey, fillLayer, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    }

    CAShapeLayer *strokeLayer = objc_getAssociatedObject(bubble, &kRezaBubbleStrokeLayerKey);
    if (!strokeLayer) {
        strokeLayer = [CAShapeLayer layer];
        strokeLayer.fillColor = nil;
        [bubble.layer insertSublayer:strokeLayer above:fillLayer];
        objc_setAssociatedObject(bubble, &kRezaBubbleStrokeLayerKey, strokeLayer, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    }

    [CATransaction begin];
    [CATransaction setDisableActions:YES];
    fillLayer.frame = canvasFrame;
    if (isSelf) {
        NSArray<UIColor *> *colors = W00TRezaOutgoingBubbleGradient(dark);
        fillLayer.colors = @[(id)colors.firstObject.CGColor, (id)colors.lastObject.CGColor];
    } else {
        UIColor *inc = W00TRezaIncomingBubbleFill(dark);
        fillLayer.colors = @[(id)inc.CGColor, (id)inc.CGColor];
    }
    CAShapeLayer *mask = (CAShapeLayer *)fillLayer.mask;
    mask.frame = fillLayer.bounds;
    mask.path = path.CGPath;

    UIColor *strokeCol = W00TRezaBubbleStrokeColor(dark);
    if (strokeCol) {
        strokeLayer.hidden = NO;
        strokeLayer.frame = canvasFrame;
        strokeLayer.path = path.CGPath;
        strokeLayer.strokeColor = strokeCol.CGColor;
        strokeLayer.lineWidth = 1.0 / MAX(1.0, UIScreen.mainScreen.scale);
    } else {
        strokeLayer.hidden = YES;
    }
    [CATransaction commit];

    // Guard Day Classic / Bubbleless light-outgoing text readability on cached text views.
    if (!dark && isSelf && W00TRezaPreset() != W00TRezaThemeDayBlue && cell) {
        UIView *bodyView = W00TRezaGetObjIvar(cell, gRowCellBodyIvar);
        if (bodyView) W00TRezaFixDayClassicTextColor(bodyView, UIColor.blackColor);
    }

    // In-bubble compact timestamp + single/double checkmark overlay.
    W00TRezaStatusView *status = objc_getAssociatedObject(bubble, &kRezaBubbleStatusViewKey);
    if (W00TRezaHas(W00TRezaInBubbleStatus) && cell && bounds.size.width >= 56.0 && bounds.size.height >= 26.0) {
        UILabel *tsLabel = W00TRezaGetObjIvar(cell, gRowCellTimestampIvar);
        NSString *timeStr = tsLabel.text.length ? tsLabel.text : tsLabel.attributedText.string;
        if (timeStr.length > 14) timeStr = nil; // ignore non-time headers
        BOOL showChecks = isSelf;
        if (timeStr.length || showChecks) {
            if (!status) {
                status = [[W00TRezaStatusView alloc] initWithFrame:CGRectZero];
                [bubble addSubview:status];
                objc_setAssociatedObject(bubble, &kRezaBubbleStatusViewKey, status, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
            }
            UIView *underView = W00TRezaGetObjIvar(cell, gRowCellUnderMsgIvar);
            BOOL seen = showChecks && W00TRezaHasVisibleSeenIndicator(underView);
            [status configureTime:timeStr
                        textColor:W00TRezaBubbleTimestampColor(dark, isSelf)
                       showChecks:showChecks
                      doubleCheck:seen
                       checkColor:W00TRezaBubbleCheckColor(dark)];
            CGSize sz = status.bounds.size;
            status.frame = CGRectMake(bounds.size.width - sz.width - 7.0,
                                      bounds.size.height - sz.height - 3.0,
                                      sz.width, sz.height);
            status.hidden = NO;
            [bubble bringSubviewToFront:status];
        } else if (status) {
            status.hidden = YES;
        }
    } else if (status) {
        status.hidden = YES;
    }
}

static void hook_bubbleLayout(UIView *bubble, SEL cmd) {
    gOrigBubbleLayout(bubble, cmd);
    W00TRezaStyleBubble(bubble);
}

static void hook_rowLayout(UIView *cell, SEL cmd) {
    gOrigRowLayout(cell, cmd);
    UIView *bubble = W00TRezaGetObjIvar(cell, gRowCellBubbleIvar);
    if (bubble) W00TRezaStyleBubble(bubble);
}

// --- Chat Wallpaper (procedural 4-color gradient + subtle original vector pattern) ---

@interface W00TRezaWallpaperView : UIView
@property (nonatomic, strong) UIImageView *imageView;
@property (nonatomic, assign) BOOL lastDark;
@property (nonatomic, assign) W00TRezaThemePreset lastPreset;
@property (nonatomic, assign) BOOL lastPattern;
@property (nonatomic, assign) CGSize lastSize;
@end

@implementation W00TRezaWallpaperView

static UIImage *W00TRezaCachedPatternTile(BOOL dark) {
    static UIImage *lightTile, *darkTile;
    if (dark && darkTile) return darkTile;
    if (!dark && lightTile) return lightTile;

    CGSize tile = CGSizeMake(140.0, 140.0);
    UIGraphicsImageRenderer *r = [[UIGraphicsImageRenderer alloc] initWithSize:tile];
    UIImage *img = [r imageWithActions:^(UIGraphicsImageRendererContext *rc) {
        CGContextRef ctx = rc.CGContext;
        UIColor *stroke = dark ? W00TRezaHex(0xFFFFFF, 0.055) : W00TRezaHex(0x2F5E43, 0.085);
        CGContextSetStrokeColorWithColor(ctx, stroke.CGColor);
        CGContextSetLineWidth(ctx, 1.3);
        CGContextSetLineCap(ctx, kCGLineCapRound);
        CGContextSetLineJoin(ctx, kCGLineJoinRound);

        // Original lightweight geometric chat doodles (paper plane, mini bubble, star, crescent, dots)
        // 1) Paper plane at (24, 24)
        CGContextBeginPath(ctx);
        CGContextMoveToPoint(ctx, 14, 26);
        CGContextAddLineToPoint(ctx, 36, 17);
        CGContextAddLineToPoint(ctx, 29, 36);
        CGContextAddLineToPoint(ctx, 24, 28);
        CGContextClosePath(ctx);
        CGContextStrokePath(ctx);

        // 2) Rounded mini bubble at (94, 28)
        UIBezierPath *b = [UIBezierPath bezierPathWithRoundedRect:CGRectMake(82, 18, 26, 18) cornerRadius:8];
        [b stroke];

        // 3) Four-point sparkle at (64, 72)
        CGContextBeginPath(ctx);
        CGContextMoveToPoint(ctx, 64, 60);
        CGContextAddQuadCurveToPoint(ctx, 64, 72, 76, 72);
        CGContextAddQuadCurveToPoint(ctx, 64, 72, 64, 84);
        CGContextAddQuadCurveToPoint(ctx, 64, 72, 52, 72);
        CGContextAddQuadCurveToPoint(ctx, 64, 72, 64, 60);
        CGContextStrokePath(ctx);

        // 4) Wave stroke at (18, 96)
        CGContextBeginPath(ctx);
        CGContextMoveToPoint(ctx, 14, 102);
        CGContextAddCurveToPoint(ctx, 22, 92, 30, 112, 38, 102);
        CGContextStrokePath(ctx);

        // 5) Small circle / ring at (104, 104)
        CGContextStrokeEllipseInRect(ctx, CGRectMake(96, 94, 18, 18));

        // 6) Subtle accent dots
        CGContextSetFillColorWithColor(ctx, stroke.CGColor);
        CGContextFillEllipseInRect(ctx, CGRectMake(52, 30, 3.5, 3.5));
        CGContextFillEllipseInRect(ctx, CGRectMake(122, 64, 3.5, 3.5));
        CGContextFillEllipseInRect(ctx, CGRectMake(68, 120, 3.5, 3.5));
    }];
    if (dark) darkTile = img; else lightTile = img;
    return img;
}

static void W00TRezaRenderFourColorGradient(CGContextRef ctx, CGRect rect,
                                            UIColor *tl, UIColor *tr, UIColor *bl, UIColor *br) {
    // Smooth 4-corner mesh via diagonal linear gradient + corner radial glows.
    CGColorSpaceRef cs = CGColorSpaceCreateDeviceRGB();
    NSArray *base = @[(id)tl.CGColor, (id)br.CGColor];
    CGGradientRef g = CGGradientCreateWithColors(cs, (__bridge CFArrayRef)base, NULL);
    CGContextDrawLinearGradient(ctx, g, CGPointMake(0, 0), CGPointMake(rect.size.width, rect.size.height), 0);
    CGGradientRelease(g);

    CGFloat rad = MAX(rect.size.width, rect.size.height) * 0.85;
    NSArray *trArr = @[(id)[tr colorWithAlphaComponent:0.78].CGColor, (id)[tr colorWithAlphaComponent:0.0].CGColor];
    CGGradientRef gTR = CGGradientCreateWithColors(cs, (__bridge CFArrayRef)trArr, NULL);
    CGContextDrawRadialGradient(ctx, gTR, CGPointMake(rect.size.width, 0), 0,
                                CGPointMake(rect.size.width, 0), rad, 0);
    CGGradientRelease(gTR);

    NSArray *blArr = @[(id)[bl colorWithAlphaComponent:0.75].CGColor, (id)[bl colorWithAlphaComponent:0.0].CGColor];
    CGGradientRef gBL = CGGradientCreateWithColors(cs, (__bridge CFArrayRef)blArr, NULL);
    CGContextDrawRadialGradient(ctx, gBL, CGPointMake(0, rect.size.height), 0,
                                CGPointMake(0, rect.size.height), rad, 0);
    CGGradientRelease(gBL);
    CGColorSpaceRelease(cs);
}

- (instancetype)initWithFrame:(CGRect)frame {
    if ((self = [super initWithFrame:frame])) {
        self.userInteractionEnabled = NO;
        self.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
        _imageView = [[UIImageView alloc] initWithFrame:self.bounds];
        _imageView.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
        _imageView.contentMode = UIViewContentModeScaleToFill;
        [self addSubview:_imageView];
    }
    return self;
}

- (void)refreshIfNeeded {
    CGRect b = self.bounds;
    if (b.size.width < 10 || b.size.height < 10) return;
    BOOL dark = W00TRezaIsDark(self.traitCollection);
    W00TRezaThemePreset preset = W00TRezaPreset();
    BOOL pat = W00TRezaHas(W00TRezaWallpaperPattern);
    if (self.imageView.image && self.lastDark == dark && self.lastPreset == preset &&
        self.lastPattern == pat && fabs(self.lastSize.width - b.size.width) < 4 &&
        fabs(self.lastSize.height - b.size.height) < 4) return;

    self.lastDark = dark;
    self.lastPreset = preset;
    self.lastPattern = pat;
    self.lastSize = b.size;

    if (preset == W00TRezaThemeBubbleless) {
        self.imageView.image = nil;
        self.backgroundColor = W00TRezaRootBg(dark);
        return;
    }
    if (!dark && preset == W00TRezaThemeDayBlue) {
        self.imageView.image = nil;
        self.backgroundColor = UIColor.whiteColor;
        return;
    }

    UIGraphicsImageRendererFormat *fmt = [UIGraphicsImageRendererFormat preferredFormat];
    fmt.scale = 1.0; // gradient doesn't need 3x; keeps RAM tiny
    UIGraphicsImageRenderer *r = [[UIGraphicsImageRenderer alloc] initWithSize:b.size format:fmt];
    UIImage *bg = [r imageWithActions:^(UIGraphicsImageRendererContext *rc) {
        if (dark) {
            // Deep Night canvas + muted Reza night stops (#598BF6, #7A5EEF, #D67CFF, #F38B58)
            W00TRezaRenderFourColorGradient(rc.CGContext, CGRectMake(0, 0, b.size.width, b.size.height),
                                            W00TRezaHex(0x101828, 1.0),
                                            W00TRezaHex(0x191632, 1.0),
                                            W00TRezaHex(0x21152A, 1.0),
                                            W00TRezaHex(0x18151A, 1.0));
        } else {
            // Exact Reza Day Classic 4-color gradient
            W00TRezaRenderFourColorGradient(rc.CGContext, CGRectMake(0, 0, b.size.width, b.size.height),
                                            W00TRezaHex(0xDBDDBB, 1.0),
                                            W00TRezaHex(0x6BA587, 1.0),
                                            W00TRezaHex(0xD5D88D, 1.0),
                                            W00TRezaHex(0x88B884, 1.0));
        }
        if (pat) {
            UIImage *tile = W00TRezaCachedPatternTile(dark);
            [tile drawAsPatternInRect:CGRectMake(0, 0, b.size.width, b.size.height)];
        }
    }];
    self.backgroundColor = UIColor.clearColor;
    self.imageView.image = bg;
}

- (void)layoutSubviews {
    [super layoutSubviews];
    self.imageView.frame = self.bounds;
    [self refreshIfNeeded];
}

- (void)traitCollectionDidChange:(UITraitCollection *)previousTraitCollection {
    [super traitCollectionDidChange:previousTraitCollection];
    [self refreshIfNeeded];
}
@end

static void W00TRezaSyncThreadWallpaper(UIView *threadView) {
    if (!threadView) return;
    W00TRezaWallpaperView *wp = objc_getAssociatedObject(threadView, &kRezaWallpaperViewKey);
    BOOL want = W00TRezaHas(W00TRezaWallpaper);
    if (want && !W00TRezaHas(W00TRezaForceThemeOverride)) {
        // Respect custom chat themes when backgroundView has an active media wallpaper.
        SEL bgSel = sel_registerName("backgroundView");
        if ([threadView respondsToSelector:bgSel]) {
            UIView *nativeBg = ((UIView *(*)(id, SEL))objc_msgSend)(threadView, bgSel);
            Ivar ttIvar = nativeBg ? W00TRezaCheckedIvar(object_getClass(nativeBg), "_threadTheme", "@") : NULL;
            id lsTheme = ttIvar ? W00TRezaGetObjIvar(nativeBg, ttIvar) : nil;
            if (lsTheme && W00TRezaThreadThemeIsCustom(lsTheme)) want = NO;
        }
    }
    if (!want) {
        if (wp) wp.hidden = YES;
        return;
    }
    if (!wp) {
        wp = [[W00TRezaWallpaperView alloc] initWithFrame:threadView.bounds];
        objc_setAssociatedObject(threadView, &kRezaWallpaperViewKey, wp, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    }
    wp.hidden = NO;
    wp.frame = threadView.bounds;
    // Place right above native backgroundView (at index 0 or 1), below content/composer.
    if (wp.superview != threadView) {
        SEL bgSel = sel_registerName("backgroundView");
        UIView *nativeBg = [threadView respondsToSelector:bgSel]
            ? ((UIView *(*)(id, SEL))objc_msgSend)(threadView, bgSel) : nil;
        if (nativeBg && nativeBg.superview == threadView) {
            [threadView insertSubview:wp aboveSubview:nativeBg];
        } else {
            [threadView insertSubview:wp atIndex:0];
        }
    }
    [wp refreshIfNeeded];
}

static void hook_threadSetBgView(UIView *self, SEL cmd, UIView *bgView) {
    gOrigThreadSetBgView(self, cmd, bgView);
    W00TRezaSyncThreadWallpaper(self);
}

static void hook_threadViewLayout(UIView *self, SEL cmd) {
    gOrigThreadViewLayout(self, cmd);
    W00TRezaSyncThreadWallpaper(self);
}

// ============================================================================
// 4. Inbox / Chat List & Header
// ============================================================================

static char kRezaInboxTableTagKey;
static char kRezaRowSepLayerKey;
static char kRezaInboxTitleLabelKey;
static char kRezaSettingsBtnInstalledKey;

static Class gThreadRowCellClass;
static Class gWordmarkClass;
static Class gTrayCollectionClass;

static double (*gOrigBinderHeight)(id, SEL, UITableView *, NSIndexPath *);
static void (*gOrigBinderWillDisplay)(id, SEL, UITableView *, UITableViewCell *, NSIndexPath *);
static void (*gOrigThreadRowLayout)(UITableViewCell *, SEL);
static void (*gOrigThreadListLayout)(UIViewController *, SEL);
static void (*gOrigInboxVCLayout)(UIViewController *, SEL);

static double hook_binderHeight(id self, SEL cmd, UITableView *tableView, NSIndexPath *indexPath) {
    double h = gOrigBinderHeight(self, cmd, tableView, indexPath);
    if (!W00TRezaHas(W00TRezaInboxStyle)) return h;
    if (!objc_getAssociatedObject(tableView, &kRezaInboxTableTagKey)) return h;
    // Only adjust normal chat rows (avoid headers, stories tray, or banner rows).
    if (h >= 54.0 && h <= 104.0) {
        return W00TRezaHas(W00TRezaInboxCompact) ? 58.0 : 76.0;
    }
    return h;
}

static void W00TRezaStyleInboxCell(UITableViewCell *cell) {
    if (!cell || !gThreadRowCellClass || ![cell isKindOfClass:gThreadRowCellClass]) return;
    CALayer *sep = objc_getAssociatedObject(cell, &kRezaRowSepLayerKey);
    if (!W00TRezaHas(W00TRezaInboxStyle)) {
        if (sep) sep.hidden = YES;
        return;
    }
    BOOL dark = W00TRezaIsDark(cell.traitCollection);
    BOOL compact = W00TRezaHas(W00TRezaInboxCompact);
    UIColor *bg = W00TRezaRootBg(dark);
    if (W00TRezaHas(W00TRezaPalette)) {
        cell.backgroundColor = bg;
        cell.contentView.backgroundColor = bg;
    }
    if (W00TRezaHas(W00TRezaInboxSeparators)) {
        if (!sep) {
            sep = [CALayer layer];
            [cell.layer addSublayer:sep];
            objc_setAssociatedObject(cell, &kRezaRowSepLayerKey, sep, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        }
        CGFloat px = 1.0 / MAX(1.0, UIScreen.mainScreen.scale);
        CGFloat leftInset = compact ? 68.0 : 86.0;
        CGFloat rightInset = 16.0;
        CGFloat w = MAX(0.0, cell.bounds.size.width - leftInset - rightInset);
        [CATransaction begin];
        [CATransaction setDisableActions:YES];
        sep.hidden = NO;
        sep.backgroundColor = W00TRezaSeparatorColor(dark).CGColor;
        sep.frame = CGRectMake(leftInset, cell.bounds.size.height - px, w, px);
        [CATransaction commit];
    } else if (sep) {
        sep.hidden = YES;
    }
}

static void hook_binderWillDisplay(id self, SEL cmd, UITableView *tableView,
                                   UITableViewCell *cell, NSIndexPath *indexPath) {
    gOrigBinderWillDisplay(self, cmd, tableView, cell, indexPath);
    if (objc_getAssociatedObject(tableView, &kRezaInboxTableTagKey)) {
        W00TRezaStyleInboxCell(cell);
    }
}

static void hook_threadRowLayout(UITableViewCell *cell, SEL cmd) {
    gOrigThreadRowLayout(cell, cmd);
    W00TRezaStyleInboxCell(cell);
}

static void W00TRezaUpdateTrayVisibility(UIView *root, BOOL hide) {
    if (!root || !gTrayCollectionClass) return;
    if ([root isKindOfClass:gTrayCollectionClass]) {
        root.hidden = hide;
        // Collapse enclosing header container gently when hidden.
        UIView *p = root.superview;
        if (p && p.bounds.size.height > 10 && p.bounds.size.height < 180) {
            p.hidden = hide;
        }
        return;
    }
    for (UIView *sub in root.subviews) {
        W00TRezaUpdateTrayVisibility(sub, hide);
    }
}

static void hook_threadListLayout(UIViewController *vc, SEL cmd) {
    gOrigThreadListLayout(vc, cmd);
    if (![vc isKindOfClass:UITableViewController.class]) return;
    UITableView *tv = ((UITableViewController *)vc).tableView;
    if (!tv) return;
    objc_setAssociatedObject(tv, &kRezaInboxTableTagKey, @YES, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    if (W00TRezaHas(W00TRezaInboxStyle)) {
        if (tv.separatorStyle != UITableViewCellSeparatorStyleNone) {
            tv.separatorStyle = UITableViewCellSeparatorStyleNone;
        }
        if (W00TRezaHas(W00TRezaPalette)) {
            tv.backgroundColor = W00TRezaRootBg(W00TRezaIsDark(vc.traitCollection));
        }
    }
    if (W00TRezaMasterOn()) {
        W00TRezaUpdateTrayVisibility(vc.view, W00TRezaHas(W00TRezaInboxHideTray));
    } else {
        W00TRezaUpdateTrayVisibility(vc.view, NO);
    }
}

static UIView *W00TRezaFindSubviewOfClass(UIView *root, Class cls, int maxDepth) {
    if (!root || !cls || maxDepth < 0) return nil;
    if ([root isKindOfClass:cls]) return root;
    for (UIView *sub in root.subviews) {
        UIView *hit = W00TRezaFindSubviewOfClass(sub, cls, maxDepth - 1);
        if (hit) return hit;
    }
    return nil;
}

@interface W00TRezaLauncher : NSObject
@end
@implementation W00TRezaLauncher
+ (void)openFromButton:(id)sender {
    UIWindow *win = nil;
    if ([sender isKindOfClass:UIView.class]) win = ((UIView *)sender).window;
    if (!win) {
        for (UIScene *s in UIApplication.sharedApplication.connectedScenes) {
            if ([s isKindOfClass:UIWindowScene.class]) {
                for (UIWindow *w in ((UIWindowScene *)s).windows) {
                    if (w.isKeyWindow) { win = w; break; }
                }
            }
            if (win) break;
        }
    }
    if (win) [W00TRezaSettingsController presentFromWindow:win];
}

+ (void)openFromGesture:(UILongPressGestureRecognizer *)press {
    if (press.state != UIGestureRecognizerStateBegan) return;
    UIImpactFeedbackGenerator *h = [[UIImpactFeedbackGenerator alloc] initWithStyle:UIImpactFeedbackStyleMedium];
    [h impactOccurred];
    UIWindow *win = [press.view isKindOfClass:UIWindow.class] ? (UIWindow *)press.view : press.view.window;
    if (win) [W00TRezaSettingsController presentFromWindow:win];
}
@end

static void hook_inboxVCLayout(UIViewController *vc, SEL cmd) {
    gOrigInboxVCLayout(vc, cmd);
    if (!vc.viewIfLoaded.window) return;

    // Keep a clean Reza Settings button in Inbox nav bar (re-attached if Messenger resets items).
    UIBarButtonItem *rezaItem = objc_getAssociatedObject(vc, &kRezaSettingsBtnInstalledKey);
    if (!rezaItem) {
        rezaItem = [[UIBarButtonItem alloc]
            initWithImage:[UIImage systemImageNamed:@"paperplane.circle"]
                    style:UIBarButtonItemStylePlain
                   target:W00TRezaLauncher.class
                   action:@selector(openFromButton:)];
        rezaItem.accessibilityLabel = @"Cài đặt Reza UI";
        objc_setAssociatedObject(vc, &kRezaSettingsBtnInstalledKey, rezaItem, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    }
    NSArray *existing = vc.navigationItem.rightBarButtonItems;
    if (![existing containsObject:rezaItem]) {
        if (existing.count) {
            vc.navigationItem.rightBarButtonItems = [existing arrayByAddingObject:rezaItem];
        } else {
            vc.navigationItem.rightBarButtonItem = rezaItem;
        }
    }

    // Optional Telegram-style centered "Chats" title (replaces Messenger wordmark).
    UIView *navHost = vc.parentViewController.view ?: vc.view;
    UIView *wordmark = gWordmarkClass ? W00TRezaFindSubviewOfClass(navHost, gWordmarkClass, 6) : nil;
    UILabel *chatsTitle = objc_getAssociatedObject(vc, &kRezaInboxTitleLabelKey);
    if (W00TRezaHas(W00TRezaInboxChatsTitle)) {
        if (wordmark) {
            wordmark.hidden = YES;
            UIView *bar = wordmark.superview;
            if (bar) {
                if (!chatsTitle) {
                    chatsTitle = [UILabel new];
                    BOOL vi = [NSBundle.mainBundle.preferredLocalizations.firstObject hasPrefix:@"vi"];
                    chatsTitle.text = vi ? @"Đoạn chat" : @"Chats";
                    chatsTitle.font = [UIFont systemFontOfSize:17.0 weight:UIFontWeightSemibold];
                    chatsTitle.textAlignment = NSTextAlignmentCenter;
                    chatsTitle.userInteractionEnabled = NO;
                    objc_setAssociatedObject(vc, &kRezaInboxTitleLabelKey, chatsTitle, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
                }
                if (chatsTitle.superview != bar) [bar addSubview:chatsTitle];
                chatsTitle.textColor = W00TRezaPrimaryText(W00TRezaIsDark(bar.traitCollection));
                chatsTitle.hidden = NO;
                [chatsTitle sizeToFit];
                chatsTitle.center = CGPointMake(CGRectGetMidX(bar.bounds), CGRectGetMidY(bar.bounds));
            }
        }
    } else {
        if (wordmark) wordmark.hidden = NO;
        if (chatsTitle) chatsTitle.hidden = YES;
    }
}

// ============================================================================
// 5. Thread Header (centered title + right-side 38pt circular avatar) & NavBar
// ============================================================================

static Ivar gTitleAvatarIvar;
static Ivar gTitleLabelIvar;
static Ivar gTitleSubtitleIvar;
static Ivar gTitleStackIvar;
static Ivar gTitleBackBtnIvar;
static Ivar gTitleRightStackIvar;

static Ivar gNavChildOverlayIvar;
static Ivar gNavChildBarIvar;
static char kRezaNavSepLayerKey;

static void (*gOrigTitleViewLayout)(UIView *, SEL);
static void (*gOrigNavChildLayout)(UIViewController *, SEL);

static BOOL W00TRezaSubtitleLooksOnline(NSString *s) {
    if (!s.length) return NO;
    NSString *low = s.lowercaseString;
    return [low containsString:@"đang hoạt động"] || [low containsString:@"active now"] ||
           [low containsString:@"online"] || [low containsString:@"đang nhập"] ||
           [low containsString:@"typing"];
}

static void hook_titleViewLayout(UIView *titleView, SEL cmd) {
    gOrigTitleViewLayout(titleView, cmd);
    if (!W00TRezaHas(W00TRezaThreadHeader)) return;

    CGRect b = titleView.bounds;
    if (b.size.width < 120.0 || b.size.height < 28.0) return;

    UIView *avatar = W00TRezaGetObjIvar(titleView, gTitleAvatarIvar);
    UILabel *titleLbl = W00TRezaGetObjIvar(titleView, gTitleLabelIvar);
    UILabel *subLbl = W00TRezaGetObjIvar(titleView, gTitleSubtitleIvar);
    UIView *titleStack = W00TRezaGetObjIvar(titleView, gTitleStackIvar);
    UIView *backBtn = W00TRezaGetObjIvar(titleView, gTitleBackBtnIvar);
    UIView *rightStack = W00TRezaGetObjIvar(titleView, gTitleRightStackIvar);

    BOOL dark = W00TRezaIsDark(titleView.traitCollection);
    if ([titleLbl isKindOfClass:UILabel.class]) {
        titleLbl.font = [UIFont systemFontOfSize:17.0 weight:UIFontWeightSemibold];
        titleLbl.textAlignment = NSTextAlignmentCenter;
        titleLbl.textColor = W00TRezaPrimaryText(dark);
    }
    if ([subLbl isKindOfClass:UILabel.class]) {
        subLbl.font = [UIFont systemFontOfSize:13.0 weight:UIFontWeightRegular];
        subLbl.textAlignment = NSTextAlignmentCenter;
        subLbl.textColor = W00TRezaSubtitleLooksOnline(subLbl.text)
            ? W00TRezaAccentColor(dark)
            : W00TRezaNavSubtitleText(dark);
    }

    // Place 38pt circular avatar on the trailing side (left of call buttons if present).
    CGFloat rightLimit = b.size.width - 8.0;
    if (rightStack && !rightStack.hidden && rightStack.bounds.size.width > 1.0) {
        rightLimit = MIN(rightLimit, CGRectGetMinX(rightStack.frame) - 6.0);
    }
    if (avatar && !avatar.hidden) {
        CGFloat d = 38.0;
        CGFloat avX = rightLimit - d;
        CGFloat avY = (b.size.height - d) * 0.5;
        if (avX > 64.0) {
            avatar.frame = CGRectMake(avX, avY, d, d);
            avatar.layer.cornerRadius = d * 0.5;
            avatar.clipsToBounds = YES;
            rightLimit = avX - 8.0;
        }
    }

    // Center title + subtitle cleanly between back button and right limit.
    CGFloat leftLimit = 8.0;
    if (backBtn && !backBtn.hidden && backBtn.bounds.size.width > 1.0) {
        leftLimit = MAX(leftLimit, CGRectGetMaxX(backBtn.frame) + 6.0);
    }
    if (titleStack && rightLimit > leftLimit + 40.0) {
        CGFloat availW = rightLimit - leftLimit;
        CGFloat symHalf = MIN(CGRectGetMidX(b) - leftLimit, rightLimit - CGRectGetMidX(b));
        CGFloat stackW = (symHalf >= 72.0) ? (symHalf * 2.0) : availW;
        CGFloat stackH = MIN(b.size.height, MAX(titleStack.bounds.size.height, 36.0));
        CGFloat stackX = (symHalf >= 72.0) ? (CGRectGetMidX(b) - symHalf) : leftLimit;
        titleStack.frame = CGRectMake(stackX, (b.size.height - stackH) * 0.5, stackW, stackH);
    }
}

static void hook_navChildLayout(UIViewController *vc, SEL cmd) {
    gOrigNavChildLayout(vc, cmd);
    UIView *bar = W00TRezaGetObjIvar(vc, gNavChildBarIvar);
    CALayer *sep = bar ? objc_getAssociatedObject(bar, &kRezaNavSepLayerKey) : nil;
    // Never restyle modal/half-sheet navigation bars (Switch Account, settings sheets, etc.).
    BOOL isModal = vc.presentingViewController != nil || vc.navigationController.presentingViewController != nil;
    if (isModal || (!W00TRezaHas(W00TRezaPalette) && !W00TRezaHas(W00TRezaThreadHeader))) {
        if (sep) sep.hidden = YES;
        return;
    }
    BOOL dark = W00TRezaIsDark(vc.traitCollection);
    UIView *overlay = W00TRezaGetObjIvar(vc, gNavChildOverlayIvar);
    if (overlay && W00TRezaHas(W00TRezaPalette)) {
        overlay.backgroundColor = W00TRezaNavBg(dark);
    }
    if (bar && !bar.hidden && bar.bounds.size.height > 20.0) {
        if (!sep) {
            sep = [CALayer layer];
            [bar.layer addSublayer:sep];
            objc_setAssociatedObject(bar, &kRezaNavSepLayerKey, sep, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        }
        CGFloat px = 1.0 / MAX(1.0, UIScreen.mainScreen.scale);
        [CATransaction begin];
        [CATransaction setDisableActions:YES];
        sep.hidden = NO;
        sep.backgroundColor = W00TRezaSeparatorColor(dark).CGColor;
        sep.frame = CGRectMake(0, bar.bounds.size.height - px, bar.bounds.size.width, px);
        [CATransaction commit];
    }
}

// ============================================================================
// 6. Composer (glass capsule 20pt + Telegram send circle) & Floating Tab Bar
// ============================================================================

static Ivar gComposerInputBgContainerIvar;
static Ivar gComposerBlurViewIvar;
static Ivar gComposerCapsuleViewIvar;

static double (*gOrigComposerRadius)(id, SEL);
static double (*gOrigSendBtnRadius)(id, SEL, NSInteger);
static UIColor *(*gOrigSendBtnBg)(id, SEL, NSInteger);
static UIColor *(*gOrigSendBtnTint)(id, SEL, NSInteger);
static void (*gOrigComposerVCLayout)(UIViewController *, SEL);
static void (*gOrigComposerUpdateBlur)(UIView *, SEL, UIView *, id);
static void (*gOrigComposerUpdateBg)(UIView *, SEL, id);
static void (*gOrigTextViewPlaceholderColor)(UITextView *, SEL, UIColor *);

static double hook_composerCornerRadius(id self, SEL cmd) {
    if (W00TRezaHas(W00TRezaComposer)) return 20.0;
    return gOrigComposerRadius(self, cmd);
}

static double hook_sendBtnRadius(id self, SEL cmd, NSInteger style) {
    if (W00TRezaHas(W00TRezaComposer)) return 18.0;
    return gOrigSendBtnRadius(self, cmd, style);
}

static UIColor *hook_sendBtnBg(id self, SEL cmd, NSInteger style) {
    if (W00TRezaHas(W00TRezaComposer)) {
        BOOL dark = W00TRezaIsDark([self isKindOfClass:UIViewController.class]
                                   ? ((UIViewController *)self).traitCollection : nil);
        return W00TRezaSendButtonBg(dark);
    }
    return gOrigSendBtnBg(self, cmd, style);
}

static UIColor *hook_sendBtnTint(id self, SEL cmd, NSInteger style) {
    if (W00TRezaHas(W00TRezaComposer)) {
        BOOL dark = W00TRezaIsDark([self isKindOfClass:UIViewController.class]
                                   ? ((UIViewController *)self).traitCollection : nil);
        return W00TRezaSendButtonGlyph(dark);
    }
    return gOrigSendBtnTint(self, cmd, style);
}

static void W00TRezaStyleComposerField(UIView *fieldBg, BOOL dark) {
    if (!fieldBg) return;
    if (!W00TRezaHas(W00TRezaComposer)) {
        fieldBg.layer.borderWidth = 0.0;
        return;
    }
    CGFloat h = fieldBg.bounds.size.height;
    CGFloat r = h > 10.0 ? MIN(20.0, h * 0.5) : 20.0;
    fieldBg.layer.cornerRadius = r;
    fieldBg.layer.cornerCurve = kCACornerCurveContinuous;
    fieldBg.layer.borderWidth = 1.0 / MAX(1.0, UIScreen.mainScreen.scale);
    fieldBg.layer.borderColor = W00TRezaInputFieldStroke(dark).CGColor;
    fieldBg.backgroundColor = W00TRezaInputFieldBg(dark);
}

static void hook_composerVCLayout(UIViewController *vc, SEL cmd) {
    gOrigComposerVCLayout(vc, cmd);
    UIView *container = W00TRezaGetObjIvar(vc, gComposerInputBgContainerIvar);
    if (container) {
        W00TRezaStyleComposerField(container, W00TRezaIsDark(vc.traitCollection));
    }
}

static void hook_composerUpdateBlur(UIView *view, SEL cmd, UIView *blurView, id props) {
    gOrigComposerUpdateBlur(view, cmd, blurView, props);
    if (!W00TRezaHas(W00TRezaComposer)) return;
    BOOL dark = W00TRezaIsDark(view.traitCollection);
    UIView *target = blurView ?: W00TRezaGetObjIvar(view, gComposerBlurViewIvar);
    if (target) target.backgroundColor = W00TRezaInputPanelBg(dark, W00TRezaHas(W00TRezaWallpaper));
    UIView *capsule = W00TRezaGetObjIvar(view, gComposerCapsuleViewIvar);
    if (capsule) W00TRezaStyleComposerField(capsule, dark);
}

static void hook_composerUpdateBg(UIView *view, SEL cmd, id props) {
    gOrigComposerUpdateBg(view, cmd, props);
    if (!W00TRezaHas(W00TRezaComposer)) return;
    BOOL dark = W00TRezaIsDark(view.traitCollection);
    UIView *capsule = W00TRezaGetObjIvar(view, gComposerCapsuleViewIvar);
    if (capsule) W00TRezaStyleComposerField(capsule, dark);
}

static void hook_textViewPlaceholderColor(UITextView *tv, SEL cmd, UIColor *color) {
    if (W00TRezaHas(W00TRezaComposer)) {
        color = W00TRezaInputPlaceholder(W00TRezaIsDark(tv.traitCollection));
    }
    gOrigTextViewPlaceholderColor(tv, cmd, color);
}

// --- Floating Glass Capsule Tab Bar ---

static Class gTabBarClass;
static Class gTabButtonClass;
static Class gFloatingContainerClass;
static char kRezaTabGlassKey;

static void (*gOrigTabBarLayout)(UIView *, SEL);
static void (*gOrigTabButtonLayout)(UIControl *, SEL);

static BOOL W00TRezaHasExternalLiquidTabs(UIView *bar) {
    if (@available(iOS 26.0, *)) {
        if (objc_getClass("W00TLiquidTabs")) {
            for (UIView *sub in bar.subviews) {
                if ([NSStringFromClass(object_getClass(sub)) containsString:@"UIHostingView"]) return YES;
            }
        }
    }
    return NO;
}

static void hook_tabBarLayout(UIView *bar, SEL cmd) {
    gOrigTabBarLayout(bar, cmd);
    UIVisualEffectView *glass = objc_getAssociatedObject(bar, &kRezaTabGlassKey);
    if (!W00TRezaHas(W00TRezaTabBar)) {
        if (glass) glass.hidden = YES;
        return;
    }

    BOOL dark = W00TRezaIsDark(bar.traitCollection);
    UIColor *selColor = W00TRezaAccentColor(dark);
    UIColor *unselColor = dark ? UIColor.whiteColor : UIColor.blackColor;
    SEL setSel = sel_registerName("setSelectedTintColor:");
    SEL setUnsel = sel_registerName("setUnselectedItemTintColor:");
    if ([bar respondsToSelector:setSel]) ((void (*)(id, SEL, UIColor *))objc_msgSend)(bar, setSel, selColor);
    if ([bar respondsToSelector:setUnsel]) ((void (*)(id, SEL, UIColor *))objc_msgSend)(bar, setUnsel, unselColor);

    // If W00TW34K's iOS 26 SwiftUI Liquid Glass strip is already mounted, don't double-layer glass.
    if (W00TRezaHasExternalLiquidTabs(bar)) {
        if (glass) glass.hidden = YES;
        return;
    }

    CGRect b = bar.bounds;
    if (b.size.width < 120.0 || b.size.height < 36.0) return;

    CGFloat targetH = W00TRezaHas(W00TRezaTabBarCompact) ? 52.0 : MIN(64.0, b.size.height);
    CGFloat insetX = (b.size.width > 340.0) ? 14.0 : 8.0;
    CGRect pillFrame = CGRectMake(insetX, (b.size.height - targetH) * 0.5,
                                  b.size.width - insetX * 2.0, targetH);

    // Hide MDS's own flat container backdrop so our untinted glass capsule shines cleanly.
    if (gFloatingContainerClass) {
        for (UIView *sub in bar.subviews) {
            if ([sub isKindOfClass:gFloatingContainerClass]) sub.alpha = 0.0;
        }
    }

    if (!glass) {
        UIBlurEffect *blur = [UIBlurEffect effectWithStyle:UIBlurEffectStyleSystemChromeMaterial];
        glass = [[UIVisualEffectView alloc] initWithEffect:blur];
        glass.userInteractionEnabled = NO;
        glass.clipsToBounds = YES;
        glass.layer.cornerCurve = kCACornerCurveContinuous;
        [bar insertSubview:glass atIndex:0];
        objc_setAssociatedObject(bar, &kRezaTabGlassKey, glass, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    }
    glass.hidden = NO;
    glass.frame = pillFrame;
    glass.layer.cornerRadius = targetH * 0.5;
    glass.layer.borderWidth = 1.0 / MAX(1.0, UIScreen.mainScreen.scale);
    glass.layer.borderColor = (dark ? W00TRezaHex(0xFFFFFF, 0.16) : W00TRezaHex(0xFFFFFF, 0.65)).CGColor;

    bar.layer.shadowColor = UIColor.blackColor.CGColor;
    bar.layer.shadowOpacity = dark ? 0.35f : 0.12f;
    bar.layer.shadowRadius = 12.0;
    bar.layer.shadowOffset = CGSizeMake(0, 4);
}

static void hook_tabButtonLayout(UIControl *btn, SEL cmd) {
    gOrigTabButtonLayout(btn, cmd);
    if (!W00TRezaHas(W00TRezaTabBar)) return;
    BOOL hideLabels = W00TRezaHas(W00TRezaTabBarHideLabels);
    BOOL dark = W00TRezaIsDark(btn.traitCollection);
    UIColor *tint = btn.isSelected ? W00TRezaAccentColor(dark) : (dark ? UIColor.whiteColor : UIColor.blackColor);
    for (UIView *sub in btn.subviews) {
        if ([sub isKindOfClass:UILabel.class]) {
            UILabel *lbl = (UILabel *)sub;
            lbl.hidden = hideLabels;
            lbl.font = [UIFont systemFontOfSize:10.0
                                         weight:btn.isSelected ? UIFontWeightSemibold : UIFontWeightMedium];
            lbl.textColor = tint;
        } else if ([sub isKindOfClass:UIImageView.class]) {
            sub.tintColor = tint;
        }
    }
}

// ============================================================================
// 7. Live Window Refresh & 3-Finger Long-Press Launcher
// ============================================================================

static char kRezaGestureKey;

static void W00TRezaAttachGesture(UIWindow *window) {
    if (!window || window.windowLevel != UIWindowLevelNormal) return;
    if (objc_getAssociatedObject(window, &kRezaGestureKey)) return;
    UILongPressGestureRecognizer *press = [[UILongPressGestureRecognizer alloc]
        initWithTarget:W00TRezaLauncher.class action:@selector(openFromGesture:)];
    press.numberOfTouchesRequired = 3;
    press.minimumPressDuration = 0.6;
    press.cancelsTouchesInView = NO;
    [window addGestureRecognizer:press];
    objc_setAssociatedObject(window, &kRezaGestureKey, press, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
}

static void W00TRezaRelayoutTree(UIView *view) {
    if (!view) return;
    if ([view isKindOfClass:UITableView.class]) {
        UITableView *tv = (UITableView *)view;
        [tv reloadData];
    } else if ([view isKindOfClass:UICollectionView.class]) {
        UICollectionView *cv = (UICollectionView *)view;
        for (UICollectionViewCell *c in cv.visibleCells) [c setNeedsLayout];
    }
    [view setNeedsLayout];
    for (UIView *sub in view.subviews) W00TRezaRelayoutTree(sub);
}

static void W00TRezaRefreshAllWindows(void) {
    dispatch_async(dispatch_get_main_queue(), ^{
        for (UIScene *s in UIApplication.sharedApplication.connectedScenes) {
            if (![s isKindOfClass:UIWindowScene.class]) continue;
            for (UIWindow *w in ((UIWindowScene *)s).windows) {
                if (w.windowLevel != UIWindowLevelNormal) continue;
                for (NSString *name in @[@"mds_setNeedsThemeUpdateRecursively:", @"mds_updateThemeIfNeededRecursively:"]) {
                    SEL sel = NSSelectorFromString(name);
                    Method m = class_getInstanceMethod(object_getClass(w), sel);
                    if (m && strcmp(method_getTypeEncoding(m), "v20@0:8B16") == 0) {
                        ((void (*)(id, SEL, BOOL))objc_msgSend)(w, sel, YES);
                    }
                }
                W00TRezaRelayoutTree(w);
            }
        }
    });
}

// ============================================================================
// 8. Hook Installation & Bootstrap
// ============================================================================

static void W00TRezaInstallHooksIfReady(void) {
    os_unfair_lock_lock(&gRezaInstallLock);
    if (gRezaHooksInstalled || !W00TRezaIsMessengerApp()) {
        os_unfair_lock_unlock(&gRezaInstallLock);
        return;
    }
    gRezaHooksInstalled = YES;
    atomic_store_explicit(&gRezaWatchImages, NO, memory_order_relaxed);
    os_unfair_lock_unlock(&gRezaInstallLock);

    W00TRezaLoadConfig();

    // 1) Typography
    W00TRezaHookClass(UIFont.class, "fontWithName:size:", "@32@0:8@16d24",
                      (IMP)hook_fontWithName, (void **)&gOrigFontWithName);
    W00TRezaHookClass(UIFont.class, "fontWithDescriptor:size:", "@32@0:8@16d24",
                      (IMP)hook_fontWithDescriptor, (void **)&gOrigFontWithDescriptor);

    // 2) Palette
    gRezaAppThemeClass      = objc_getClass("MDSTheme");
    gRezaThreadThemeClass   = objc_getClass("MSGThreadTheme");
    gRezaLSThreadThemeClass = objc_getClass("LSThreadTheme");
    gRezaDefaultChromeIvar  = W00TRezaCheckedIvar(gRezaLSThreadThemeClass, "_defaultChromeAccentEligible", "B");

    W00TRezaHook(gRezaAppThemeClass, "colorForMDSColor:forTraitCollection:", "@32@0:8q16@24",
                 (IMP)hook_MDSColor, (void **)&gOrigMDSColor);
    W00TRezaHook(gRezaAppThemeClass, "cacheKey", "@16@0:8",
                 (IMP)hook_MDSCacheKey, (void **)&gOrigMDSCacheKey);
    W00TRezaHook(gRezaAppThemeClass, "cacheKeyForView:", "@24@0:8@16",
                 (IMP)hook_MDSCacheKeyForView, (void **)&gOrigMDSCacheKeyForView);

    // 3) Bubbles, tail, status & wallpaper
    gRowCellClass    = objc_getClass("MSGMessageRowCell");
    gBubbleViewClass = objc_getClass("MSGMessageBubbleView");
    gRowExtrasClass  = objc_getClass("MSGMessageRowExtras");
    gSeenHeadsClass  = objc_getClass("MSGThreadMessageSeenHeadsView");

    gRowCellBubbleIvar      = W00TRezaCheckedIvar(gRowCellClass, "_messageBubbleView", "@");
    gRowCellBodyIvar        = W00TRezaCheckedIvar(gRowCellClass, "_messageBodyView", "@");
    gRowCellTimestampIvar   = W00TRezaCheckedIvar(gRowCellClass, "_timestampLabel", "@");
    gRowCellUnderMsgIvar    = W00TRezaCheckedIvar(gRowCellClass, "_underMessageView", "@");
    gRowCellThreadThemeIvar = W00TRezaCheckedIvar(gRowCellClass, "_threadTheme", "@");
    gBubbleGradViewIvar     = W00TRezaCheckedIvar(gBubbleViewClass, "_gradientView", "@");
    gBubbleOverlayViewIvar  = W00TRezaCheckedIvar(gBubbleViewClass, "_overlayView", "@");

    W00TRezaHook(gRezaLSThreadThemeClass, "outgoingMessageSmallCornerRadius", "d16@0:8",
                 (IMP)hook_smallCornerRadius, (void **)&gOrigSmallRadius);
    W00TRezaHook(gRezaLSThreadThemeClass, "outgoingMessageLargeCornerRadius", "d16@0:8",
                 (IMP)hook_largeCornerRadius, (void **)&gOrigLargeRadius);
    W00TRezaHookClass(objc_getClass("MSGMessageRowBodyHelpers"),
                      "bubbleTextForegroundColorWithMailbox:messageModel:threadSessionIdentifier:threadTheme:theme:isSelfSent:",
                      "@60@0:8@16@24@32@40@48B56",
                      (IMP)hook_bubbleTextForegroundColor, (void **)&gOrigBubbleTextColor);
    W00TRezaHook(objc_getClass("MSGThreadViewController"), "messageListViewController:didBindRow:toCell:",
                 "v40@0:8@16@24@32", (IMP)hook_didBindRow, (void **)&gOrigDidBindRow);
    W00TRezaHook(gRowCellClass, "prepareForReuse", "v16@0:8",
                 (IMP)hook_rowPrepareForReuse, (void **)&gOrigRowPrepareForReuse);
    W00TRezaHook(gRowCellClass, "layoutSubviews", "v16@0:8",
                 (IMP)hook_rowLayout, (void **)&gOrigRowLayout);
    W00TRezaHook(gBubbleViewClass, "layoutSubviews", "v16@0:8",
                 (IMP)hook_bubbleLayout, (void **)&gOrigBubbleLayout);

    Class threadViewCls = objc_getClass("MSGThreadView");
    W00TRezaHook(threadViewCls, "setBackgroundView:", "v24@0:8@16",
                 (IMP)hook_threadSetBgView, (void **)&gOrigThreadSetBgView);
    W00TRezaHook(threadViewCls, "layoutSubviews", "v16@0:8",
                 (IMP)hook_threadViewLayout, (void **)&gOrigThreadViewLayout);

    // 4) Inbox / Chat List
    gThreadRowCellClass  = objc_getClass("_TtC16MSGThreadRowCell16MSGThreadRowCell");
    gWordmarkClass       = objc_getClass("MSGMessengerWordmarkView");
    gTrayCollectionClass = objc_getClass("MSGInboxTrayCollectionView");

    Class binderCls = objc_getClass("MSGListBinder");
    W00TRezaHook(binderCls, "tableView:heightForRowAtIndexPath:", "d32@0:8@16@24",
                 (IMP)hook_binderHeight, (void **)&gOrigBinderHeight);
    W00TRezaHook(binderCls, "tableView:willDisplayCell:forRowAtIndexPath:", "v40@0:8@16@24@32",
                 (IMP)hook_binderWillDisplay, (void **)&gOrigBinderWillDisplay);
    W00TRezaHook(gThreadRowCellClass, "layoutSubviews", "v16@0:8",
                 (IMP)hook_threadRowLayout, (void **)&gOrigThreadRowLayout);
    W00TRezaHook(objc_getClass("_TtC20LightSpeedThreadList27MSGThreadListViewController"), "viewDidLayoutSubviews",
                 "v16@0:8", (IMP)hook_threadListLayout, (void **)&gOrigThreadListLayout);
    W00TRezaHook(objc_getClass("MSGInboxViewController"), "viewDidLayoutSubviews", "v16@0:8",
                 (IMP)hook_inboxVCLayout, (void **)&gOrigInboxVCLayout);

    // 5) Thread Header & Navigation Bar
    Class titleCls = objc_getClass("MSGNavigationThreadViewTitleView");
    gTitleAvatarIvar     = W00TRezaCheckedIvar(titleCls, "_avatarView", "@");
    gTitleLabelIvar      = W00TRezaCheckedIvar(titleCls, "_titleLabel", "@");
    gTitleSubtitleIvar   = W00TRezaCheckedIvar(titleCls, "_subtitleLabel", "@");
    gTitleStackIvar      = W00TRezaCheckedIvar(titleCls, "_titleStackView", "@");
    gTitleBackBtnIvar    = W00TRezaCheckedIvar(titleCls, "_backButton", "@");
    gTitleRightStackIvar = W00TRezaCheckedIvar(titleCls, "_barButtonStackView", "@");
    W00TRezaHook(titleCls, "layoutSubviews", "v16@0:8",
                 (IMP)hook_titleViewLayout, (void **)&gOrigTitleViewLayout);

    Class navChildCls = objc_getClass("MDSNavigationChildContainerViewController");
    gNavChildOverlayIvar = W00TRezaCheckedIvar(navChildCls, "_colorOverlayView", "@");
    gNavChildBarIvar     = W00TRezaCheckedIvar(navChildCls, "_horizontalBar", "@");
    W00TRezaHook(navChildCls, "viewDidLayoutSubviews", "v16@0:8",
                 (IMP)hook_navChildLayout, (void **)&gOrigNavChildLayout);

    // 6) Composer & Floating Glass Tab Bar
    Class composerVC = objc_getClass("LSComposerViewController");
    Class composerView = objc_getClass("LSComposerView");
    gComposerInputBgContainerIvar = W00TRezaCheckedIvar(composerVC, "_inputBackgroundContainerView", "@");
    gComposerBlurViewIvar         = W00TRezaCheckedIvar(composerView, "_composerBarBlurBackgroundView", "@");
    gComposerCapsuleViewIvar      = W00TRezaCheckedIvar(composerView, "_composerBarCapsuleView", "@");

    W00TRezaHook(composerVC, "_textInputBackgroundCornerRadius", "d16@0:8",
                 (IMP)hook_composerCornerRadius, (void **)&gOrigComposerRadius);
    W00TRezaHook(composerVC, "_sendBarButtonCornerRadiusForStyle:", "d24@0:8q16",
                 (IMP)hook_sendBtnRadius, (void **)&gOrigSendBtnRadius);
    W00TRezaHook(composerVC, "_sendBarButtonBackgroundColorForStyle:", "@24@0:8q16",
                 (IMP)hook_sendBtnBg, (void **)&gOrigSendBtnBg);
    W00TRezaHook(composerVC, "_sendBarButtonTintColorForStyle:", "@24@0:8q16",
                 (IMP)hook_sendBtnTint, (void **)&gOrigSendBtnTint);
    W00TRezaHook(composerVC, "viewDidLayoutSubviews", "v16@0:8",
                 (IMP)hook_composerVCLayout, (void **)&gOrigComposerVCLayout);
    W00TRezaHook(composerView, "_updateBackgroundBlurView:withProps:", "v32@0:8@16@24",
                 (IMP)hook_composerUpdateBlur, (void **)&gOrigComposerUpdateBlur);
    W00TRezaHook(composerView, "_updateComposerStackViewBackgroundWithProps:", "v24@0:8@16",
                 (IMP)hook_composerUpdateBg, (void **)&gOrigComposerUpdateBg);
    W00TRezaHook(objc_getClass("LSTextView"), "setPlaceholderTextColor:", "v24@0:8@16",
                 (IMP)hook_textViewPlaceholderColor, (void **)&gOrigTextViewPlaceholderColor);

    gTabBarClass            = objc_getClass("_TtC15MDSModernTabBar15MDSModernTabBar");
    gTabButtonClass         = objc_getClass("_TtC15MDSModernTabBar21MDSModernTabBarButton");
    gFloatingContainerClass = objc_getClass("_TtC24MDSFloatingContainerView24MDSFloatingContainerView");

    W00TRezaHook(gTabBarClass, "layoutSubviews", "v16@0:8",
                 (IMP)hook_tabBarLayout, (void **)&gOrigTabBarLayout);
    W00TRezaHook(gTabButtonClass, "layoutSubviews", "v16@0:8",
                 (IMP)hook_tabButtonLayout, (void **)&gOrigTabButtonLayout);
}

static void W00TRezaImageAdded(const struct mach_header *mh, intptr_t slide) {
    (void)mh; (void)slide;
    if (atomic_load_explicit(&gRezaWatchImages, memory_order_relaxed)) {
        W00TRezaInstallHooksIfReady();
    }
}

__attribute__((constructor))
static void W00TRezaInit(void) {
    if ([NSBundle.mainBundle.bundlePath hasSuffix:@".appex"]) return;
    W00TRezaLoadConfig();
    atomic_store_explicit(&gRezaWatchImages, YES, memory_order_relaxed);
    _dyld_register_func_for_add_image(W00TRezaImageAdded);
    W00TRezaInstallHooksIfReady();

    NSNotificationCenter *nc = NSNotificationCenter.defaultCenter;
    [nc addObserverForName:UIWindowDidBecomeKeyNotification object:nil queue:NSOperationQueue.mainQueue
                usingBlock:^(NSNotification *n) {
        W00TRezaInstallHooksIfReady();
        if (W00TRezaIsMessengerApp() && [n.object isKindOfClass:UIWindow.class]) {
            W00TRezaAttachGesture((UIWindow *)n.object);
        }
    }];
    [nc addObserverForName:UIWindowDidBecomeVisibleNotification object:nil queue:NSOperationQueue.mainQueue
                usingBlock:^(NSNotification *n) {
        if (W00TRezaIsMessengerApp() && [n.object isKindOfClass:UIWindow.class]) {
            W00TRezaAttachGesture((UIWindow *)n.object);
        }
    }];
}
