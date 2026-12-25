// Facebook 591.0.0+ (iPhone): force-enable 2026 centered First Impression profile header,
// iOS 26 Liquid Glass top nav bar ("For You" + action chips), and floating tab bar + search FAB.
// Hold two fingers for colors, or three fingers on the profile for layout diagnostics.
#import <UIKit/UIKit.h>
#import <QuartzCore/QuartzCore.h>
#import <dlfcn.h>
#import <mach-o/dyld.h>
#import <math.h>
#import <objc/runtime.h>
#import <stdatomic.h>
#import <stdint.h>
#import <string.h>
#import "W00TAccent.h"

typedef struct { uint64_t spec; } W00TMCSpec;

// Verified 28-bit MobileConfig keys: (configId << 16) | paramId.
// Config IDs are refreshed live from FBSharedFramework exported structs via dlsym at startup.
static uint32_t gCfgFirstImpression2026 = 0x084a;
static uint32_t gCfgProfileRedesign2025 = 0x02ea;
static uint32_t gCfgCoverPhotoEdit2026  = 0x08f6;
static uint32_t gCfgProfileBugFixes2026 = 0x07e4;
static uint32_t gCfgHighlights26H1      = 0x0915;
static uint32_t gCfgFloatingTabBar      = 0x02bc;
static uint32_t gCfgProfileCanvas       = 0x0940;
static uint32_t gCfgLiquidGlassSL       = 0x0b9c;
static const uint32_t kCfgFDSLiquidGlass = 0x087f;

static uint32_t gFirstImpressionKeys[5] = {
    0x084a0000u, // cover_photo_aspect_ratio (double)
    0x084a0002u, // profile_pic_size (double)
    0x084a0004u, // profile_picture_cover_photo_vertical_overlap (double)
    0x084a0005u, // camera_icon_cover_photo_bottomsheet_bypassed (BOOL)
    0x084a0008u, // cover_area_bottomsheet_bypassed (BOOL)
};
static uint32_t gRedesign2025NavKeys[2] = {
    0x02ea0006u, // update_transparent_nav_bar_scroll_transition_point_for_profile_redesign
    0x02ea0008u, // enable_profile_nav_bar_initial_scroll_listener
};
static uint32_t gCoverEdit2026Key = 0x08f60000u; // simplified_single_cover_photo_edit_enabled
static uint32_t gBugFix2026Keys[2] = {
    0x07e40001u, // fix_transparent_nav_bar_scroll
    0x07e40013u, // enable_cover_photo_picker_nav_item_reapply
};
static uint32_t gHighlightsKeys[3] = {
    0x09150000u, // enable_stacked_backing_card
    0x09150001u, // enable_story_count_badge
    0x09150002u, // enable_create_highlight_tile_restyle
};
static uint32_t gCanvasKeys[5] = {
    0x09400000u, // [0] enable_for_you_canvas_entrypoint_in_nav_bar
    0x09400002u, // [2] hide_native_nav_bar (kept NO)
    0x09400003u, // [3] enable_action_chips_in_navbar
    0x09400005u, // [5] enable_canvas_prefetch
    0x09400007u, // [6] enable_entrypoint_badge
};
static uint32_t gLiquidGlassSLKeys[2] = {
    0x0b9c0000u, // [0] enable Liquid Glass override
    0x0b9c0001u, // [1] reset Liquid Glass override (kept NO)
};

static BOOL gIsIOS26OrLater = NO;
static int64_t gFloatingTabBarContainerStyle = 2; // 4 = Liquid Glass (iOS 26+), 2 = Thin Material

// Live diagnostic counters for the profile report.
static _Atomic int gHitsFI = 0;
static _Atomic int gHitsCanvas = 0;
static _Atomic int gHitsFTB = 0;
static _Atomic int gHitsLG = 0;
static _Atomic int gHitsFDSLG = 0;
static _Atomic int gHitsBloksLayout = 0;
static _Atomic int gHitsProfileLayout = 0;
static NSString *gLastHeaderDiag = @"not run yet";
static void (*originalLayout)(UIView *, SEL);
static IMP originalSearchTab;
static IMP originalContainerStyle;
static NSString *gLastTabDiag = @"not run yet";

static inline uint32_t mcKey28(uint64_t spec) { return (uint32_t)((spec >> 16) & 0x0fffffffULL); }
static inline uint32_t mcCfg12(uint64_t spec) { return (uint32_t)((spec >> 32) & 0x0fffULL); }
static inline uint32_t mcParam16(uint64_t spec) { return (uint32_t)((spec >> 16) & 0xffffULL); }
static inline uint32_t mcUnitType12(uint64_t spec) { return (uint32_t)((spec >> 48) & 0x0fffULL); }

static void resolveMCConfigIDs(void) {
    // shortcut: resolves exact specifiers via exported FBSharedFramework MC structs, upgrade to __DATA_CONST table scan if Meta stops exporting MC structs
    const uint64_t *fi = (const uint64_t *)dlsym(RTLD_DEFAULT, "ios_profile_first_impression_2026");
    if (fi && mcCfg12(fi[0]) != 0) {
        gCfgFirstImpression2026 = mcCfg12(fi[0]);
        for (int i = 0; i < 5; i++) {
            if (mcCfg12(fi[i]) == gCfgFirstImpression2026) gFirstImpressionKeys[i] = mcKey28(fi[i]);
        }
    }
    const uint64_t *r25 = (const uint64_t *)dlsym(RTLD_DEFAULT, "ios_profile_redesign_h1_2025");
    if (r25 && mcCfg12(r25[0]) != 0) {
        gCfgProfileRedesign2025 = mcCfg12(r25[0]);
        if (mcCfg12(r25[3]) == gCfgProfileRedesign2025) gRedesign2025NavKeys[0] = mcKey28(r25[3]);
        if (mcCfg12(r25[4]) == gCfgProfileRedesign2025) gRedesign2025NavKeys[1] = mcKey28(r25[4]);
    }
    const uint64_t *ce = (const uint64_t *)dlsym(RTLD_DEFAULT, "ios_profile_new_cover_photo_edit_2026");
    if (ce && mcCfg12(ce[0]) != 0) {
        gCfgCoverPhotoEdit2026 = mcCfg12(ce[0]);
        gCoverEdit2026Key = mcKey28(ce[0]);
    }
    const uint64_t *bf = (const uint64_t *)dlsym(RTLD_DEFAULT, "fb_ios_profile_bug_fixes_2026");
    if (bf && mcCfg12(bf[0]) != 0) {
        gCfgProfileBugFixes2026 = mcCfg12(bf[0]);
        if (mcCfg12(bf[1]) == gCfgProfileBugFixes2026) gBugFix2026Keys[0] = mcKey28(bf[1]);
        if (mcCfg12(bf[9]) == gCfgProfileBugFixes2026) gBugFix2026Keys[1] = mcKey28(bf[9]);
    }
    const uint64_t *hl = (const uint64_t *)dlsym(RTLD_DEFAULT, "ios_profile_highlights_tray_refresh_26_h1");
    if (hl && mcCfg12(hl[0]) != 0) {
        gCfgHighlights26H1 = mcCfg12(hl[0]);
        for (int i = 0; i < 3; i++) {
            if (mcCfg12(hl[i]) == gCfgHighlights26H1) gHighlightsKeys[i] = mcKey28(hl[i]);
        }
    }
    const uint64_t *cv = (const uint64_t *)dlsym(RTLD_DEFAULT, "ios_profile_canvas");
    if (cv && mcCfg12(cv[0]) != 0) {
        gCfgProfileCanvas = mcCfg12(cv[0]);
        static const int cvIdx[5] = {0, 2, 3, 5, 6};
        for (int i = 0; i < 5; i++) {
            if (mcCfg12(cv[cvIdx[i]]) == gCfgProfileCanvas) gCanvasKeys[i] = mcKey28(cv[cvIdx[i]]);
        }
    }
    const uint64_t *lg = (const uint64_t *)dlsym(RTLD_DEFAULT, "fbios_liquid_glass_sessionless");
    if (lg && mcCfg12(lg[0]) != 0) {
        gCfgLiquidGlassSL = mcCfg12(lg[0]);
        gLiquidGlassSLKeys[0] = mcKey28(lg[0]);
        if (mcCfg12(lg[1]) == gCfgLiquidGlassSL) gLiquidGlassSLKeys[1] = mcKey28(lg[1]);
    }
    const uint64_t *ftb = (const uint64_t *)dlsym(RTLD_DEFAULT, "fbios_navigation_floating_tab_bar");
    if (ftb && mcCfg12(ftb[0]) != 0) {
        gCfgFloatingTabBar = mcCfg12(ftb[0]);
    }
}

static inline BOOL overrideBool(uint64_t spec, BOOL *outVal) {
    uint32_t cfg = mcCfg12(spec);
    if (cfg != gCfgFloatingTabBar &&
        cfg != gCfgFirstImpression2026 &&
        cfg != gCfgProfileCanvas &&
        cfg != gCfgLiquidGlassSL &&
        cfg != kCfgFDSLiquidGlass &&
        cfg != gCfgProfileRedesign2025 &&
        cfg != gCfgCoverPhotoEdit2026 &&
        cfg != gCfgProfileBugFixes2026 &&
        cfg != gCfgHighlights26H1) {
        return NO;
    }
    uint32_t key = mcKey28(spec);
    if (cfg == gCfgFirstImpression2026) {
        if (key == gFirstImpressionKeys[3] || key == gFirstImpressionKeys[4]) {
            atomic_fetch_add_explicit(&gHitsFI, 1, memory_order_relaxed);
            *outVal = YES;
            return YES;
        }
        return NO;
    }
    if (cfg == gCfgProfileCanvas) {
        if (key == gCanvasKeys[0] || key == gCanvasKeys[2] ||
            key == gCanvasKeys[3] || key == gCanvasKeys[4]) {
            atomic_fetch_add_explicit(&gHitsCanvas, 1, memory_order_relaxed);
            *outVal = YES;
            return YES;
        }
        if (key == gCanvasKeys[1]) {
            atomic_fetch_add_explicit(&gHitsCanvas, 1, memory_order_relaxed);
            *outVal = NO;
            return YES;
        }
        return NO;
    }
    if (cfg == gCfgLiquidGlassSL && gIsIOS26OrLater && mcUnitType12(spec) == 0x0041u) {
        if (key == gLiquidGlassSLKeys[0]) {
            atomic_fetch_add_explicit(&gHitsLG, 1, memory_order_relaxed);
            *outVal = YES;
            return YES;
        }
        if (key == gLiquidGlassSLKeys[1]) {
            atomic_fetch_add_explicit(&gHitsLG, 1, memory_order_relaxed);
            *outVal = NO;
            return YES;
        }
        return NO;
    }
    if (cfg == kCfgFDSLiquidGlass && gIsIOS26OrLater && mcUnitType12(spec) == 0x0101u) {
        switch (mcParam16(spec)) {
            case 0x0000: // context_menu_glass_effect_enabled
            case 0x0003: // context_menu_liquid_animation_enabled
            case 0x0006: // reactions_menu_glass_effect_enabled
            case 0x0007: // floating_tab_bar_glass_effect_enabled
                atomic_fetch_add_explicit(&gHitsFDSLG, 1, memory_order_relaxed);
                *outVal = YES;
                return YES;
            default:
                return NO;
        }
    }
    if (cfg == gCfgFloatingTabBar) {
        switch (mcParam16(spec)) {
            case 0x0000: // enable_floating_tab_bar_infra
            case 0x0002: // enable_blurred_background
            case 0x0008: // enable_scroll_away_on_profile
            case 0x000c: // should_use_floating_cta_profile
            case 0x0016: // enable_theme_based_gradient_mask
            case 0x0026: // enable_profile_floating_cta_content_inset_update
            case 0x0082: // use_dedicated_floating_tab_bar
            case 0x0083: // dedicated_floating_tab_bar_use_accent_selection
            case 0x0084: // dedicated_floating_tab_bar_enable_pan_to_switch
            case 0x0085: // dedicated_floating_tab_bar_pan_uses_chase
            case 0x0086: // dedicated_floating_tab_bar_pan_rubber_band
            case 0x0089: // dedicated_floating_tab_bar_pan_uses_glass_indicator
            case 0x0090: // dedicated_floating_tab_bar_enable_search_tab
            case 0x0094: // keep_search_fab_during_scroll_away
            case 0x00a5: // dedicated_floating_tab_bar_search_exit_uses_back_chevron
            case 0x00a6: // dedicated_floating_tab_bar_search_exit_to_previous_tab
            case 0x00a7: // dedicated_floating_tab_bar_search_swipe_back_follows_exit
            case 0x00b7: // tab_bar_transition_uses_built_container_style
            case 0x00bc: // dedicated_floating_tab_bar_container_uses_accent_pill
                atomic_fetch_add_explicit(&gHitsFTB, 1, memory_order_relaxed);
                *outVal = YES;
                return YES;
            default:
                return NO;
        }
    }
    if (cfg == gCfgProfileRedesign2025) {
        if (key == gRedesign2025NavKeys[0] || key == gRedesign2025NavKeys[1]) {
            *outVal = YES;
            return YES;
        }
        return NO;
    }
    if (cfg == gCfgCoverPhotoEdit2026 && key == gCoverEdit2026Key) {
        *outVal = YES;
        return YES;
    }
    if (cfg == gCfgProfileBugFixes2026) {
        if (key == gBugFix2026Keys[0] || key == gBugFix2026Keys[1]) {
            *outVal = YES;
            return YES;
        }
        return NO;
    }
    if (cfg == gCfgHighlights26H1) {
        if (key == gHighlightsKeys[0] || key == gHighlightsKeys[1] || key == gHighlightsKeys[2]) {
            *outVal = YES;
            return YES;
        }
    }
    return NO;
}

static inline BOOL overrideDouble(uint64_t spec, double *outVal) {
    if (mcCfg12(spec) != gCfgFirstImpression2026) return NO;
    uint32_t key = mcKey28(spec);
    if (key == gFirstImpressionKeys[0]) { atomic_fetch_add_explicit(&gHitsFI, 1, memory_order_relaxed); *outVal = 1.55336; return YES; }
    if (key == gFirstImpressionKeys[1]) { atomic_fetch_add_explicit(&gHitsFI, 1, memory_order_relaxed); *outVal = 204.0;   return YES; }
    if (key == gFirstImpressionKeys[2]) { atomic_fetch_add_explicit(&gHitsFI, 1, memory_order_relaxed); *outVal = 0.55;    return YES; }
    return NO;
}

