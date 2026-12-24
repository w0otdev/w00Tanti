// Facebook 591.0.0+ (iPhone): force-enable ios_profile_first_impression_2026,
// FBProfileMediaSizeStaticFuncs centered avatar sizing, and native FBFloatingTabBar.
#import <UIKit/UIKit.h>
#import <QuartzCore/QuartzCore.h>
#import <dlfcn.h>
#import <objc/runtime.h>
#import <stdint.h>
#import <string.h>

typedef struct { uint64_t spec; } W00TMCSpec;

// Verified 28-bit MobileConfig keys: (configId << 16) | paramId.
// Config IDs are refreshed live from FBSharedFramework exported structs via dlsym at startup.
static uint32_t gCfgFirstImpression2026 = 0x084a;
static uint32_t gCfgProfileRedesign2025 = 0x02ea;
static uint32_t gCfgCoverPhotoEdit2026  = 0x08f6;
static uint32_t gCfgProfileBugFixes2026 = 0x07e4;
static uint32_t gCfgHighlights26H1      = 0x0915;
static uint32_t gCfgFloatingTabBar      = 0x02bc;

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

static int64_t gFloatingTabBarContainerStyle = 2; // 4 = Liquid Glass (iOS 26+), 2 = Thin Material

static inline uint32_t mcKey28(uint64_t spec) {
    return (uint32_t)((spec >> 16) & 0x0fffffffULL);
}

static inline uint32_t mcCfg12(uint64_t spec) {
    return (uint32_t)((spec >> 32) & 0x0fffULL);
}

static inline uint32_t mcParam16(uint64_t spec) {
    return (uint32_t)((spec >> 16) & 0xffffULL);
}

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
    const uint64_t *ftb = (const uint64_t *)dlsym(RTLD_DEFAULT, "fbios_navigation_floating_tab_bar");
    if (ftb && mcCfg12(ftb[0]) != 0) {
        gCfgFloatingTabBar = mcCfg12(ftb[0]);
    }
    gFloatingTabBarContainerStyle =
        (NSProcessInfo.processInfo.operatingSystemVersion.majorVersion >= 26) ? 4 : 2;
}

