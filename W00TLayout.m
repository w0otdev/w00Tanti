// Request Facebook's Bloks profile components and native floating tab bar.
// Hold two fingers for colors or three on a profile for diagnostics.
#import <UIKit/UIKit.h>
#import <dlfcn.h>
#import <mach-o/dyld.h>
#import <objc/runtime.h>
#import <stdatomic.h>
#import <stdint.h>
#import <string.h>
#import "W00TAccent.h"

typedef struct { uint64_t spec; } W00TMCSpec;

static BOOL gIsIOS26OrLater;
static int64_t gFloatingTabBarContainerStyle = 2; // Thin Material (2) or Liquid Glass (4)
static uint32_t gCfgFloatingTabBar;
static uint32_t gCfgLiquidGlassSL;
static _Atomic int gHitsFTB;
static _Atomic int gHitsLG;
static void (*originalLayout)(UIView *, SEL);
static IMP originalSearchTab;
static IMP originalContainerStyle;
static NSString *gLastTabDiag = @"not run yet";

static inline uint32_t mcCfg12(uint64_t spec) { return (uint32_t)((spec >> 32) & 0x0fffULL); }
static inline uint32_t mcParam16(uint64_t spec) { return (uint32_t)((spec >> 16) & 0xffffULL); }
static inline uint32_t mcUnitType12(uint64_t spec) { return (uint32_t)((spec >> 48) & 0x0fffULL); }

static void resolveMCConfigIDs(void) {
    // Config IDs vary by build. Resolve the exported groups before matching parameters.
    const uint64_t *tabs = dlsym(RTLD_DEFAULT, "fbios_navigation_floating_tab_bar");
    if (tabs && mcUnitType12(tabs[0]) == 0x0101 && mcParam16(tabs[0]) == 0) {
        gCfgFloatingTabBar = mcCfg12(tabs[0]);
    }
    const uint64_t *glass = dlsym(RTLD_DEFAULT, "fbios_liquid_glass_sessionless");
    if (glass && mcUnitType12(glass[0]) == 0x0041 && mcParam16(glass[0]) == 0) {
        gCfgLiquidGlassSL = mcCfg12(glass[0]);
    }
}