static inline BOOL overrideInt64(uint64_t spec, int64_t *outVal) {
    if (mcCfg12(spec) == gCfgFloatingTabBar && mcParam16(spec) == 0x00bb) {
        atomic_fetch_add_explicit(&gHitsFTB, 1, memory_order_relaxed);
        *outVal = gFloatingTabBarContainerStyle;
        return YES;
    }
    return NO;
}

// --- FBMobileConfigContextObjcImpl hooks (verified ARM64 ABI) ---
static BOOL (*origGetBool)(id, SEL, W00TMCSpec);
static BOOL (*origGetBoolDef)(id, SEL, W00TMCSpec, BOOL);
static BOOL (*origGetBoolOpt)(id, SEL, W00TMCSpec, id);
static BOOL (*origGetBoolOptDef)(id, SEL, W00TMCSpec, id, BOOL);

static double (*origGetDouble)(id, SEL, W00TMCSpec);
static double (*origGetDoubleDef)(id, SEL, W00TMCSpec, double);
static double (*origGetDoubleOpt)(id, SEL, W00TMCSpec, id);
static double (*origGetDoubleOptDef)(id, SEL, W00TMCSpec, id, double);

static int64_t (*origGetInt64)(id, SEL, W00TMCSpec);
static int64_t (*origGetInt64Def)(id, SEL, W00TMCSpec, int64_t);
static int64_t (*origGetInt64Opt)(id, SEL, W00TMCSpec, id);
static int64_t (*origGetInt64OptDef)(id, SEL, W00TMCSpec, id, int64_t);

static BOOL hookGetBool(id self, SEL cmd, W00TMCSpec s) {
    BOOL v = NO; return overrideBool(s.spec, &v) ? v : origGetBool(self, cmd, s);
}
static BOOL hookGetBoolDef(id self, SEL cmd, W00TMCSpec s, BOOL d) {
    BOOL v = NO; return overrideBool(s.spec, &v) ? v : origGetBoolDef(self, cmd, s, d);
}
static BOOL hookGetBoolOpt(id self, SEL cmd, W00TMCSpec s, id opt) {
    BOOL v = NO; return overrideBool(s.spec, &v) ? v : origGetBoolOpt(self, cmd, s, opt);
}
static BOOL hookGetBoolOptDef(id self, SEL cmd, W00TMCSpec s, id opt, BOOL d) {
    BOOL v = NO; return overrideBool(s.spec, &v) ? v : origGetBoolOptDef(self, cmd, s, opt, d);
}

static double hookGetDouble(id self, SEL cmd, W00TMCSpec s) {
    double v = 0.0; return overrideDouble(s.spec, &v) ? v : origGetDouble(self, cmd, s);
}
static double hookGetDoubleDef(id self, SEL cmd, W00TMCSpec s, double d) {
    double v = 0.0; return overrideDouble(s.spec, &v) ? v : origGetDoubleDef(self, cmd, s, d);
}
static double hookGetDoubleOpt(id self, SEL cmd, W00TMCSpec s, id opt) {
    double v = 0.0; return overrideDouble(s.spec, &v) ? v : origGetDoubleOpt(self, cmd, s, opt);
}
static double hookGetDoubleOptDef(id self, SEL cmd, W00TMCSpec s, id opt, double d) {
    double v = 0.0; return overrideDouble(s.spec, &v) ? v : origGetDoubleOptDef(self, cmd, s, opt, d);
}

static int64_t hookGetInt64(id self, SEL cmd, W00TMCSpec s) {
    int64_t v = 0; return overrideInt64(s.spec, &v) ? v : origGetInt64(self, cmd, s);
}
static int64_t hookGetInt64Def(id self, SEL cmd, W00TMCSpec s, int64_t d) {
    int64_t v = 0; return overrideInt64(s.spec, &v) ? v : origGetInt64Def(self, cmd, s, d);
}
static int64_t hookGetInt64Opt(id self, SEL cmd, W00TMCSpec s, id opt) {
    int64_t v = 0; return overrideInt64(s.spec, &v) ? v : origGetInt64Opt(self, cmd, s, opt);
}
static int64_t hookGetInt64OptDef(id self, SEL cmd, W00TMCSpec s, id opt, int64_t d) {
    int64_t v = 0; return overrideInt64(s.spec, &v) ? v : origGetInt64OptDef(self, cmd, s, opt, d);
}

static Method matchingMethod(Class cls, SEL sel, const char *expectedEnc) {
    if (!cls) return NULL;
    Method m = class_getInstanceMethod(cls, sel);
    const char *encoding = m ? method_getTypeEncoding(m) : NULL;
    return encoding && strcmp(encoding, expectedEnc) == 0 ? m : NULL;
}

static Ivar objectIvar(Class cls, const char *name) {
    Ivar ivar = cls ? class_getInstanceVariable(cls, name) : NULL;
    const char *type = ivar ? ivar_getTypeEncoding(ivar) : NULL;
    return type && type[0] == '@' ? ivar : NULL;
}

static void replaceMethodChecked(Class cls, const char *selName, const char *expectedEnc, IMP replacement, IMP *origOut) {
    if (!cls || *origOut) return;
    SEL sel = sel_registerName(selName);
    Method m = matchingMethod(cls, sel, expectedEnc);
    if (!m) return;
    *origOut = method_getImplementation(m);
    class_replaceMethod(cls, sel, replacement, expectedEnc);
}

static void installMobileConfigHooks(void) {
    Class mc = NSClassFromString(@"FBMobileConfigContextObjcImpl");
    if (!mc) return;
    // Publish the keys before installing any getters. Subsequent installs can
    // run while Facebook is reading the configuration on background queues.
    static dispatch_once_t keysOnce;
    dispatch_once(&keysOnce, ^{ resolveMCConfigIDs(); });
    replaceMethodChecked(mc, "getBool:",                         "B24@0:8{mc_bool_param_t=Q}16",      (IMP)hookGetBool,         (IMP *)&origGetBool);
    replaceMethodChecked(mc, "getBool:withDefault:",             "B28@0:8{mc_bool_param_t=Q}16B24",   (IMP)hookGetBoolDef,      (IMP *)&origGetBoolDef);
    replaceMethodChecked(mc, "getBool:withOptions:",             "B32@0:8{mc_bool_param_t=Q}16@24",   (IMP)hookGetBoolOpt,      (IMP *)&origGetBoolOpt);
    replaceMethodChecked(mc, "getBool:withOptions:withDefault:", "B36@0:8{mc_bool_param_t=Q}16@24B32",(IMP)hookGetBoolOptDef,   (IMP *)&origGetBoolOptDef);
    replaceMethodChecked(mc, "getDouble:",                       "d24@0:8{mc_double_param_t=Q}16",    (IMP)hookGetDouble,       (IMP *)&origGetDouble);
    replaceMethodChecked(mc, "getDouble:withDefault:",           "d32@0:8{mc_double_param_t=Q}16d24", (IMP)hookGetDoubleDef,    (IMP *)&origGetDoubleDef);
    replaceMethodChecked(mc, "getDouble:withOptions:",           "d32@0:8{mc_double_param_t=Q}16@24", (IMP)hookGetDoubleOpt,    (IMP *)&origGetDoubleOpt);
    replaceMethodChecked(mc, "getDouble:withOptions:withDefault:","d40@0:8{mc_double_param_t=Q}16@24d32",(IMP)hookGetDoubleOptDef,(IMP *)&origGetDoubleOptDef);
    replaceMethodChecked(mc, "getInt64:",                        "q24@0:8{mc_long_param_t=Q}16",      (IMP)hookGetInt64,        (IMP *)&origGetInt64);
    replaceMethodChecked(mc, "getInt64:withDefault:",            "q32@0:8{mc_long_param_t=Q}16q24",   (IMP)hookGetInt64Def,     (IMP *)&origGetInt64Def);
    replaceMethodChecked(mc, "getInt64:withOptions:",            "q32@0:8{mc_long_param_t=Q}16@24",   (IMP)hookGetInt64Opt,     (IMP *)&origGetInt64Opt);
    replaceMethodChecked(mc, "getInt64:withOptions:withDefault:","q40@0:8{mc_long_param_t=Q}16@24q32",(IMP)hookGetInt64OptDef,  (IMP *)&origGetInt64OptDef);
}

// --- FBProfileMediaSizeStaticFuncs: route normal avatar sizing to centered 200pt formula ---
static double (*origProfileMediaSize)(id, SEL, id);
static double (*centeredProfileMediaSize)(id, SEL);
static SEL centeredSizeSel;

static double hookProfileMediaSize(id self, SEL cmd, id session) {
    if (centeredProfileMediaSize) return centeredProfileMediaSize(self, centeredSizeSel);
    return origProfileMediaSize(self, cmd, session);
}

static void installProfileMediaSizeHook(void) {
    if (origProfileMediaSize) return;
    Class cls = NSClassFromString(@"_TtC18FBProfileMediaSize29FBProfileMediaSizeStaticFuncs");
    if (!cls) return;
    Class meta = object_getClass(cls);
    centeredSizeSel = sel_registerName("profileMediaComponentSizeCenterAligned");
    Method centeredM = matchingMethod(meta, centeredSizeSel, "d16@0:8");
    if (!centeredM) return;
    centeredProfileMediaSize = (double (*)(id, SEL))method_getImplementation(centeredM);
    replaceMethodChecked(meta, "profileMediaComponentSize:", "d24@0:8@16",
                         (IMP)hookProfileMediaSize, (IMP *)&origProfileMediaSize);
}

// --- 2026 Centered Profile Header Engine ---
// shortcut: transforms mounted Bloks/ComponentKit geometry inside FBProfileViewController, upgrade to Bloks AST rewrite if Meta ships a live-captured profileBloksCoverArea schema
static Class gProfileVCClass;
static Class gCKBloksViewClass;
static Class gRichTextViewClass;
static Class gRichTextKitViewClass;
static Class gMetaTextViewClass;
static Class gNetImageViewClass;
static Class gWebImageViewClass;
static Class gFOAImageViewClass;
static Class gRoundedImageViewClass;
static Class gMetaImageViewClass;
static Class gFlexViewClass;
static Class gFlexCornerViewClass;
static Ivar  gRichTextAttrStrIvar;
static Ivar  gRichTextKitAttrStrIvar;
static Ivar  gBloksContentViewIvar;
static Ivar  gFlexBackgroundLayerIvar;
static Ivar  gProfileHeaderControllerIvar;
static Ivar  gProfileHeaderHeightConstraintIvar;

static char kViewSnapKey;
static char kTouchedViewsKey;
static char kOrigHostHKey;
static char kProfileCVStateKey;
static char kBioSnapKey;
static char kDiagGestureKey;

@interface W00TViewSnap : NSObject
@property (nonatomic) CGRect origFrame;
@property (nonatomic) CGRect appliedFrame;
@property (nonatomic) CGAffineTransform origTransform;
@property (nonatomic) CGAffineTransform appliedTransform;
@property (nonatomic) CGPoint origCenter;
@property (nonatomic) CGPoint appliedCenter;
@property (nonatomic) CGRect origBounds;
@property (nonatomic) BOOL usedTransform;
@property (nonatomic) BOOL origClips;
@property (nonatomic) CGFloat origZ;
@end
@implementation W00TViewSnap
@end

@interface W00THeightPair : NSObject
@property (nonatomic) CGFloat origH;
@property (nonatomic) CGFloat appliedH;
@end
@implementation W00THeightPair
@end

@interface W00TProfileCVState : NSObject
@property (nonatomic, strong) NSIndexPath *headerIndexPath;
@property (nonatomic) CGFloat deltaH;
@property (nonatomic) CGFloat origHeaderH;
@property (nonatomic) BOOL invalidationPending;
@end
@implementation W00TProfileCVState
@end

static inline BOOL rectNear(CGRect a, CGRect b) {
    return fabs(a.origin.x - b.origin.x) < 1.0 &&
           fabs(a.origin.y - b.origin.y) < 1.0 &&
           fabs(a.size.width - b.size.width) < 1.0 &&
           fabs(a.size.height - b.size.height) < 1.0;
}

static inline BOOL pointNear(CGPoint a, CGPoint b) {
    return fabs(a.x - b.x) < 1.0 && fabs(a.y - b.y) < 1.0;
}

static inline BOOL transformNear(CGAffineTransform a, CGAffineTransform b) {
    return fabs(a.a - b.a) < 0.01 && fabs(a.d - b.d) < 0.01 &&
           fabs(a.b - b.b) < 0.01 && fabs(a.c - b.c) < 0.01 &&
           fabs(a.tx - b.tx) < 1.0 && fabs(a.ty - b.ty) < 1.0;
}

static UIViewController *enclosingProfileVC(UIView *view) {
    if (!gProfileVCClass) gProfileVCClass = NSClassFromString(@"FBProfileViewController");
    if (!gProfileVCClass || !view) return nil;
    UIResponder *r = view.nextResponder;
    for (int i = 0; i < 60 && r; i++) {
        if ([r isKindOfClass:gProfileVCClass]) return (UIViewController *)r;
        if ([r isKindOfClass:UIViewController.class]) {
            UIViewController *vc = (UIViewController *)r;
            UIViewController *cur = vc;
            for (int j = 0; j < 12 && cur; j++) {
                if ([cur isKindOfClass:gProfileVCClass]) return cur;
                cur = cur.parentViewController;
            }
            r = vc.viewIfLoaded.superview;
            continue;
        }
        r = r.nextResponder;
    }
    return nil;
}

static UICollectionViewCell *enclosingCell(UIView *view, UICollectionView **outCV) {
    UICollectionViewCell *cell = nil;
    UICollectionView *cv = nil;
    UIView *cur = view;
    for (int i = 0; i < 24 && cur; i++) {
        if (!cell && [cur isKindOfClass:UICollectionViewCell.class]) cell = (UICollectionViewCell *)cur;
        if ([cur isKindOfClass:UICollectionView.class]) { cv = (UICollectionView *)cur; break; }
        cur = cur.superview;
    }
    if (outCV) *outCV = cv;
    return cell;
}