static inline BOOL overrideBool(uint64_t spec, BOOL *outVal) {
    uint32_t cfg = mcCfg12(spec);
    if (cfg != gCfgFloatingTabBar &&
        cfg != gCfgFirstImpression2026 &&
        cfg != gCfgProfileRedesign2025 &&
        cfg != gCfgCoverPhotoEdit2026 &&
        cfg != gCfgProfileBugFixes2026 &&
        cfg != gCfgHighlights26H1) {
        return NO;
    }
    uint32_t key = mcKey28(spec);
    if (cfg == gCfgFirstImpression2026) {
        if (key == gFirstImpressionKeys[3] || key == gFirstImpressionKeys[4]) {
            *outVal = YES;
            return YES;
        }
        return NO;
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
            case 0x00bc: // dedicated_floating_tab_bar_container_uses_accent_pill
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
    if (key == gFirstImpressionKeys[0]) { // cover_photo_aspect_ratio (1 / 0.643766)
        *outVal = 1.55336;
        return YES;
    }
    if (key == gFirstImpressionKeys[1]) { // profile_pic_size (FB 591 default 204pt)
        *outVal = 204.0;
        return YES;
    }
    if (key == gFirstImpressionKeys[2]) { // profile_picture_cover_photo_vertical_overlap (55%)
        *outVal = 0.55;
        return YES;
    }
    return NO;
}

static inline BOOL overrideInt64(uint64_t spec, int64_t *outVal) {
    if (mcCfg12(spec) == gCfgFloatingTabBar && mcParam16(spec) == 0x00bb) {
        *outVal = gFloatingTabBarContainerStyle; // dedicated_floating_tab_bar_container_style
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

static void replaceMethodChecked(Class cls, const char *selName, const char *expectedEnc, IMP replacement, IMP *origOut) {
    if (!cls || *origOut) return;
    SEL sel = sel_registerName(selName);
    Method m = class_getInstanceMethod(cls, sel);
    if (!m || strcmp(method_getTypeEncoding(m), expectedEnc) != 0) return;
    *origOut = method_getImplementation(m);
    class_replaceMethod(cls, sel, replacement, expectedEnc);
}

static void installMobileConfigHooks(void) {
    Class mc = NSClassFromString(@"FBMobileConfigContextObjcImpl");
    if (!mc) return;
    resolveMCConfigIDs();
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
    SEL normalSel = sel_registerName("profileMediaComponentSize:");
    centeredSizeSel = sel_registerName("profileMediaComponentSizeCenterAligned");
    Method normalM = class_getClassMethod(cls, normalSel);
    Method centeredM = class_getClassMethod(cls, centeredSizeSel);
    if (!meta || !normalM || !centeredM ||
        strcmp(method_getTypeEncoding(normalM), "d24@0:8@16") != 0 ||
        strcmp(method_getTypeEncoding(centeredM), "d16@0:8") != 0) return;
    origProfileMediaSize = (double (*)(id, SEL, id))method_getImplementation(normalM);
    centeredProfileMediaSize = (double (*)(id, SEL))method_getImplementation(centeredM);
    class_replaceMethod(meta, normalSel, (IMP)hookProfileMediaSize, "d24@0:8@16");
}

// --- FBTabBarAndContentView floating fallback (keeps tab bar floating across transitions) ---
static void (*originalLayout)(UIView *, SEL);
static void (*presentFloating)(UIView *, SEL, BOOL, BOOL);
static BOOL (*isFloating)(UIView *, SEL);
static SEL setFloatingSelector, floatingSelector;
static char lastContainerKey;
@protocol W00TTabHost <NSObject>
- (UIView *)tabBarContainerView;
@end

static void layoutContent(UIView *view, SEL cmd) {
    originalLayout(view, cmd);
    if (!view.window || view.hidden || CGRectIsEmpty(view.bounds)) return;
    Class floating = NSClassFromString(@"FBTabBarFloatableContainerView");
    if (!floating) return;
    UIView *host = [view respondsToSelector:@selector(tabBarContainerView)]
        ? [(id<W00TTabHost>)view tabBarContainerView] : nil;
    for (UIView *bar in host ? @[host] : view.subviews) {
        if (bar.hidden || bar.alpha < 0.01 || CGRectIsEmpty(bar.bounds)) continue;
        if ([bar isKindOfClass:floating]) {
            if (objc_getAssociatedObject(bar, &lastContainerKey)) return;
            objc_setAssociatedObject(bar, &lastContainerKey, @YES, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
            if (!isFloating(view, floatingSelector)) {
                dispatch_async(dispatch_get_main_queue(), ^{
                    if (![bar isDescendantOfView:view] || !view.window || bar.hidden) {
                        objc_setAssociatedObject(bar, &lastContainerKey, nil, OBJC_ASSOCIATION_ASSIGN);
                        return;
                    }
                    if (!isFloating(view, floatingSelector))
                        presentFloating(view, setFloatingSelector, YES, NO);
                });
            }
            return;
        }
    }
}

static void installTabBarFallback(void) {
    if (originalLayout || UIDevice.currentDevice.userInterfaceIdiom != UIUserInterfaceIdiomPhone) return;
    Class cls = NSClassFromString(@"FBTabBarAndContentView");
    if (!cls || ![cls isSubclassOfClass:UIView.class]) return;
    setFloatingSelector = sel_registerName("setIsTabBarFloating:animated:");
    floatingSelector = sel_registerName("isTabBarFloating");
    Method setter = class_getInstanceMethod(cls, setFloatingSelector);
    Method getter = class_getInstanceMethod(cls, floatingSelector);
    Method layout = class_getInstanceMethod(cls, @selector(layoutSubviews));
    if (!setter || !getter || !layout ||
        strcmp(method_getTypeEncoding(setter), "v24@0:8B16B20") != 0 ||
        strcmp(method_getTypeEncoding(getter), "B16@0:8") != 0 ||
        strcmp(method_getTypeEncoding(layout), "v16@0:8") != 0) return;
    presentFloating = (void (*)(UIView *, SEL, BOOL, BOOL))method_getImplementation(setter);
    isFloating = (BOOL (*)(UIView *, SEL))method_getImplementation(getter);
    originalLayout = (void (*)(UIView *, SEL))method_getImplementation(layout);
    class_replaceMethod(cls, @selector(layoutSubviews), (IMP)layoutContent, "v16@0:8");
}

static void installAll(void) {
    installMobileConfigHooks();
    installProfileMediaSizeHook();
    installTabBarFallback();
}

__attribute__((constructor))
static void W00TLayoutStart(void) {
    @autoreleasepool {
        if (![NSBundle.mainBundle.executablePath.lastPathComponent isEqualToString:@"Facebook"]) return;
        // Install MobileConfig + ProfileMediaSize synchronously before Facebook reads cold-start tab bar flags.
        installMobileConfigHooks();
        installProfileMediaSizeHook();
        dispatch_async(dispatch_get_main_queue(), ^{
            installAll();
            if (origGetBool && origProfileMediaSize && originalLayout) return;
            [[NSNotificationCenter defaultCenter] addObserverForName:UIWindowDidBecomeKeyNotification
                object:nil queue:NSOperationQueue.mainQueue usingBlock:^(NSNotification *note) {
                    (void)note;
                    installAll();
                }];
        });
    }
}