static inline BOOL overrideBool(uint64_t spec, BOOL *outVal) {
    uint32_t cfg = mcCfg12(spec);
    uint32_t param = mcParam16(spec);
    if (gIsIOS26OrLater) {
        if (gCfgLiquidGlassSL && cfg == gCfgLiquidGlassSL && mcUnitType12(spec) == 0x0041 && param <= 1) {
            atomic_fetch_add_explicit(&gHitsLG, 1, memory_order_relaxed);
            *outVal = param == 0;
            return YES;
        }
        // FDS has no exported group. ID 0x087f means profile editing in 588
        // and Liquid Glass in 591, so match the complete UI specifiers.
        switch (spec) {
            case 0x0101087f00005436ULL: // 591 context menu
            case 0x0101087f00035437ULL: // 591 context menu animation
            case 0x0101087f00065438ULL: // 591 reactions menu
            case 0x0101087f00075439ULL: // 591 floating tab bar
            case 0x010108b60007531eULL: // 588 floating tab bar
                atomic_fetch_add_explicit(&gHitsLG, 1, memory_order_relaxed);
                *outVal = YES;
                return YES;
        }
    }
    if (!gCfgFloatingTabBar || cfg != gCfgFloatingTabBar || mcUnitType12(spec) != 0x0101) return NO;
    switch (param) {
        case 0x0000: // enable_floating_tab_bar_infra
        case 0x0002: // enable_blurred_background
        case 0x0008: // enable_scroll_away_on_profile
        case 0x0016: // enable_theme_based_gradient_mask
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

static inline BOOL overrideInt64(uint64_t spec, int64_t *outVal) {
    if (!gCfgFloatingTabBar || mcCfg12(spec) != gCfgFloatingTabBar ||
        mcUnitType12(spec) != 0x0102 || mcParam16(spec) != 0x00bb) return NO;
    atomic_fetch_add_explicit(&gHitsFTB, 1, memory_order_relaxed);
    *outVal = gFloatingTabBarContainerStyle;
    return YES;
}

// --- FBMobileConfigContextObjcImpl hooks (verified ARM64 ABI) ---
static BOOL (*origGetBool)(id, SEL, W00TMCSpec);
static BOOL (*origGetBoolDef)(id, SEL, W00TMCSpec, BOOL);
static BOOL (*origGetBoolOpt)(id, SEL, W00TMCSpec, id);
static BOOL (*origGetBoolOptDef)(id, SEL, W00TMCSpec, id, BOOL);

static int64_t (*origGetInt64)(id, SEL, W00TMCSpec);
static int64_t (*origGetInt64Def)(id, SEL, W00TMCSpec, int64_t);
static int64_t (*origGetInt64Opt)(id, SEL, W00TMCSpec, id);
static int64_t (*origGetInt64OptDef)(id, SEL, W00TMCSpec, id, int64_t);

static BOOL hookGetBool(id self, SEL cmd, W00TMCSpec s) {
    BOOL v = NO;
    return overrideBool(s.spec, &v) ? v : origGetBool(self, cmd, s);
}
static BOOL hookGetBoolDef(id self, SEL cmd, W00TMCSpec s, BOOL d) {
    BOOL v = NO;
    return overrideBool(s.spec, &v) ? v : origGetBoolDef(self, cmd, s, d);
}
static BOOL hookGetBoolOpt(id self, SEL cmd, W00TMCSpec s, id opt) {
    BOOL v = NO;
    return overrideBool(s.spec, &v) ? v : origGetBoolOpt(self, cmd, s, opt);
}
static BOOL hookGetBoolOptDef(id self, SEL cmd, W00TMCSpec s, id opt, BOOL d) {
    BOOL v = NO;
    return overrideBool(s.spec, &v) ? v : origGetBoolOptDef(self, cmd, s, opt, d);
}

static int64_t hookGetInt64(id self, SEL cmd, W00TMCSpec s) {
    int64_t v = 0;
    return overrideInt64(s.spec, &v) ? v : origGetInt64(self, cmd, s);
}
static int64_t hookGetInt64Def(id self, SEL cmd, W00TMCSpec s, int64_t d) {
    int64_t v = 0;
    return overrideInt64(s.spec, &v) ? v : origGetInt64Def(self, cmd, s, d);
}
static int64_t hookGetInt64Opt(id self, SEL cmd, W00TMCSpec s, id opt) {
    int64_t v = 0;
    return overrideInt64(s.spec, &v) ? v : origGetInt64Opt(self, cmd, s, opt);
}
static int64_t hookGetInt64OptDef(id self, SEL cmd, W00TMCSpec s, id opt, int64_t d) {
    int64_t v = 0;
    return overrideInt64(s.spec, &v) ? v : origGetInt64OptDef(self, cmd, s, opt, d);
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
    replaceMethodChecked(mc, "getInt64:",                        "q24@0:8{mc_long_param_t=Q}16",      (IMP)hookGetInt64,        (IMP *)&origGetInt64);
    replaceMethodChecked(mc, "getInt64:withDefault:",            "q32@0:8{mc_long_param_t=Q}16q24",   (IMP)hookGetInt64Def,     (IMP *)&origGetInt64Def);
    replaceMethodChecked(mc, "getInt64:withOptions:",            "q32@0:8{mc_long_param_t=Q}16@24",   (IMP)hookGetInt64Opt,     (IMP *)&origGetInt64Opt);
    replaceMethodChecked(mc, "getInt64:withOptions:withDefault:","q40@0:8{mc_long_param_t=Q}16@24q32",(IMP)hookGetInt64OptDef,  (IMP *)&origGetInt64OptDef);
}

#pragma mark - Built-in profile components

// FBGraphQLQueryBuilder creates these fluent setters on first lookup. Parameter
// indices change between releases, so call each builder's own resolved setter.
typedef id (*ProfileOptionSetter)(id, SEL, id);
typedef struct {
    const char *builderName;
    const char *setterName;
    BOOL installed;
    _Atomic int calls;
} ProfileOption;

static ProfileOption profileOptions[] = {
    { "FBProfileDataFetchQueryBuilder", "setUseBloksComponents:", NO, 0 },
    { "FBProfileDataFetchQueryBuilder", "setEnableBloksCoverArea:", NO, 0 },
    { "FBProfileDataFetchQueryBuilder", "setEnableBloksProfilePeopleSummary:", NO, 0 },
    { "FBProfileTabHomeQueryBuilder", "setUseBloksComponents:", NO, 0 },
};
static BOOL profileOptionsReady;

static void installProfileOptions(void) {
    if (profileOptionsReady) return;
    BOOL ready = YES;
    for (size_t i = 0; i < sizeof(profileOptions) / sizeof(profileOptions[0]); i++) {
        ProfileOption *option = &profileOptions[i];
        if (option->installed) continue;
        Class builder = objc_lookUpClass(option->builderName);
        SEL setter = sel_registerName(option->setterName);
        // Resolve on the concrete builder, since each setter captures a different index.
        Method method = class_getInstanceMethod(builder, setter);
        if (!method && [builder resolveInstanceMethod:setter]) {
            method = class_getInstanceMethod(builder, setter);
        }
        const char *types = method ? method_getTypeEncoding(method) : NULL;
        if (!types || (strcmp(types, "@@:@") != 0 && strcmp(types, "@24@0:8@16") != 0)) {
            ready = NO;
            continue;
        }
        ProfileOptionSetter original = (ProfileOptionSetter)method_getImplementation(method);
        IMP forced = imp_implementationWithBlock(^id(id target, __unused id value) {
            atomic_fetch_add_explicit(&option->calls, 1, memory_order_relaxed);
            return original(target, setter, @YES);
        });
        if (!forced) {
            ready = NO;
            continue;
        }
        class_replaceMethod(builder, setter, forced, types);
        option->installed = YES;
    }
    profileOptionsReady = ready;
}

#pragma mark - Profile diagnostics

// The centered media helper sizes only the photo. The native and Bloks
// renderers each own their complete header, including the note and photo mask.
static char kDiagGestureKey;
static void (*origProfileVCViewDidAppear)(UIViewController *, SEL, BOOL);

@interface W00TDiagHandler : NSObject
@property (nonatomic, weak) UIViewController *profileVC;
- (void)handleLongPress:(UILongPressGestureRecognizer *)gr;
@end

@implementation W00TDiagHandler
- (void)handleLongPress:(UILongPressGestureRecognizer *)gr {
    if (gr.state != UIGestureRecognizerStateBegan) return;
    UIViewController *vc = self.profileVC;
    if (!vc || !vc.view) return;
    BOOL (*lgFn)(void) = (BOOL (*)(void))dlsym(RTLD_DEFAULT, "METAIsLiquidGlassEnabled");
    BOOL lgVal = lgFn ? lgFn() : NO;
    NSMutableString *s = [NSMutableString string];
    [s appendFormat:@"W00TLayout v7 | Facebook %@ | iOS %@\n",
     [NSBundle.mainBundle objectForInfoDictionaryKey:@"CFBundleShortVersionString"], UIDevice.currentDevice.systemVersion];
    [s appendFormat:@"Bloks flags applied — profile %d, cover %d, summary %d, Home %d\n",
     atomic_load(&profileOptions[0].calls), atomic_load(&profileOptions[1].calls),
     atomic_load(&profileOptions[2].calls), atomic_load(&profileOptions[3].calls)];
    [s appendFormat:@"MobileConfig reads — tabs %d, glass %d | META_LG=%d\n",
     atomic_load(&gHitsFTB), atomic_load(&gHitsLG), lgVal];
    [s appendFormat:@"Tab bar — layout=%d search=%d style=%d %@",
     !!originalLayout, !!originalSearchTab, !!originalContainerStyle, gLastTabDiag];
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
}

static void installProfileDiagnostics(void) {
    Class profile = NSClassFromString(@"FBProfileViewController");
    replaceMethodChecked(profile, "viewDidAppear:", "v20@0:8B16",
                         (IMP)hookProfileVCViewDidAppear, (IMP *)&origProfileVCViewDidAppear);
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
    installProfileOptions();
    installProfileDiagnostics();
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
        if (!origGetBool || !profileOptionsReady || !origProfileVCViewDidAppear || !objc_lookUpClass("FBTabBarAndContentView")) {
            _dyld_register_func_for_add_image(layoutImageAdded);
        }
        dispatch_async(dispatch_get_main_queue(), ^{
            installFacebookAccent();
            installAll();
            if (origGetBool && origGetInt64 && profileOptionsReady && origProfileVCViewDidAppear && originalLayout &&
                originalSelectedColor && originalSearchTab && originalContainerStyle) return;
            for (NSNotificationName name in @[UIWindowDidBecomeKeyNotification, UIApplicationDidBecomeActiveNotification]) {
                [NSNotificationCenter.defaultCenter addObserverForName:name object:nil queue:NSOperationQueue.mainQueue
                    usingBlock:^(__unused NSNotification *note) { installAll(); }];
            }
        });
    }
}