static UIView *profileHeaderSurface(UIViewController *profileVC) {
    if (!gProfileHeaderControllerIvar || ![profileVC isKindOfClass:gProfileVCClass]) return nil;
    UIViewController *controller = object_getIvar(profileVC, gProfileHeaderControllerIvar);
    if (![controller isKindOfClass:UIViewController.class]) return nil;
    UIView *header = controller.viewIfLoaded;
    if (!header.window || header.hidden || header == profileVC.viewIfLoaded ||
        ![header isDescendantOfView:profileVC.viewIfLoaded]) return nil;
    return header;
}

static W00TViewSnap *snapshotOrUpdateView(UIView *v, NSHashTable<UIView *> *touched) {
    if (!v) return nil;
    W00TViewSnap *snap = objc_getAssociatedObject(v, &kViewSnapKey);
    if (!snap) {
        snap = [W00TViewSnap new];
        snap.origTransform = v.transform;
        snap.origBounds = v.bounds;
        snap.origCenter = v.center;
        snap.origFrame = CGAffineTransformIsIdentity(v.transform) ? v.frame : CGRectZero;
        // Ancestors may only have clipping changed, with no subsequent frame write.
        snap.appliedFrame = snap.origFrame;
        snap.appliedCenter = snap.origCenter;
        snap.appliedTransform = snap.origTransform;
        snap.usedTransform = !CGAffineTransformIsIdentity(v.transform);
        snap.origClips = v.clipsToBounds;
        snap.origZ = v.layer.zPosition;
        objc_setAssociatedObject(v, &kViewSnapKey, snap, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    }
    if (touched) [touched addObject:v];
    return snap;
}

static void restoreTouchedViews(UIView *host) {
    NSHashTable<UIView *> *touched = objc_getAssociatedObject(host, &kTouchedViewsKey);
    if (!touched || touched.count == 0) return;
    for (UIView *v in touched.allObjects) {
        W00TViewSnap *snap = objc_getAssociatedObject(v, &kViewSnapKey);
        if (!snap) continue;
        BOOL matches = snap.usedTransform
            ? transformNear(v.transform, snap.appliedTransform)
            : CGAffineTransformIsIdentity(v.transform) && rectNear(v.frame, snap.appliedFrame);
        if (matches) {
            if (!snap.usedTransform) {
                v.bounds = snap.origBounds;
                v.center = snap.origCenter;
            } else if (pointNear(v.center, snap.appliedCenter)) {
                // Keep size changes made by Facebook while the image was scaled.
                v.center = snap.origCenter;
            }
            v.transform = snap.origTransform;
            v.clipsToBounds = snap.origClips;
            v.layer.zPosition = snap.origZ;
        }
        objc_setAssociatedObject(v, &kViewSnapKey, nil, OBJC_ASSOCIATION_ASSIGN);
    }
    [touched removeAllObjects];
}

static void applyFrameSaved(UIView *v, CGRect f, NSHashTable<UIView *> *touched) {
    W00TViewSnap *snap = snapshotOrUpdateView(v, touched);
    v.transform = CGAffineTransformIdentity;
    v.frame = f;
    snap.usedTransform = NO;
    snap.appliedFrame = f;
}

static void applyTransformCenterSaved(UIView *v, CGAffineTransform t, CGPoint center, NSHashTable<UIView *> *touched) {
    W00TViewSnap *snap = snapshotOrUpdateView(v, touched);
    v.transform = CGAffineTransformIdentity;
    v.bounds = snap.origBounds;
    v.center = center;
    v.transform = t;
    snap.usedTransform = YES;
    snap.appliedTransform = t;
    snap.appliedCenter = center;
}

static BOOL viewIsMedia(UIView *v) {
    if ([v isKindOfClass:UIImageView.class]) return YES;
    if (gNetImageViewClass && [v isKindOfClass:gNetImageViewClass]) return YES;
    if (gWebImageViewClass && [v isKindOfClass:gWebImageViewClass]) return YES;
    if (gFOAImageViewClass && [v isKindOfClass:gFOAImageViewClass]) return YES;
    if (gRoundedImageViewClass && [v isKindOfClass:gRoundedImageViewClass]) return YES;
    if (gMetaImageViewClass && [v isKindOfClass:gMetaImageViewClass]) return YES;
    if (v.layer.contents != nil && v.subviews.count == 0) return YES;
    return NO;
}

static BOOL viewIsText(UIView *v) {
    if ([v isKindOfClass:UILabel.class]) return YES;
    if (gRichTextViewClass && [v isKindOfClass:gRichTextViewClass]) return YES;
    if (gRichTextKitViewClass && [v isKindOfClass:gRichTextKitViewClass]) return YES;
    if (gMetaTextViewClass && [v isKindOfClass:gMetaTextViewClass]) return YES;
    return NO;
}

static BOOL viewHasVisibleTextDescendant(UIView *v) {
    if (v.hidden || v.alpha < 0.05) return NO;
    if (viewIsText(v)) return YES;
    for (UIView *sub in v.subviews) {
        if (viewHasVisibleTextDescendant(sub)) return YES;
    }
    return NO;
}

static BOOL viewHasMediaDescendant(UIView *v) {
    if (v.hidden || v.alpha < 0.05) return NO;
    if (viewIsMedia(v)) return YES;
    for (UIView *sub in v.subviews) {
        if (viewHasMediaDescendant(sub)) return YES;
    }
    return NO;
}

static BOOL viewHasRoundedSurface(UIView *v) {
    if (gFlexCornerViewClass && [v isKindOfClass:gFlexCornerViewClass]) return YES;
    if (v.layer.cornerRadius >= 8.0) return YES;
    if (v.layer.mask != nil) return YES;
    if (gFlexViewClass && [v isKindOfClass:gFlexViewClass] && gFlexBackgroundLayerIvar) {
        CALayer *bg = object_getIvar(v, gFlexBackgroundLayerIvar);
        if (bg && (bg.cornerRadius >= 8.0 || bg.mask != nil)) return YES;
    }
    for (CALayer *sub in v.layer.sublayers) {
        if (sub.cornerRadius >= 8.0 || sub.mask != nil) return YES;
    }
    return NO;
}

static BOOL viewHasOpaqueBackground(UIView *v) {
    if (v.backgroundColor) {
        CGFloat a = 0;
        if ([v.backgroundColor getRed:NULL green:NULL blue:NULL alpha:&a] && a > 0.25) return YES;
        if ([v.backgroundColor getWhite:NULL alpha:&a] && a > 0.25) return YES;
    }
    if (v.layer.backgroundColor && CGColorGetAlpha(v.layer.backgroundColor) > 0.25) return YES;
    if (gFlexViewClass && [v isKindOfClass:gFlexViewClass] && gFlexBackgroundLayerIvar) {
        CALayer *bg = object_getIvar(v, gFlexBackgroundLayerIvar);
        if (bg && bg.backgroundColor && CGColorGetAlpha(bg.backgroundColor) > 0.25) return YES;
    }
    for (CALayer *sub in v.layer.sublayers) {
        if (sub.backgroundColor && CGColorGetAlpha(sub.backgroundColor) > 0.25) return YES;
    }
    return NO;
}

static CGFloat tightContentWidth(UIView *v, CGFloat maxW) {
    CGFloat bw = v.bounds.size.width;
    if (bw <= 1.0) return 0.0;
    if ([v isKindOfClass:UILabel.class]) {
        CGSize s = [v sizeThatFits:CGSizeMake(maxW, 200.0)];
        if (s.width > 1.0) return MIN(bw, ceil(s.width));
    }
    if (gRichTextViewClass && [v isKindOfClass:gRichTextViewClass] && gRichTextAttrStrIvar) {
        id attr = object_getIvar(v, gRichTextAttrStrIvar);
        if ([attr isKindOfClass:NSAttributedString.class] && [(NSAttributedString *)attr length] > 0) {
            CGRect br = [(NSAttributedString *)attr boundingRectWithSize:CGSizeMake(maxW, 200.0)
                options:(NSStringDrawingUsesLineFragmentOrigin | NSStringDrawingUsesFontLeading)
                context:nil];
            if (br.size.width > 1.0) return MIN(bw, ceil(br.size.width));
        }
    }
    if (gRichTextKitViewClass && [v isKindOfClass:gRichTextKitViewClass] && gRichTextKitAttrStrIvar) {
        id attr = object_getIvar(v, gRichTextKitAttrStrIvar);
        if ([attr isKindOfClass:NSAttributedString.class] && [(NSAttributedString *)attr length] > 0) {
            CGRect br = [(NSAttributedString *)attr boundingRectWithSize:CGSizeMake(maxW, 200.0)
                options:(NSStringDrawingUsesLineFragmentOrigin | NSStringDrawingUsesFontLeading)
                context:nil];
            if (br.size.width > 1.0) return MIN(bw, ceil(br.size.width));
        }
    }
    if (viewIsText(v)) {
        CGSize s = [v sizeThatFits:CGSizeMake(maxW, 200.0)];
        if (s.width > 1.0 && s.width < bw) return ceil(s.width);
    }
    return bw;
}

static void collectAllVisibleViews(UIView *root, NSMutableArray<UIView *> *outViews) {
    for (UIView *sub in root.subviews) {
        if (sub.hidden || sub.alpha < 0.05) continue;
        if (sub.bounds.size.width < 1.0 || sub.bounds.size.height < 1.0) continue;
        [outViews addObject:sub];
        collectAllVisibleViews(sub, outViews);
    }
}

static void collectVisibleLeaves(UIView *root, NSMutableArray<UIView *> *outLeaves) {
    if (root.hidden || root.alpha < 0.05) return;
    BOOL hasVisibleChild = NO;
    for (UIView *sub in root.subviews) {
        if (!sub.hidden && sub.alpha >= 0.05 && sub.bounds.size.width >= 1.0 && sub.bounds.size.height >= 1.0) {
            hasVisibleChild = YES;
            break;
        }
    }
    if (!hasVisibleChild || viewIsText(root) || viewIsMedia(root)) {
        if (root.bounds.size.width >= 1.0 && root.bounds.size.height >= 1.0) [outLeaves addObject:root];
        return;
    }
    for (UIView *sub in root.subviews) collectVisibleLeaves(sub, outLeaves);
}

static BOOL isDescendantOrSame(UIView *v, UIView *ancestor) {
    return v && ancestor && (v == ancestor || [v isDescendantOfView:ancestor]);
}

static BOOL isDescendantOfAny(UIView *v, NSArray<UIView *> *ancestors) {
    for (UIView *a in ancestors) {
        if (isDescendantOrSame(v, a)) return YES;
    }
    return NO;
}

static NSMutableArray<UIView *> *filterTopMost(NSArray<UIView *> *views) {
    NSMutableArray<UIView *> *out = [NSMutableArray array];
    for (UIView *v in views) {
        BOOL hasParent = NO;
        for (UIView *o in views) {
            if (o != v && [v isDescendantOfView:o]) { hasParent = YES; break; }
        }
        if (!hasParent && ![out containsObject:v]) [out addObject:v];
    }
    return out;
}

static UIView *highestExclusiveAncestor(UIView *leaf, UIView *stopView, NSArray<UIView *> *forbidden,
                                        UIView *coordView, CGFloat maxW, CGFloat maxH) {
    UIView *best = leaf;
    UIView *cur = leaf.superview;
    while (cur && cur != stopView && cur != coordView) {
        CGRect r = [cur convertRect:cur.bounds toView:coordView];
        if (r.size.width > maxW || r.size.height > maxH) break;
        BOOL conflict = NO;
        for (UIView *f in forbidden) {
            if (f == cur || [f isDescendantOfView:cur] || [cur isDescendantOfView:f]) {
                conflict = YES;
                break;
            }
        }
        if (conflict) break;
        best = cur;
        cur = cur.superview;
    }
    return best;
}

// Disable clipping on ancestors without shifting sheetView/contentView or sibling coordinates.
static void unclipAncestors(UIView *movedView, UIView *stopView, UIView *coverView,
                            NSHashTable<UIView *> *touched) {
    UIView *p = movedView.superview;
    while (p && p != stopView) {
        if (p == coverView) break;
        snapshotOrUpdateView(p, touched);
        p.clipsToBounds = NO;
        p = p.superview;
    }
}

static void recordHeaderDiag(NSString *msg) {
    gLastHeaderDiag = msg;
}

static void updateHeaderSize(UICollectionView *cv, NSIndexPath *ip, CGFloat original, CGFloat extra) {
    if (!cv || !ip) return;
    W00TProfileCVState *state = objc_getAssociatedObject(cv, &kProfileCVStateKey);
    if (original <= 0.0 && ![ip isEqual:state.headerIndexPath]) return;
    if (!state) {
        state = [W00TProfileCVState new];
        objc_setAssociatedObject(cv, &kProfileCVStateKey, state, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    }
    BOOL changed = ![ip isEqual:state.headerIndexPath] ||
                   fabs(state.deltaH - extra) > 1.0 || fabs(state.origHeaderH - original) > 1.0;
    state.headerIndexPath = original > 0.0 ? ip : nil;
    state.origHeaderH = original;
    state.deltaH = extra;
    if (!changed || state.invalidationPending) return;
    state.invalidationPending = YES;
    dispatch_async(dispatch_get_main_queue(), ^{
        state.invalidationPending = NO;
        if (cv.window) [cv.collectionViewLayout invalidateLayout];
    });
}

static BOOL applyCenteredProfileHeader(UIView *hostView, UIViewController *profileVC,
                                       UICollectionViewCell *cell, NSHashTable<UIView *> *touched) {
    CGFloat W = hostView.bounds.size.width;
    if (W < 300.0 || hostView.bounds.size.height < 140.0) return NO;

    UIView *contentView = hostView;
    if (gCKBloksViewClass && [hostView isKindOfClass:gCKBloksViewClass] && gBloksContentViewIvar) {
        id inner = object_getIvar(hostView, gBloksContentViewIvar);
        if ([inner isKindOfClass:UIView.class]) contentView = inner;
    }

    W00THeightPair *hp = objc_getAssociatedObject(hostView, &kOrigHostHKey);
    CGFloat origH = hostView.bounds.size.height;
    if (hp && fabs(origH - hp.appliedH) < 2.0 && hp.origH > 120.0) {
        origH = hp.origH;
    } else {
        hp = [W00THeightPair new];
        hp.origH = origH;
        hp.appliedH = origH;
        objc_setAssociatedObject(hostView, &kOrigHostHKey, hp, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    }
    if (origH > 760.0) {
        recordHeaderDiag([NSString stringWithFormat:@"skip: origH=%.0f too tall", origH]);
        return NO;
    }

    NSMutableArray<UIView *> *allViews = [NSMutableArray array];
    collectAllVisibleViews(contentView, allViews);

    // Prefer the actual photo over a wide wrapper containing both media views.
    UIView *coverView = nil;
    CGRect coverRect = CGRectZero;
    CGFloat coverTopLimit = MAX(40.0, hostView.window.safeAreaInsets.top + 12.0);
    CGFloat coverHeightLimit = MAX(310.0, W * 0.78);
    NSInteger coverRank = 0;
    for (UIView *v in allViews) {
        CGRect r = [v convertRect:v.bounds toView:hostView];
        if (r.origin.y > coverTopLimit || r.size.width < W * 0.85 ||
            r.size.height < 95.0 || r.size.height > coverHeightLimit || viewIsText(v)) continue;
        NSInteger rank = 3;
        if (!viewIsMedia(v)) {
            if (viewHasVisibleTextDescendant(v)) continue;
            rank = viewHasMediaDescendant(v) ? 2 : 1;
        }
        if (rank < coverRank || (rank == coverRank && r.size.height <= coverRect.size.height)) continue;
        coverRank = rank;
        coverView = v;
        coverRect = r;
    }
    if (!coverView) {
        recordHeaderDiag([NSString stringWithFormat:@"noCover in %@ (%.0fx%.0f, %lu views)",
                          NSStringFromClass(hostView.class), W, origH, (unsigned long)allViews.count]);
        return NO;
    }

    // 3. Identify Rounded Surface Card overlapping bottom of Cover Photo.
    UIView *sheetView = nil;
    CGRect sheetRect = CGRectZero;
    CGFloat coverMaxY = CGRectGetMaxY(coverRect);
    for (UIView *v in allViews) {
        if (isDescendantOrSame(v, coverView) || [coverView isDescendantOfView:v]) continue;
        CGRect r = [v convertRect:v.bounds toView:hostView];
        if (r.size.width < W * 0.88) continue;
        if (r.origin.y < MAX(65.0, coverMaxY - 56.0) || r.origin.y > coverMaxY + 30.0) continue;
        if (r.size.height < 32.0) continue;
        if (viewHasRoundedSurface(v) || viewHasOpaqueBackground(v)) {
            if (!sheetView || (viewHasRoundedSurface(v) && !viewHasRoundedSurface(sheetView)) ||
                (viewHasRoundedSurface(v) == viewHasRoundedSurface(sheetView) && r.origin.y < sheetRect.origin.y)) {
                sheetView = v;
                sheetRect = r;
            }
        }
    }
    CGFloat sheetOrigY = sheetView ? sheetRect.origin.y : (coverMaxY - 18.0);

    // The native media-size hook can already have enlarged a left-aligned
    // avatar to 200–204 pt. Use its center to determine alignment.
    UIView *avatarView = nil;
    CGRect avatarRect = CGRectZero;
    CGFloat avatarLimit = MIN(W * 0.70, 224.0);
    for (UIView *v in allViews) {
        if (isDescendantOrSame(v, coverView) || [coverView isDescendantOfView:v]) continue;
        CGRect r = [v convertRect:v.bounds toView:hostView];
        if (r.size.width < 58.0 || r.size.width > avatarLimit ||
            r.size.height < 58.0 || r.size.height > avatarLimit) continue;
        if (fabs(r.size.width - r.size.height) > 22.0) continue;
        if (CGRectGetMidX(r) >= W * 0.42 || r.origin.x < -12.0 || viewIsText(v)) continue;
        if (r.origin.y < coverRect.origin.y + 30.0 || r.origin.y > sheetOrigY + 34.0) continue;
        if (CGRectGetMaxY(r) < sheetOrigY + 4.0) continue;
        if (!viewIsMedia(v) && viewHasVisibleTextDescendant(v)) continue;
        if (!viewHasMediaDescendant(v) && v.layer.cornerRadius < 22.0) continue;
        if (!avatarView || [avatarView isDescendantOfView:v] ||
            (![v isDescendantOfView:avatarView] && r.size.width > avatarRect.size.width)) {
            avatarView = v;
            avatarRect = r;
        }
    }
    if (!avatarView) {
        recordHeaderDiag([NSString stringWithFormat:@"noAvatar cover=(%.0f,%.0f,%.0f,%.0f) sheetY=%.0f host=%@",
                          coverRect.origin.x, coverRect.origin.y, coverRect.size.width, coverRect.size.height,
                          sheetOrigY, NSStringFromClass(hostView.class)]);
        return NO;
    }

    // Collect tightly overlapping sibling rings around avatar and sibling bottom-right camera badges.
    NSMutableArray<UIView *> *rawAvatarSiblings = [NSMutableArray array];
    NSMutableArray<UIView *> *rawAvatarBadges = [NSMutableArray array];
    for (UIView *v in allViews) {
        if (isDescendantOrSame(v, avatarView) || [avatarView isDescendantOfView:v]) continue;
        if (isDescendantOrSame(v, coverView) || v == sheetView || [coverView isDescendantOfView:v]) continue;
        CGRect r = [v convertRect:v.bounds toView:hostView];
        if (fabs(r.size.width - avatarRect.size.width) <= 24.0 &&
            fabs(r.size.height - avatarRect.size.height) <= 24.0 &&
            fabs(CGRectGetMidX(r) - CGRectGetMidX(avatarRect)) <= 14.0 &&
            fabs(CGRectGetMidY(r) - CGRectGetMidY(avatarRect)) <= 14.0 &&
            !viewHasVisibleTextDescendant(v)) {
            [rawAvatarSiblings addObject:v];
            continue;
        }
        if (r.size.width >= 18.0 && r.size.width <= 46.0 &&
            r.size.height >= 18.0 && r.size.height <= 46.0 &&
            r.origin.x >= CGRectGetMidX(avatarRect) - 6.0 &&
            CGRectGetMaxX(r) <= CGRectGetMaxX(avatarRect) + 18.0 &&
            r.origin.y >= CGRectGetMidY(avatarRect) - 6.0 &&
            CGRectGetMaxY(r) <= CGRectGetMaxY(avatarRect) + 18.0 &&
            !viewHasVisibleTextDescendant(v)) {
            [rawAvatarBadges addObject:v];
        }
    }
    NSArray<UIView *> *topAvatarSiblings = filterTopMost(rawAvatarSiblings);
    NSMutableArray<UIView *> *topAvatarBadges = [NSMutableArray array];
    for (UIView *v in filterTopMost(rawAvatarBadges)) {
        if (!isDescendantOfAny(v, topAvatarSiblings)) [topAvatarBadges addObject:v];
    }

    // 5. Cover Camera Button (optional).
    UIView *coverCamView = nil;
    CGRect coverCamRect = CGRectZero;
    for (UIView *v in allViews) {
        if (isDescendantOrSame(v, avatarView) || v == sheetView || [avatarView isDescendantOfView:v]) continue;
        CGRect r = [v convertRect:v.bounds toView:hostView];
        if (r.size.width < 22.0 || r.size.width > 58.0 || r.size.height < 22.0 || r.size.height > 58.0) continue;
        if (r.origin.x < W * 0.76) continue;
        if (r.origin.y < 36.0 || CGRectGetMaxY(r) > sheetOrigY + 22.0) continue;
        if (viewHasVisibleTextDescendant(v)) continue;
        if (!coverCamView || [coverCamView isDescendantOfView:v]) {
            coverCamView = v;
            coverCamRect = r;
        }
    }

    // 6. Note Speech Bubble + tail dots (optional).
    UIView *noteBubbleView = nil;
    CGRect noteBubbleRect = CGRectZero;
    for (UIView *v in allViews) {
        if (isDescendantOrSame(v, coverView) || isDescendantOrSame(v, avatarView) ||
            v == sheetView || [avatarView isDescendantOfView:v] || [coverView isDescendantOfView:v]) continue;
        CGRect r = [v convertRect:v.bounds toView:hostView];
        if (r.size.width < 44.0 || r.size.width > W * 0.72 || r.size.height < 20.0 || r.size.height > 78.0) continue;
        if (CGRectGetMaxY(r) > avatarRect.origin.y + 42.0 || r.origin.y < MAX(-20.0, avatarRect.origin.y - 76.0)) continue;
        if (r.origin.x > W * 0.55) continue;
        if (!viewHasVisibleTextDescendant(v)) continue;
        if (!noteBubbleView || [noteBubbleView isDescendantOfView:v] ||
            (![v isDescendantOfView:noteBubbleView] && r.size.width * r.size.height > noteBubbleRect.size.width * noteBubbleRect.size.height)) {
            noteBubbleView = v;
            noteBubbleRect = r;
        }
    }
    NSMutableArray<UIView *> *noteTailViews = [NSMutableArray array];
    NSMutableArray<NSValue *> *noteTailOrigRects = [NSMutableArray array];
    if (noteBubbleView) {
        for (UIView *v in allViews) {
            if (isDescendantOrSame(v, noteBubbleView) || isDescendantOrSame(v, avatarView) ||
                isDescendantOrSame(v, coverView) || v == sheetView) continue;
            CGRect r = [v convertRect:v.bounds toView:hostView];
            if (r.size.width <= 18.0 && r.size.height <= 18.0 &&
                r.origin.x >= noteBubbleRect.origin.x - 10.0 &&
                CGRectGetMaxX(r) <= CGRectGetMaxX(noteBubbleRect) + 10.0 &&
                r.origin.y >= CGRectGetMaxY(noteBubbleRect) - 10.0 &&
                CGRectGetMaxY(r) <= avatarRect.origin.y + 24.0) {
                [noteTailViews addObject:v];
                [noteTailOrigRects addObject:[NSValue valueWithCGRect:r]];
            }
        }
    }

    // 7. Far-Right Account Switcher Chevron (optional).
    UIView *chevronView = nil;
    CGRect chevronRect = CGRectZero;
    for (UIView *v in allViews) {
        if (isDescendantOrSame(v, coverView) || isDescendantOrSame(v, avatarView) ||
            isDescendantOrSame(v, coverCamView) || v == sheetView || [avatarView isDescendantOfView:v]) continue;
        CGRect r = [v convertRect:v.bounds toView:hostView];
        if (r.size.width < 16.0 || r.size.width > 64.0 || r.size.height < 16.0 || r.size.height > 64.0) continue;
        if (r.origin.x < W * 0.78) continue;
        if (r.origin.y < sheetOrigY - 12.0 || CGRectGetMaxY(r) > CGRectGetMaxY(avatarRect) + 28.0) continue;
        if (viewHasVisibleTextDescendant(v)) continue;
        if (!chevronView || [chevronView isDescendantOfView:v] ||
            (![v isDescendantOfView:chevronView] && r.size.width * r.size.height > chevronRect.size.width * chevronRect.size.height)) {
            chevronView = v;
            chevronRect = r;
        }
    }

    NSMutableArray<UIView *> *specialViews = [NSMutableArray array];
    if (coverView) [specialViews addObject:coverView];
    if (avatarView) [specialViews addObject:avatarView];
    [specialViews addObjectsFromArray:topAvatarSiblings];
    [specialViews addObjectsFromArray:topAvatarBadges];
    if (coverCamView) [specialViews addObject:coverCamView];
    if (noteBubbleView) [specialViews addObject:noteBubbleView];
    [specialViews addObjectsFromArray:noteTailViews];
    if (chevronView) [specialViews addObject:chevronView];

    // 8. Collect remaining visible leaves -> Right-of-Avatar band (Name/Stats) & Below-Avatar band (Bio/Location).
    NSMutableArray<UIView *> *allLeaves = [NSMutableArray array];
    collectVisibleLeaves(contentView, allLeaves);

    NSMutableArray<UIView *> *rightBandLeaves = [NSMutableArray array];
    NSMutableArray<UIView *> *belowBandLeaves = [NSMutableArray array];
    // Facebook can enlarge the image before updating the adjacent text column.
    CGFloat textColumnStart = MIN(CGRectGetMaxX(avatarRect) - 18.0, CGRectGetMinX(avatarRect) + 108.0);
    CGFloat avatarBottomY = CGRectGetMaxY(avatarRect);

    for (UIView *leaf in allLeaves) {
        // The sheet often owns the name, statistics and bio.
        if (leaf == sheetView || isDescendantOfAny(leaf, specialViews)) continue;
        CGRect r = [leaf convertRect:leaf.bounds toView:hostView];
        if (r.size.width < 2.0 || r.size.height < 2.0) continue;
        if (r.size.width >= W * 0.90 && !viewIsText(leaf)) continue;
        if (r.origin.x >= textColumnStart &&
            r.origin.y >= sheetOrigY - 12.0 &&
            r.origin.y <= avatarBottomY + 18.0) {
            [rightBandLeaves addObject:leaf];
        } else if (r.origin.y >= avatarBottomY - 6.0) {
            [belowBandLeaves addObject:leaf];
        }
    }

    NSArray<NSArray<UIView *> *> *(^groupIntoLines)(NSArray<UIView *> *) = ^NSArray *(NSArray<UIView *> *leaves) {
        NSArray<UIView *> *sorted = [leaves sortedArrayUsingComparator:^NSComparisonResult(UIView *a, UIView *b) {
            CGRect ra = [a convertRect:a.bounds toView:hostView];
            CGRect rb = [b convertRect:b.bounds toView:hostView];
            CGFloat ay = CGRectGetMidY(ra), by = CGRectGetMidY(rb);
            if (ay < by) return NSOrderedAscending;
            if (ay > by) return NSOrderedDescending;
            return NSOrderedSame;
        }];
        NSMutableArray<NSMutableArray<UIView *> *> *lines = [NSMutableArray array];
        for (UIView *leaf in sorted) {
            CGRect rl = [leaf convertRect:leaf.bounds toView:hostView];
            NSMutableArray<UIView *> *matched = nil;
            for (NSMutableArray<UIView *> *line in lines) {
                CGRect r0 = [line.firstObject convertRect:line.firstObject.bounds toView:hostView];
                if (fabs(CGRectGetMidY(rl) - CGRectGetMidY(r0)) <= 14.0) {
                    matched = line;
                    break;
                }
            }
            if (!matched) {
                matched = [NSMutableArray array];
                [lines addObject:matched];
            }
            [matched addObject:leaf];
        }
        return lines;
    };

    NSArray<NSArray<UIView *> *> *rightLines = groupIntoLines(rightBandLeaves);
    NSArray<NSArray<UIView *> *> *belowLines = groupIntoLines(belowBandLeaves);

    // 9. Compute Target 2026 First Impression Geometry (pre-mutation hostView coordinates).
    CGFloat targetCoverH = MAX(coverRect.size.height, round(MIN(310.0, MAX(235.0, W / 1.50))));
    CGFloat coverDeltaY = MAX(0.0, targetCoverH - coverRect.size.height);
    CGFloat sheetOverlap = MAX(18.0, MIN(26.0, coverMaxY - sheetOrigY));
    CGFloat newSheetY = coverRect.origin.y + targetCoverH - sheetOverlap;

    CGFloat targetAvatarSize = round(MIN(176.0, MAX(152.0, W * 0.43)));
    CGFloat origAvatarSize = MAX(avatarRect.size.width, avatarRect.size.height);
    CGFloat avatarScale = targetAvatarSize / MAX(1.0, origAvatarSize);
    CGFloat newAvatarTop = newSheetY - round(targetAvatarSize * 0.55);
    CGFloat newAvatarCenterY = newAvatarTop + targetAvatarSize * 0.5;
    CGFloat newAvatarBottom = newAvatarTop + targetAvatarSize;

    CGFloat cursorY = newAvatarBottom + 12.0;
    CGFloat lastOrigBottom = avatarBottomY;
    CGFloat line0CenterY = newAvatarBottom + 26.0;

    NSMutableArray<UIView *> *plannedViews = [NSMutableArray array];
    NSMutableArray<NSValue *> *plannedTargetCenters = [NSMutableArray array];

    NSMutableArray<UIView *> *allForbiddenForRight = [specialViews mutableCopy];
    [allForbiddenForRight addObjectsFromArray:belowBandLeaves];

    for (NSUInteger i = 0; i < rightLines.count; i++) {
        NSArray<UIView *> *line = rightLines[i];
        CGRect u = CGRectNull;
        CGFloat tightMinX = CGFLOAT_MAX, tightMaxX = -CGFLOAT_MAX;
        for (UIView *lv in line) {
            CGRect r = [lv convertRect:lv.bounds toView:hostView];
            u = CGRectIsNull(u) ? r : CGRectUnion(u, r);
            CGFloat tw = tightContentWidth(lv, W - 40.0);
            tightMinX = MIN(tightMinX, r.origin.x);
            tightMaxX = MAX(tightMaxX, r.origin.x + tw);
        }
        CGFloat tightMidX = (tightMinX < tightMaxX) ? ((tightMinX + tightMaxX) * 0.5) : CGRectGetMidX(u);
        CGFloat dx = round((W * 0.5) - tightMidX);
        CGFloat dy = round(cursorY - u.origin.y);
        if (i == 0) line0CenterY = cursorY + u.size.height * 0.5;

        NSMutableArray<UIView *> *forbidden = [allForbiddenForRight mutableCopy];
        for (NSUInteger j = 0; j < rightLines.count; j++) {
            if (j != i) [forbidden addObjectsFromArray:rightLines[j]];
        }
        NSMutableArray<UIView *> *rawUnits = [NSMutableArray array];
        for (UIView *lv in line) {
            UIView *stop = isDescendantOrSame(lv, sheetView) ? sheetView : contentView;
            UIView *unit = highestExclusiveAncestor(lv, stop, forbidden, hostView, W * 0.92, u.size.height + 16.0);
            [rawUnits addObject:unit];
        }
        for (UIView *unit in filterTopMost(rawUnits)) {
            CGRect ur = [unit convertRect:unit.bounds toView:hostView];
            [plannedViews addObject:unit];
            [plannedTargetCenters addObject:[NSValue valueWithCGPoint:CGPointMake(CGRectGetMidX(ur) + dx, CGRectGetMidY(ur) + dy)]];
        }
        cursorY += u.size.height + (i == 0 ? 5.0 : 8.0);
        lastOrigBottom = MAX(lastOrigBottom, CGRectGetMaxY(u));
    }

    NSMutableArray<UIView *> *allForbiddenForBelow = [specialViews mutableCopy];
    [allForbiddenForBelow addObjectsFromArray:rightBandLeaves];
    CGFloat prevBelowOrigMaxY = lastOrigBottom;

    for (NSUInteger i = 0; i < belowLines.count; i++) {
        NSArray<UIView *> *line = belowLines[i];
        CGRect u = CGRectNull;
        CGFloat tightMinX = CGFLOAT_MAX, tightMaxX = -CGFLOAT_MAX;
        NSInteger circularAvatarCount = 0;
        BOOL hasPillButton = NO;
        for (UIView *lv in line) {
            CGRect r = [lv convertRect:lv.bounds toView:hostView];
            u = CGRectIsNull(u) ? r : CGRectUnion(u, r);
            CGFloat tw = tightContentWidth(lv, W - 32.0);
            tightMinX = MIN(tightMinX, r.origin.x);
            tightMaxX = MAX(tightMaxX, r.origin.x + tw);
            if (viewIsMedia(lv) && r.size.width >= 20.0 && r.size.width <= 44.0 &&
                fabs(r.size.width - r.size.height) <= 4.0 && lv.layer.cornerRadius >= 9.0) {
                circularAvatarCount++;
            }
            if (r.size.width >= 80.0 && r.size.height >= 30.0 && viewHasOpaqueBackground(lv)) {
                hasPillButton = YES;
            }
        }
        CGFloat gap = (i == 0) ? 8.0 : MAX(6.0, MIN(16.0, u.origin.y - prevBelowOrigMaxY));
        if (i > 0) cursorY += gap;

        BOOL shouldCenter = (!hasPillButton && circularAvatarCount < 2 &&
                             u.size.height <= 44.0 &&
                             (tightMaxX - tightMinX) < W * 0.86 &&
                             tightMinX < 36.0);
        CGFloat dx = shouldCenter ? round((W * 0.5) - ((tightMinX + tightMaxX) * 0.5)) : 0.0;
        CGFloat dy = round(cursorY - u.origin.y);

        NSMutableArray<UIView *> *forbidden = [allForbiddenForBelow mutableCopy];
        for (NSUInteger j = 0; j < belowLines.count; j++) {
            if (j != i) [forbidden addObjectsFromArray:belowLines[j]];
        }
        NSMutableArray<UIView *> *rawUnits = [NSMutableArray array];
        for (UIView *lv in line) {
            UIView *stop = isDescendantOrSame(lv, sheetView) ? sheetView : contentView;
            UIView *unit = highestExclusiveAncestor(lv, stop, forbidden, hostView, W * 0.96, u.size.height + 16.0);
            [rawUnits addObject:unit];
        }
        for (UIView *unit in filterTopMost(rawUnits)) {
            CGRect ur = [unit convertRect:unit.bounds toView:hostView];
            [plannedViews addObject:unit];
            [plannedTargetCenters addObject:[NSValue valueWithCGPoint:CGPointMake(CGRectGetMidX(ur) + dx, CGRectGetMidY(ur) + dy)]];
        }
        cursorY += u.size.height;
        prevBelowOrigMaxY = CGRectGetMaxY(u);
        lastOrigBottom = MAX(lastOrigBottom, prevBelowOrigMaxY);
    }

    CGFloat origBottomPad = MAX(10.0, MIN(24.0, origH - lastOrigBottom));
    CGFloat newTotalH = ceil(MAX(origH, cursorY + origBottomPad));
    CGFloat deltaH = MAX(0.0, newTotalH - origH);

    // Pre-collect coverTargets before mutating frames.
    NSMutableArray<UIView *> *coverTargets = [NSMutableArray arrayWithObject:coverView];
    if (coverDeltaY > 0.5) {
        for (UIView *v in allViews) {
            if (v == coverView || isDescendantOrSame(v, sheetView) || isDescendantOrSame(v, avatarView)) continue;
            CGRect r = [v convertRect:v.bounds toView:hostView];
            if (r.origin.y <= coverTopLimit && r.size.width >= W * 0.88 &&
                fabs(r.size.height - coverRect.size.height) <= 24.0 &&
                !viewHasVisibleTextDescendant(v) && ![avatarView isDescendantOfView:v]) {
                [coverTargets addObject:v];
            }
        }
    }

    // 10. Expand hostView, contentView, and cell wrapper height to newTotalH.
    hp.origH = origH;
    hp.appliedH = newTotalH;
    if (deltaH > 0.5) {
        UIView *cur = hostView;
        while (cur && cur != profileVC.view) {
            if (cur.bounds.size.width >= W - 2.0 && cur.bounds.size.height < newTotalH - 0.5) {
                CGRect cf = cur.frame;
                cf.size.height = newTotalH;
                cur.frame = cf;
            }
            cur.clipsToBounds = NO;
            if (!cell || cur == cell.contentView) break;
            cur = cur.superview;
        }
        if (contentView && contentView != hostView) {
            CGRect cf = contentView.frame;
            if (cf.size.height < newTotalH - 0.5) {
                cf.size.height = newTotalH;
                applyFrameSaved(contentView, cf, touched);
            }
            contentView.clipsToBounds = NO;
        }
    }

    // 11. Grow Cover Photo + inner media/scrim layers to targetCoverH with aspect-fill.
    snapshotOrUpdateView(coverView, touched);
    if (coverDeltaY > 0.5) {
        for (UIView *cvTarget in coverTargets) {
            CGRect f = cvTarget.frame;
            f.size.height = targetCoverH;
            applyFrameSaved(cvTarget, f, touched);
            cvTarget.clipsToBounds = YES;
            if (viewIsMedia(cvTarget)) {
                cvTarget.contentMode = UIViewContentModeScaleAspectFill;
                cvTarget.layer.contentsGravity = kCAGravityResizeAspectFill;
            }
            for (CALayer *subL in cvTarget.layer.sublayers) {
                if ([subL.delegate isKindOfClass:UIView.class]) continue;
                if (fabs(subL.frame.size.height - coverRect.size.height) <= 24.0) {
                    CGRect lf = subL.frame;
                    lf.size.height = targetCoverH;
                    subL.frame = lf;
                }
            }
        }
    }
    coverView.layer.zPosition = 0.0;

    // 12. Move Rounded Surface Card down to newSheetY and stretch to newTotalH.
    if (sheetView) {
        CGPoint originInSuper = [hostView convertPoint:CGPointMake(sheetRect.origin.x, newSheetY) toView:sheetView.superview];
        CGFloat newSheetH = MAX(sheetRect.size.height, newTotalH - newSheetY);
        CGRect newSheetFrame = CGRectMake(originInSuper.x, originInSuper.y, sheetView.frame.size.width, newSheetH);
        applyFrameSaved(sheetView, newSheetFrame, touched);
        sheetView.clipsToBounds = NO;
        sheetView.layer.zPosition = 1.0;
        if (gFlexViewClass && [sheetView isKindOfClass:gFlexViewClass] && gFlexBackgroundLayerIvar) {
            CALayer *bg = object_getIvar(sheetView, gFlexBackgroundLayerIvar);
            if (bg) {
                CGRect bf = bg.frame;
                bf.size.height = newSheetH;
                bg.frame = bf;
            }
        }
        for (CALayer *subL in sheetView.layer.sublayers) {
            if ([subL.delegate isKindOfClass:UIView.class]) continue;
            if (subL.frame.size.width >= W * 0.88 &&
                fabs(subL.frame.size.height - sheetRect.size.height) <= 12.0) {
                CGRect lf = subL.frame;
                lf.size.height = newSheetH;
                subL.frame = lf;
            }
        }
    }

    NSMutableArray<UIView *> *movedViews = [NSMutableArray array];

    // 13. Cover Camera Button.
    if (coverCamView) {
        CGFloat camCenterY = newSheetY - coverCamRect.size.height * 0.5 - 12.0;
        CGPoint camTarget = [hostView convertPoint:CGPointMake(CGRectGetMidX(coverCamRect), camCenterY) toView:coverCamView.superview];
        CGRect f = coverCamView.frame;
        f.origin.x = round(camTarget.x - f.size.width * 0.5);
        f.origin.y = round(camTarget.y - f.size.height * 0.5);
        applyFrameSaved(coverCamView, f, touched);
        coverCamView.layer.zPosition = 5.0;
        [movedViews addObject:coverCamView];
    }

    // 14. Scale & Center Avatar (+ rings + camera badge).
    CGPoint avatarCenterInHost = CGPointMake(W * 0.5, newAvatarCenterY);
    CGAffineTransform avTransform = CGAffineTransformMakeScale(avatarScale, avatarScale);
    CGPoint avCenterInSuper = [hostView convertPoint:avatarCenterInHost toView:avatarView.superview];
    applyTransformCenterSaved(avatarView, avTransform, avCenterInSuper, touched);
    avatarView.layer.zPosition = 10.0;
    [movedViews addObject:avatarView];

    NSMutableArray<UIView *> *innerViews = [NSMutableArray array];
    collectAllVisibleViews(avatarView, innerViews);
    for (UIView *iv in innerViews) {
        CGRect lr = [iv convertRect:iv.bounds toView:avatarView];
        if (lr.size.width >= 16.0 && lr.size.width <= 38.0 &&
            lr.size.height >= 16.0 && lr.size.height <= 38.0 &&
            lr.origin.x >= avatarView.bounds.size.width * 0.50 &&
            lr.origin.y >= avatarView.bounds.size.height * 0.50 &&
            !viewHasVisibleTextDescendant(iv)) {
            BOOL hasBadgeParent = NO;
            for (UIView *o in innerViews) {
                if (o != iv && [iv isDescendantOfView:o] && o.bounds.size.width <= 42.0 && o.bounds.size.height <= 42.0) {
                    hasBadgeParent = YES;
                    break;
                }
            }
            if (!hasBadgeParent) {
                CGFloat counterScale = 1.0 / pow(avatarScale, 0.55);
                applyTransformCenterSaved(iv, CGAffineTransformMakeScale(counterScale, counterScale), iv.center, touched);
            }
        }
    }
    for (UIView *sib in topAvatarSiblings) {
        CGPoint sc = [hostView convertPoint:avatarCenterInHost toView:sib.superview];
        applyTransformCenterSaved(sib, avTransform, sc, touched);
        sib.layer.zPosition = 10.0;
        [movedViews addObject:sib];
    }
    for (UIView *badge in topAvatarBadges) {
        CGPoint badgeHost = CGPointMake(W * 0.5 + targetAvatarSize * 0.34, newAvatarCenterY + targetAvatarSize * 0.34);
        CGPoint bc = [hostView convertPoint:badgeHost toView:badge.superview];
        applyTransformCenterSaved(badge, CGAffineTransformMakeScale(1.12, 1.12), bc, touched);
        badge.layer.zPosition = 12.0;
        [movedViews addObject:badge];
    }

    // 15. Center Note Speech Bubble (+ tail dots).
    if (noteBubbleView) {
        CGFloat safeTop = hostView.window.safeAreaInsets.top;
        CGFloat minNoteTop = safeTop + 44.0;
        CGFloat desiredNoteTop = MAX(minNoteTop, newAvatarTop - noteBubbleRect.size.height + 16.0);
        CGFloat noteDX = (W * 0.5) - CGRectGetMidX(noteBubbleRect);
        CGFloat noteDY = desiredNoteTop - noteBubbleRect.origin.y;
        CGPoint noteTarget = [hostView convertPoint:CGPointMake(W * 0.5, desiredNoteTop + noteBubbleRect.size.height * 0.5)
                                             toView:noteBubbleView.superview];
        CGRect nf = noteBubbleView.frame;
        nf.origin.x = round(noteTarget.x - nf.size.width * 0.5);
        nf.origin.y = round(noteTarget.y - nf.size.height * 0.5);
        applyFrameSaved(noteBubbleView, nf, touched);
        noteBubbleView.layer.zPosition = 15.0;
        [movedViews addObject:noteBubbleView];

        for (NSUInteger i = 0; i < noteTailViews.count; i++) {
            UIView *dot = noteTailViews[i];
            CGRect dr = noteTailOrigRects[i].CGRectValue;
            CGPoint dt = [hostView convertPoint:CGPointMake(CGRectGetMidX(dr) + noteDX, CGRectGetMidY(dr) + noteDY)
                                         toView:dot.superview];
            CGRect df = dot.frame;
            df.origin.x = round(dt.x - df.size.width * 0.5);
            df.origin.y = round(dt.y - df.size.height * 0.5);
            applyFrameSaved(dot, df, touched);
            dot.layer.zPosition = 15.0;
            [movedViews addObject:dot];
        }
    }

    // 16. Apply precomputed target centers for Name, Stats, and Below-Avatar lines.
    for (NSUInteger i = 0; i < plannedViews.count; i++) {
        UIView *unit = plannedViews[i];
        CGPoint targetHost = plannedTargetCenters[i].CGPointValue;
        CGPoint targetSuper = [hostView convertPoint:targetHost toView:unit.superview];
        CGRect f = unit.frame;
        f.origin.x = round(targetSuper.x - f.size.width * 0.5);
        f.origin.y = round(targetSuper.y - f.size.height * 0.5);
        applyFrameSaved(unit, f, touched);
        unit.layer.zPosition = 8.0;
        [movedViews addObject:unit];
    }

    // 17. Far-Right Account Switcher Chevron aligned with Name (Line 0).
    if (chevronView) {
        CGFloat chCenterX = W - 16.0 - chevronRect.size.width * 0.5;
        CGPoint chSuper = [hostView convertPoint:CGPointMake(chCenterX, line0CenterY) toView:chevronView.superview];
        CGRect f = chevronView.frame;
        f.origin.x = round(chSuper.x - f.size.width * 0.5);
        f.origin.y = round(chSuper.y - f.size.height * 0.5);
        applyFrameSaved(chevronView, f, touched);
        chevronView.layer.zPosition = 9.0;
        [movedViews addObject:chevronView];
    }

    // 18. Unclip ancestors WITHOUT shifting sheetView or sibling coordinates.
    for (UIView *mv in movedViews) {
        unclipAncestors(mv, contentView, coverView, touched);
    }

    if (gProfileHeaderHeightConstraintIvar && deltaH > 0.5 &&
        (!cell || isDescendantOrSame(cell, profileHeaderSurface(profileVC)))) {
        id hc = object_getIvar(profileVC, gProfileHeaderHeightConstraintIvar);
        if ([hc isKindOfClass:NSLayoutConstraint.class]) {
            NSLayoutConstraint *c = (NSLayoutConstraint *)hc;
            if (c.constant > 120.0 && c.constant < newTotalH - 1.0) {
                c.constant = newTotalH;
            }
        }
    }

    recordHeaderDiag([NSString stringWithFormat:@"OK host=%@ cover=%.0f->%.0f av=%.0f->%.0f right=%lu below=%lu origH=%.0f dH=%.0f",
                      NSStringFromClass(hostView.class), coverRect.size.height, targetCoverH,
                      avatarRect.size.width, targetAvatarSize,
                      (unsigned long)rightLines.count, (unsigned long)belowLines.count, origH, deltaH]);
    return YES;
}

static void centerBioCellIfEligible(UICollectionViewCell *cell, CGFloat W) {
    if (!cell || cell.hidden || W < 300.0) return;
    CGFloat H = cell.bounds.size.height;
    if (H < 16.0 || H > 66.0) return;

    UIView *content = cell.contentView;
    NSMutableArray<UIView *> *all = [NSMutableArray array];
    collectAllVisibleViews(content, all);

    NSInteger smallCircularCount = 0;
    for (UIView *v in all) {
        if ([v isKindOfClass:UIScrollView.class]) return;
        CGRect r = [v convertRect:v.bounds toView:content];
        if (r.size.width >= 76.0 && r.size.height >= 30.0 && viewHasOpaqueBackground(v)) return;
        if (viewIsMedia(v) && r.size.width >= 20.0 && r.size.width <= 44.0 &&
            fabs(r.size.width - r.size.height) <= 4.0 &&
            (v.layer.cornerRadius >= 9.0 || v.superview.layer.cornerRadius >= 9.0)) {
            smallCircularCount++;
            if (smallCircularCount >= 2) return;
        }
    }

    UIView *root = content.subviews.firstObject;
    if (!root) return;
    W00TViewSnap *snap = objc_getAssociatedObject(root, &kBioSnapKey);
    if (snap && rectNear(root.frame, snap.appliedFrame)) {
        root.frame = snap.origFrame;
    } else if (snap) {
        objc_setAssociatedObject(root, &kBioSnapKey, nil, OBJC_ASSOCIATION_ASSIGN);
        snap = nil;
    }

    NSMutableArray<UIView *> *leaves = [NSMutableArray array];
    collectVisibleLeaves(content, leaves);
    CGFloat tightMinX = CGFLOAT_MAX, tightMaxX = -CGFLOAT_MAX;
    BOOL hasText = NO;
    for (UIView *lv in leaves) {
        CGRect r = [lv convertRect:lv.bounds toView:content];
        if (r.size.width < 2.0 || r.size.height < 2.0) continue;
        if (r.size.width >= W * 0.90 && !viewIsText(lv)) continue;
        if (viewIsText(lv)) hasText = YES;
        CGFloat tw = tightContentWidth(lv, W - 32.0);
        tightMinX = MIN(tightMinX, r.origin.x);
        tightMaxX = MAX(tightMaxX, r.origin.x + tw);
    }
    if (!hasText || tightMinX >= tightMaxX) return;
    CGFloat contentW = tightMaxX - tightMinX;
    if (contentW >= W * 0.86 || tightMinX >= 36.0) return;

    CGFloat dx = round((W * 0.5) - ((tightMinX + tightMaxX) * 0.5));
    if (fabs(dx) < 4.0) return;
    if (!snap) {
        snap = [W00TViewSnap new];
        snap.origFrame = root.frame;
        objc_setAssociatedObject(root, &kBioSnapKey, snap, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    }
    CGRect nf = snap.origFrame;
    nf.origin.x += dx;
    root.frame = nf;
    snap.appliedFrame = nf;
}

static UIView *findHeaderBloks(UIView *root) {
    if (!gCKBloksViewClass || root.hidden || root.alpha < 0.05) return nil;
    if ([root isKindOfClass:gCKBloksViewClass] &&
        root.bounds.size.width >= 300.0 && root.bounds.size.height >= 140.0) return root;
    for (UIView *sub in root.subviews) {
        UIView *found = findHeaderBloks(sub);
        if (found) return found;
    }
    return nil;
}

static BOOL layoutHeader(UIView *root, UIViewController *profileVC,
                         UICollectionView *cv, UICollectionViewCell *cell) {
    if (!root.window || root.hidden || !profileVC) return NO;
    NSIndexPath *ip = cell ? [cv indexPathForCell:cell] : nil;
    if (cell && (!ip || cell.frame.origin.y > 200.0)) return NO;
    if (!cell && [root convertRect:root.bounds toView:profileVC.view].origin.y > 200.0) return NO;

    // Both lifecycle callbacks share a single set of original frames per header.
    restoreTouchedViews(root);
    if (root.bounds.size.width < 300.0 || root.bounds.size.height < 140.0) {
        updateHeaderSize(cv, ip, 0, 0);
        return NO;
    }
    NSHashTable<UIView *> *touched = objc_getAssociatedObject(root, &kTouchedViewsKey);
    if (!touched) {
        touched = [NSHashTable weakObjectsHashTable];
        objc_setAssociatedObject(root, &kTouchedViewsKey, touched, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    }

    // Use the complete cell for sibling components. An inset Bloks header
    // can have its own coordinate system inside a larger wrapper.
    UIView *host = root;
    CGFloat rowHeight = root.bounds.size.height;
    if (!applyCenteredProfileHeader(host, profileVC, cell, touched)) {
        host = findHeaderBloks(root);
        if (!host || host == root || [host convertRect:host.bounds toView:root].origin.y > 200.0 ||
            !applyCenteredProfileHeader(host, profileVC, cell, touched)) {
            updateHeaderSize(cv, ip, 0, 0);
            return NO;
        }
    }
    if (ip) {
        W00THeightPair *hp = objc_getAssociatedObject(host, &kOrigHostHKey);
        W00TProfileCVState *state = objc_getAssociatedObject(cv, &kProfileCVStateKey);
        if (host == root) {
            rowHeight = hp.origH;
        } else if ([ip isEqual:state.headerIndexPath] && fabs(rowHeight - state.origHeaderH - state.deltaH) < 2.0) {
            rowHeight = state.origHeaderH;
        }
        updateHeaderSize(cv, ip, rowHeight, hp.appliedH - hp.origH);
    }
    return YES;
}

// --- Hooked UICollectionViewDelegateFlowLayout sizeForItemAtIndexPath: ---
typedef CGSize (*SizeForItemIMP)(id, SEL, UICollectionView *, UICollectionViewLayout *, NSIndexPath *);
static SizeForItemIMP origSizeFlowDelegate;
static SizeForItemIMP origSizeDataSource;
static SizeForItemIMP origSizeCKDataSource;

static inline CGSize adjustProfileCellSize(UICollectionView *cv, NSIndexPath *indexPath, CGSize base) {
    if (!cv || !indexPath || base.height <= 0.0) return base;
    W00TProfileCVState *st = objc_getAssociatedObject(cv, &kProfileCVStateKey);
    if (st && st.deltaH > 0.5 && [indexPath isEqual:st.headerIndexPath]) {
        // A flow delegate may return the result of either hooked data source.
        base.height = MAX(base.height, st.origHeaderH + st.deltaH);
    }
    return base;
}

static CGSize hookSizeFlowDelegate(id self, SEL cmd, UICollectionView *cv, UICollectionViewLayout *layout, NSIndexPath *ip) {
    return adjustProfileCellSize(cv, ip, origSizeFlowDelegate(self, cmd, cv, layout, ip));
}
static CGSize hookSizeDataSource(id self, SEL cmd, UICollectionView *cv, UICollectionViewLayout *layout, NSIndexPath *ip) {
    return adjustProfileCellSize(cv, ip, origSizeDataSource(self, cmd, cv, layout, ip));
}
static CGSize hookSizeCKDataSource(id self, SEL cmd, UICollectionView *cv, UICollectionViewLayout *layout, NSIndexPath *ip) {
    return adjustProfileCellSize(cv, ip, origSizeCKDataSource(self, cmd, cv, layout, ip));
}

// --- Lifecycle Hooks ---
static void (*origCKBloksLayoutSubviews)(UIView *, SEL);
static void (*origCKBloksDidMoveToWindow)(UIView *, SEL);
static void (*origProfileVCViewDidLayoutSubviews)(UIViewController *, SEL);
static void (*origProfileVCViewDidAppear)(UIViewController *, SEL, BOOL);

static void findMainCV(UIView *root, UICollectionView **outCV) {
    if (*outCV || root.hidden) return;
    if ([root isKindOfClass:UICollectionView.class] && root.bounds.size.width >= 300.0 && root.bounds.size.height >= 200.0) {
        *outCV = (UICollectionView *)root;
        return;
    }
    for (UIView *sub in root.subviews) {
        findMainCV(sub, outCV);
        if (*outCV) return;
    }
}

static BOOL sweepProfileCollectionViews(UIViewController *profileVC, UIView *root) {
    if (root.hidden || !root.window) return NO;
    if (![root isKindOfClass:UICollectionView.class]) {
        for (UIView *sub in root.subviews) {
            if (sweepProfileCollectionViews(profileVC, sub)) return YES;
        }
        return NO;
    }
    UICollectionView *cv = (UICollectionView *)root;
    CGFloat W = cv.bounds.size.width;
    if (W < 300.0 || cv.bounds.size.height < 200.0) return NO;
    NSArray<UICollectionViewCell *> *cells = [cv.visibleCells sortedArrayUsingComparator:^NSComparisonResult(UICollectionViewCell *a, UICollectionViewCell *b) {
        return [@(a.frame.origin.y) compare:@(b.frame.origin.y)];
    }];
    for (UICollectionViewCell *cell in cells) {
        if (cell.frame.origin.y > 200.0) break;
        if (layoutHeader(cell.contentView, profileVC, cv, cell)) break;
    }
    W00TProfileCVState *st = objc_getAssociatedObject(cv, &kProfileCVStateKey);
    if (!st.headerIndexPath) return NO;
    for (UICollectionViewCell *cell in cells) {
        NSIndexPath *ip = [cv indexPathForCell:cell];
        if (!ip || ip.section != st.headerIndexPath.section) continue;
        if (ip.item > st.headerIndexPath.item && ip.item <= st.headerIndexPath.item + 3) {
            centerBioCellIfEligible(cell, W);
        }
    }
    return YES;
}

static void layoutProfile(UIViewController *profileVC) {
    UIView *root = profileVC.viewIfLoaded;
    if (!root.window) return;
    UIView *header = profileHeaderSurface(profileVC);
    if (header) {
        UICollectionView *headerCollection = nil;
        findMainCV(header, &headerCollection);
        if (headerCollection) {
            if (sweepProfileCollectionViews(profileVC, headerCollection)) return;
        } else if (layoutHeader(header, profileVC, nil, nil)) {
            return;
        }
    }
    sweepProfileCollectionViews(profileVC, root);
}

static void layoutProfileBloks(UIView *bloks) {
    if (!bloks.window || bloks.hidden || bloks.bounds.size.width < 300.0 || bloks.bounds.size.height < 58.0) return;
    UIViewController *profileVC = enclosingProfileVC(bloks);
    if (!profileVC) return;
    UICollectionView *cv = nil;
    UICollectionViewCell *cell = enclosingCell(bloks, &cv);
    if (cell && isDescendantOrSame(cv, profileVC.viewIfLoaded)) {
        layoutHeader(cell.contentView, profileVC, cv, cell);
        return;
    }
    UIView *header = profileHeaderSurface(profileVC);
    UIView *host = !cv && isDescendantOrSame(bloks, header) ? header : bloks;
    layoutHeader(host, profileVC, nil, nil);
}

static void hookCKBloksLayoutSubviews(UIView *self, SEL cmd) {
    origCKBloksLayoutSubviews(self, cmd);
    atomic_fetch_add_explicit(&gHitsBloksLayout, 1, memory_order_relaxed);
    layoutProfileBloks(self);
}

static void hookCKBloksDidMoveToWindow(UIView *self, SEL cmd) {
    origCKBloksDidMoveToWindow(self, cmd);
    if (self.window) {
        dispatch_async(dispatch_get_main_queue(), ^{
            layoutProfileBloks(self);
        });
    }
}

static void hookProfileVCViewDidLayoutSubviews(UIViewController *self, SEL cmd) {
    origProfileVCViewDidLayoutSubviews(self, cmd);
    atomic_fetch_add_explicit(&gHitsProfileLayout, 1, memory_order_relaxed);
    layoutProfile(self);
}

// --- Profile diagnostics ---
@interface W00TDiagHandler : NSObject
@property (nonatomic, weak) UIViewController *profileVC;
- (void)handleLongPress:(UILongPressGestureRecognizer *)gr;
@end

static void dumpSubtree(UIView *v, UIView *coord, int depth, int *remaining, NSMutableString *out) {
    if (*remaining <= 0 || depth > 8 || v.hidden || v.alpha < 0.05) return;
    CGRect r = [v convertRect:v.bounds toView:coord];
    if (r.size.width < 1.0 || r.size.height < 1.0) return;
    (*remaining)--;
    NSMutableString *flags = [NSMutableString string];
    if (viewIsText(v)) [flags appendString:@"T"];
    if (viewIsMedia(v)) [flags appendString:@"M"];
    if (viewHasRoundedSurface(v)) [flags appendString:@"R"];
    if (viewHasOpaqueBackground(v)) [flags appendString:@"O"];
    [out appendFormat:@"%*s%@ (%.0f,%.0f,%.0f,%.0f) %@\n",
     depth * 2, "", NSStringFromClass(v.class), r.origin.x, r.origin.y, r.size.width, r.size.height, flags];
    for (UIView *sub in v.subviews) dumpSubtree(sub, coord, depth + 1, remaining, out);
}

@implementation W00TDiagHandler
- (void)handleLongPress:(UILongPressGestureRecognizer *)gr {
    if (gr.state != UIGestureRecognizerStateBegan) return;
    UIViewController *vc = self.profileVC;
    if (!vc || !vc.view) return;
    BOOL (*lgFn)(void) = (BOOL (*)(void))dlsym(RTLD_DEFAULT, "METAIsLiquidGlassEnabled");
    BOOL lgVal = lgFn ? lgFn() : NO;
    NSMutableString *s = [NSMutableString string];
    [s appendFormat:@"W00TLayout v4 | Facebook %@ | iOS %@\n",
     [NSBundle.mainBundle objectForInfoDictionaryKey:@"CFBundleShortVersionString"], UIDevice.currentDevice.systemVersion];
    [s appendFormat:@"hooks: mc=%d med=%d bL=%d bW=%d pL=%d pA=%d s1=%d s2=%d s3=%d\n",
     !!origGetBool, !!origProfileMediaSize, !!origCKBloksLayoutSubviews, !!origCKBloksDidMoveToWindow,
     !!origProfileVCViewDidLayoutSubviews, !!origProfileVCViewDidAppear,
     !!origSizeFlowDelegate, !!origSizeDataSource, !!origSizeCKDataSource];
    [s appendFormat:@"MC hits: fi=%d cv=%d ftb=%d lg=%d fds=%d | META_LG=%d\n",
     atomic_load(&gHitsFI), atomic_load(&gHitsCanvas), atomic_load(&gHitsFTB),
     atomic_load(&gHitsLG), atomic_load(&gHitsFDSLG), lgVal];
    [s appendFormat:@"calls: bloks=%d prof=%d\n", atomic_load(&gHitsBloksLayout), atomic_load(&gHitsProfileLayout)];
    [s appendFormat:@"bar: layout=%d search=%d style=%d %@\n",
     !!originalLayout, !!originalSearchTab, !!originalContainerStyle, gLastTabDiag];
    [s appendFormat:@"last: %@\n", gLastHeaderDiag];
    UICollectionView *cv = nil;
    UIView *header = profileHeaderSurface(vc);
    if (header) [s appendFormat:@"header: %@\n", NSStringFromClass(header.class)];
    findMainCV(header ?: vc.view, &cv);
    if (!cv) {
        [s appendString:@"mainCV: NONE\n"];
        int rem = 28;
        dumpSubtree(header ?: vc.view, header ?: vc.view, 0, &rem, s);
    } else {
        [s appendFormat:@"CV: %@ del=%@ lay=%@ sz=%.0fx%.0f\n",
         NSStringFromClass(cv.class), NSStringFromClass(cv.delegate.class),
         NSStringFromClass(cv.collectionViewLayout.class), cv.bounds.size.width, cv.bounds.size.height];
        NSArray<UICollectionViewCell *> *cells = [cv.visibleCells sortedArrayUsingComparator:^NSComparisonResult(UICollectionViewCell *a, UICollectionViewCell *b) {
            return a.frame.origin.y < b.frame.origin.y ? NSOrderedAscending : NSOrderedDescending;
        }];
        for (NSUInteger i = 0; i < MIN(cells.count, (NSUInteger)4); i++) {
            UICollectionViewCell *c = cells[i];
            NSIndexPath *ip = [cv indexPathForCell:c];
            UIView *bv = findHeaderBloks(c.contentView);
            [s appendFormat:@"cell[%ld,%ld] y=%.0f h=%.0f bloks=%d\n",
             (long)ip.section, (long)ip.item, c.frame.origin.y, c.bounds.size.height, !!bv];
        }
        if (cells.count > 0) {
            int rem = 30;
            [s appendString:@"--- cell0 tree ---\n"];
            dumpSubtree(cells[0].contentView, cells[0].contentView, 0, &rem, s);
        }
    }
    UIAlertController *ac = [UIAlertController alertControllerWithTitle:@"W00TLayout Diag"
        message:s preferredStyle:UIAlertControllerStyleAlert];
    [ac addAction:[UIAlertAction actionWithTitle:@"Copy" style:UIAlertActionStyleDefault handler:^(UIAlertAction *a) {
        (void)a;
        UIPasteboard.generalPasteboard.string = s;
    }]];
    [ac addAction:[UIAlertAction actionWithTitle:@"Close" style:UIAlertActionStyleCancel handler:nil]];
    [vc presentViewController:ac animated:YES completion:nil];
}
@end

static void hookProfileVCViewDidAppear(UIViewController *self, SEL cmd, BOOL animated) {
    origProfileVCViewDidAppear(self, cmd, animated);
    if (!objc_getAssociatedObject(self, &kDiagGestureKey) && self.view) {
        W00TDiagHandler *h = [W00TDiagHandler new];
        h.profileVC = self;
        UILongPressGestureRecognizer *lp = [[UILongPressGestureRecognizer alloc] initWithTarget:h action:@selector(handleLongPress:)];
        lp.numberOfTouchesRequired = 3;
        lp.minimumPressDuration = 0.8;
        lp.cancelsTouchesInView = NO;
        [self.view addGestureRecognizer:lp];
        objc_setAssociatedObject(self, &kDiagGestureKey, h, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    }
    layoutProfile(self);
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.35 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
        layoutProfile(self);
    });
}

static void installProfileHeaderLayoutHooks(void) {
    if (!gProfileVCClass) gProfileVCClass = NSClassFromString(@"FBProfileViewController");
    if (!gCKBloksViewClass) gCKBloksViewClass = NSClassFromString(@"CKBloksView");
    if (!gRichTextViewClass) gRichTextViewClass = NSClassFromString(@"FBRichTextView");
    if (!gRichTextKitViewClass) gRichTextKitViewClass = NSClassFromString(@"FBRichTextKitView");
    if (!gMetaTextViewClass) gMetaTextViewClass = NSClassFromString(@"METANoCodingTextView");
    if (!gNetImageViewClass) gNetImageViewClass = NSClassFromString(@"FBNetworkImageView");
    if (!gWebImageViewClass) gWebImageViewClass = NSClassFromString(@"FBWebImageView");
    if (!gFOAImageViewClass) gFOAImageViewClass = NSClassFromString(@"FOAImageView");
    if (!gRoundedImageViewClass) gRoundedImageViewClass = NSClassFromString(@"FBRoundedImageView");
    if (!gMetaImageViewClass) gMetaImageViewClass = NSClassFromString(@"METANoCodingImageView");
    if (!gFlexViewClass) gFlexViewClass = NSClassFromString(@"BKBloksFlexboxView");
    if (!gFlexCornerViewClass) gFlexCornerViewClass = NSClassFromString(@"BKBloksFlexboxCornerShapeView");
    if (gRichTextViewClass && !gRichTextAttrStrIvar) {
        gRichTextAttrStrIvar = objectIvar(gRichTextViewClass, "_attributedString");
    }
    if (gRichTextKitViewClass && !gRichTextKitAttrStrIvar) {
        gRichTextKitAttrStrIvar = objectIvar(gRichTextKitViewClass, "attributedString");
    }
    if (gCKBloksViewClass && !gBloksContentViewIvar) {
        gBloksContentViewIvar = objectIvar(gCKBloksViewClass, "_contentView");
    }
    if (gFlexViewClass && !gFlexBackgroundLayerIvar) {
        gFlexBackgroundLayerIvar = objectIvar(gFlexViewClass, "_backgroundLayer");
    }
    if (gProfileVCClass && !gProfileHeaderControllerIvar) {
        gProfileHeaderControllerIvar = objectIvar(gProfileVCClass, "_headerViewController");
    }
    if (gProfileVCClass && !gProfileHeaderHeightConstraintIvar) {
        gProfileHeaderHeightConstraintIvar = objectIvar(gProfileVCClass, "_headerHeightConstraint");
    }

    replaceMethodChecked(gCKBloksViewClass, "layoutSubviews", "v16@0:8",
                         (IMP)hookCKBloksLayoutSubviews, (IMP *)&origCKBloksLayoutSubviews);
    replaceMethodChecked(gCKBloksViewClass, "didMoveToWindow", "v16@0:8",
                         (IMP)hookCKBloksDidMoveToWindow, (IMP *)&origCKBloksDidMoveToWindow);
    replaceMethodChecked(gProfileVCClass, "viewDidLayoutSubviews", "v16@0:8",
                         (IMP)hookProfileVCViewDidLayoutSubviews, (IMP *)&origProfileVCViewDidLayoutSubviews);
    replaceMethodChecked(gProfileVCClass, "viewDidAppear:", "v20@0:8B16",
                         (IMP)hookProfileVCViewDidAppear, (IMP *)&origProfileVCViewDidAppear);

    const char *sizeSel = "collectionView:layout:sizeForItemAtIndexPath:";
    const char *sizeEnc = "{CGSize=dd}40@0:8@16@24@32";
    replaceMethodChecked(NSClassFromString(@"FBComponentCollectionViewFlowLayoutDelegate"), sizeSel, sizeEnc,
                         (IMP)hookSizeFlowDelegate, (IMP *)&origSizeFlowDelegate);
    replaceMethodChecked(NSClassFromString(@"FBComponentCollectionViewDataSource"), sizeSel, sizeEnc,
                         (IMP)hookSizeDataSource, (IMP *)&origSizeDataSource);
    replaceMethodChecked(NSClassFromString(@"CKCollectionComponentDataSource"), sizeSel, sizeEnc,
                         (IMP)hookSizeCKDataSource, (IMP *)&origSizeCKDataSource);
}

#pragma mark - Facebook accent colors

static _Atomic(NSInteger) gFacebookAccentRow = -1;
static NSHashTable<UIWindow *> *accentWindows;
static NSHashTable<UIView *> *accentTabBars;
static UIColor *(*originalSelectedColor)(id, SEL);
static char kOriginalAccentSelection;

@protocol W00TFloatingAccent <NSObject>
- (BOOL)useAccentSelectionColor;
- (void)setUseAccentSelectionColor:(BOOL)enabled;
@end

static UIColor *facebookSelectedColor(id bar, SEL cmd) {
    NSInteger row = atomic_load(&gFacebookAccentRow);
    return row < 0 ? originalSelectedColor(bar, cmd) : SRLAccentColor(row);
}

static void applyTabAccent(UIView *bar, NSInteger row) {
    W00TApplyFacebookTint(bar, row);
    if (!matchingMethod(bar.class, @selector(useAccentSelectionColor), "B16@0:8") ||
        !matchingMethod(bar.class, @selector(setUseAccentSelectionColor:), "v20@0:8B16")) return;

    id<W00TFloatingAccent> floating = (id<W00TFloatingAccent>)bar;
    NSNumber *original = objc_getAssociatedObject(bar, &kOriginalAccentSelection);
    if (row >= 0) {
        if (!original) {
            objc_setAssociatedObject(bar, &kOriginalAccentSelection, @([floating useAccentSelectionColor]),
                                     OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        }
        if (![floating useAccentSelectionColor]) [floating setUseAccentSelectionColor:YES];
    } else if (original) {
        [floating setUseAccentSelectionColor:original.boolValue];
        objc_setAssociatedObject(bar, &kOriginalAccentSelection, nil, OBJC_ASSOCIATION_ASSIGN);
    }
}

static void refreshFacebookAccent(void) {
    NSInteger row = W00TAccentRow(W00TFacebookAccentKey);
    if (atomic_exchange(&gFacebookAccentRow, row) == row) return;
    for (UIWindow *window in accentWindows.allObjects) W00TApplyFacebookTint(window, row);
    for (UIView *bar in accentTabBars.allObjects) {
        applyTabAccent(bar, row);
        [bar setNeedsLayout];
    }
}

@interface W00TFacebookAccentPicker : UITableViewController <UIGestureRecognizerDelegate>
@end

@implementation W00TFacebookAccentPicker
+ (BOOL)gestureRecognizer:(__unused UIGestureRecognizer *)gesture shouldReceiveTouch:(UITouch *)touch {
    return W00TIsAppThemeTouch(touch);
}

+ (void)openPicker:(UIGestureRecognizer *)gesture {
    W00TPresentAccentPicker(gesture, self);
}

- (void)updateSelectionTint {
    UIColor *color = W00TPickerTint(atomic_load(&gFacebookAccentRow));
    self.tableView.tintColor = color;
    self.navigationController.navigationBar.tintColor = color;
}

- (void)viewDidLoad {
    [super viewDidLoad];
    self.title = @"Chủ đề của ứng dụng";
    self.navigationItem.rightBarButtonItem = [[UIBarButtonItem alloc]
        initWithBarButtonSystemItem:UIBarButtonSystemItemDone target:self action:@selector(closePicker)];
    self.tableView.rowHeight = MAX(46, [UIFont preferredFontForTextStyle:UIFontTextStyleBody].lineHeight + 20);
    [self.tableView registerClass:UITableViewCell.class forCellReuseIdentifier:@"accent"];
    [self updateSelectionTint];
}

- (void)closePicker {
    [self dismissViewControllerAnimated:YES completion:nil];
}

- (NSInteger)tableView:(__unused UITableView *)tableView numberOfRowsInSection:(__unused NSInteger)section {
    return SRLAccentCount + 1;
}

- (UITableViewCell *)tableView:(UITableView *)tableView cellForRowAtIndexPath:(NSIndexPath *)path {
    return W00TAccentCell(tableView, path, atomic_load(&gFacebookAccentRow));
}

- (void)tableView:(UITableView *)tableView didSelectRowAtIndexPath:(NSIndexPath *)path {
    [NSUserDefaults.standardUserDefaults setInteger:path.row forKey:W00TFacebookAccentKey];
    refreshFacebookAccent();
    [self updateSelectionTint];
    [tableView reloadData];
}
@end

static void attachFacebookAccent(UIWindow *window) {
    if (!window.rootViewController || window.windowLevel != UIWindowLevelNormal) return;
    [accentWindows addObject:window];
    // A companion W00TW34K build may already own the window and its gestures.
    if (objc_lookUpClass("SRLAccentPicker") &&
        [NSBundle.mainBundle.executablePath.lastPathComponent isEqualToString:@"Facebook"]) return;
    W00TAttachFacebookGestures(window, W00TFacebookAccentPicker.class);
    W00TApplyFacebookTint(window, atomic_load(&gFacebookAccentRow));
}

static void installFacebookAccent(void) {
    refreshFacebookAccent();
    NSNotificationCenter *center = NSNotificationCenter.defaultCenter;
    [center addObserverForName:UIWindowDidBecomeKeyNotification object:nil queue:NSOperationQueue.mainQueue
                    usingBlock:^(NSNotification *note) { attachFacebookAccent(note.object); }];
    // Older companion pickers publish changes through the same defaults key.
    [center addObserverForName:NSUserDefaultsDidChangeNotification object:NSUserDefaults.standardUserDefaults
                         queue:nil usingBlock:^(__unused NSNotification *note) {
        if (W00TAccentRow(W00TFacebookAccentKey) == atomic_load(&gFacebookAccentRow)) return;
        dispatch_async(dispatch_get_main_queue(), ^{ refreshFacebookAccent(); });
    }];
    for (UIScene *scene in UIApplication.sharedApplication.connectedScenes) {
        if ([scene isKindOfClass:UIWindowScene.class]) attachFacebookAccent(((UIWindowScene *)scene).keyWindow);
    }
}

// Facebook also reads these settings directly from its Swift tab configuration.
static BOOL searchTabEnabled(__unused id self, __unused SEL cmd) {
    return YES;
}

static int64_t tabContainerStyle(__unused id self, __unused SEL cmd) {
    return gFloatingTabBarContainerStyle;
}

static Ivar gTabBarIvar;
static Class gFloatableContainerClass;
static BOOL gCanReadTabContainer;
static BOOL gCanFloatHost;
static char kTabUpdatePending;

@protocol W00TTabHost <NSObject>
- (UIView *)tabBarContainerView;
- (BOOL)isTabBarFloating;
- (void)setIsTabBarFloating:(BOOL)floating animated:(BOOL)animated;
- (BOOL)isFloating;
- (void)setIsFloating:(BOOL)floating animated:(BOOL)animated;
- (void)setIsFloating:(BOOL)floating;
@end

static BOOL visibleTabPart(UIView *part, UIView *host) {
    return [part isKindOfClass:UIView.class] && [part isDescendantOfView:host] &&
           !part.hidden && part.alpha > 0.01 && !CGRectIsEmpty(part.bounds);
}

// The host, container and actual tab view can be replaced independently.
// Always read the live hierarchy again after the current layout pass.
static BOOL reconcileTabBar(UIView *view, BOOL apply) {
    if (!view.window || view.hidden || CGRectIsEmpty(view.bounds)) return NO;
    id<W00TTabHost> host = (id<W00TTabHost>)view;
    UIView *bar = gTabBarIvar ? object_getIvar(view, gTabBarIvar) : nil;
    if (!visibleTabPart(bar, view)) bar = nil;
    UIView *container = gCanReadTabContainer ? [host tabBarContainerView] : nil;
    if (!visibleTabPart(container, view)) container = nil;
    if (gFloatableContainerClass && ![container isKindOfClass:gFloatableContainerClass]) {
        for (UIView *p = bar.superview; p && p != view; p = p.superview) {
            if ([p isKindOfClass:gFloatableContainerClass] && visibleTabPart(p, view)) {
                container = p;
                break;
            }
        }
        if (!container) {
            for (UIView *sub in view.subviews) {
                if ([sub isKindOfClass:gFloatableContainerClass] && visibleTabPart(sub, view)) {
                    container = sub;
                    break;
                }
            }
        }
    }
    if (!bar && !container) return NO;
    gLastTabDiag = NSStringFromClass((container ?: bar).class);
    if (gCanFloatHost && ![host isTabBarFloating]) {
        if (!apply) return YES;
        [host setIsTabBarFloating:YES animated:NO];
    }
    if (gFloatableContainerClass && [container isKindOfClass:gFloatableContainerClass] &&
        visibleTabPart(container, view) && ![(id<W00TTabHost>)container isFloating]) {
        if (!apply) return YES;
        [(id<W00TTabHost>)container setIsFloating:YES animated:NO];
    }
    // The docked FBTabBarContainerView exposes the native mode on its tab view.
    if (bar && visibleTabPart(bar, view) &&
        matchingMethod(bar.class, @selector(isFloating), "B16@0:8") &&
        matchingMethod(bar.class, @selector(setIsFloating:), "v20@0:8B16") &&
        ![(id<W00TTabHost>)bar isFloating]) {
        if (!apply) return YES;
        [(id<W00TTabHost>)bar setIsFloating:YES];
    }
    return NO;
}

static void layoutContent(UIView *view, SEL cmd) {
    originalLayout(view, cmd);
    if (view.window && ![accentWindows containsObject:view.window]) attachFacebookAccent(view.window);
    UIView *bar = gTabBarIvar ? object_getIvar(view, gTabBarIvar) : nil;
    if (visibleTabPart(bar, view)) {
        [accentTabBars addObject:bar];
        NSInteger row = atomic_load(&gFacebookAccentRow);
        if (row >= 0) applyTabAccent(bar, row);
    }
    if (objc_getAssociatedObject(view, &kTabUpdatePending) || !reconcileTabBar(view, NO)) return;
    objc_setAssociatedObject(view, &kTabUpdatePending, @YES, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    dispatch_async(dispatch_get_main_queue(), ^{
        reconcileTabBar(view, YES);
        if (reconcileTabBar(view, NO)) {
            // A transition can temporarily reject the change and request another layout.
            dispatch_after(dispatch_time(DISPATCH_TIME_NOW, NSEC_PER_SEC / 4), dispatch_get_main_queue(), ^{
                reconcileTabBar(view, YES);
                objc_setAssociatedObject(view, &kTabUpdatePending, nil, OBJC_ASSOCIATION_ASSIGN);
            });
        } else {
            objc_setAssociatedObject(view, &kTabUpdatePending, nil, OBJC_ASSOCIATION_ASSIGN);
        }
    });
}

static void installTabBarFallback(void) {
    if (UIDevice.currentDevice.userInterfaceIdiom != UIUserInterfaceIdiomPhone) return;
    Class tabBar = NSClassFromString(@"FBTabBar");
    replaceMethodChecked(tabBar, "_selectedColor", "@16@0:8",
                         (IMP)facebookSelectedColor, (IMP *)&originalSelectedColor);
    Class config = objc_lookUpClass("_TtC22FBFloatingTabBarConfig22FBFloatingTabBarConfig");
    replaceMethodChecked(config, "enableSearchTab", "B16@0:8", (IMP)searchTabEnabled, &originalSearchTab);
    replaceMethodChecked(config, "containerStyleRawValue", "q16@0:8", (IMP)tabContainerStyle, &originalContainerStyle);

    Class container = NSClassFromString(@"FBTabBarFloatableContainerView");
    if (matchingMethod(container, @selector(isFloating), "B16@0:8") &&
        matchingMethod(container, @selector(setIsFloating:animated:), "v24@0:8B16B20")) {
        gFloatableContainerClass = container;
    }
    Class cls = NSClassFromString(@"FBTabBarAndContentView");
    if (!cls || ![cls isSubclassOfClass:UIView.class]) return;
    gTabBarIvar = objectIvar(cls, "_tabBar");
    gCanReadTabContainer = matchingMethod(cls, @selector(tabBarContainerView), "@16@0:8") != NULL;
    gCanFloatHost = matchingMethod(cls, @selector(isTabBarFloating), "B16@0:8") &&
                    matchingMethod(cls, @selector(setIsTabBarFloating:animated:), "v24@0:8B16B20");
    replaceMethodChecked(cls, "layoutSubviews", "v16@0:8", (IMP)layoutContent, (IMP *)&originalLayout);
}

static void enableSystemLiquidGlassIfIOS26(void) {
    static BOOL applied;
    if (!gIsIOS26OrLater || applied) return;
    void (*setGlass)(BOOL) = (void (*)(BOOL))dlsym(RTLD_DEFAULT, "METAOverrideLiquidGlassSetEnabled");
    if (!setGlass) return;
    applied = YES;
    setGlass(YES);
}

static void installAll(void) {
    enableSystemLiquidGlassIfIOS26();
    installMobileConfigHooks();
    installProfileMediaSizeHook();
    installProfileHeaderLayoutHooks();
    if (NSThread.isMainThread) installTabBarFallback();
}

static void layoutImageAdded(const struct mach_header *header, intptr_t slide) {
    (void)slide;
    Dl_info info;
    if (!dladdr(header, &info) || !info.dli_fname) return;
    const char *name = strrchr(info.dli_fname, '/');
    if (strcmp(name ? name + 1 : info.dli_fname, "FBSharedFramework") != 0) return;
    // Run UIKit work after dyld finishes registering the framework's classes.
    dispatch_async(dispatch_get_main_queue(), ^{ installAll(); });
}

static BOOL isFacebookApplication(NSBundle *bundle) {
    if ([bundle.bundlePath.pathExtension isEqualToString:@"appex"] ||
        [bundle objectForInfoDictionaryKey:@"NSExtension"]) return NO;
    return [bundle.executablePath.lastPathComponent isEqualToString:@"Facebook"] ||
           [bundle.bundleIdentifier isEqualToString:@"com.facebook.Facebook"] ||
           [bundle.bundlePath.lastPathComponent isEqualToString:@"Facebook.app"] ||
           [[bundle objectForInfoDictionaryKey:@"CFBundleName"] isEqualToString:@"Facebook"];
}

__attribute__((constructor))
static void W00TLayoutStart(void) {
    @autoreleasepool {
        if (!isFacebookApplication(NSBundle.mainBundle)) return;
        accentWindows = [NSHashTable weakObjectsHashTable];
        accentTabBars = [NSHashTable weakObjectsHashTable];
        atomic_store(&gFacebookAccentRow, W00TAccentRow(W00TFacebookAccentKey));
        gIsIOS26OrLater = NSProcessInfo.processInfo.operatingSystemVersion.majorVersion >= 26;
        gFloatingTabBarContainerStyle = gIsIOS26OrLater ? 4 : 2;
        if (gIsIOS26OrLater) {
            [[NSUserDefaults standardUserDefaults] removeObjectForKey:@"com.apple.SwiftUI.DisableSolarium"];
        }
        installAll();
        if (!origGetBool || !gProfileVCClass || !objc_lookUpClass("FBTabBarAndContentView")) {
            _dyld_register_func_for_add_image(layoutImageAdded);
        }
        dispatch_async(dispatch_get_main_queue(), ^{
            installFacebookAccent();
            installAll();
            if (origGetBool && origProfileMediaSize && origCKBloksLayoutSubviews && origCKBloksDidMoveToWindow &&
                origProfileVCViewDidLayoutSubviews && origProfileVCViewDidAppear && origSizeFlowDelegate &&
                origSizeDataSource && origSizeCKDataSource && originalLayout && originalSelectedColor &&
                originalSearchTab && originalContainerStyle) return;
            for (NSNotificationName name in @[UIWindowDidBecomeKeyNotification, UIApplicationDidBecomeActiveNotification]) {
                [NSNotificationCenter.defaultCenter addObserverForName:name object:nil queue:NSOperationQueue.mainQueue
                    usingBlock:^(__unused NSNotification *note) { installAll(); }];
            }
        });
    }
}
