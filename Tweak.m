// W00TW34K.dylib — Standalone anonymous read, focus-newest-message, local themes and pins
// Compatible with both Messenger (591.0.0 + LEM 2.1.3) and Facebook (588.1.0 + MaxFB / FacebookPlus / FBSideloadfix).
// Compile with: -fno-objc-arc -arch arm64 -miphoneos-version-min=15.1 -dynamiclib

#import <CoreFoundation/CoreFoundation.h>
#import <Foundation/Foundation.h>
#import <QuartzCore/QuartzCore.h>
#import <UIKit/UIKit.h>
#import <string.h>
#import <objc/message.h>
#import <objc/runtime.h>
#import <dlfcn.h>
#import <mach-o/dyld.h>
#import <os/lock.h>
#import <math.h>
#import <stdint.h>

#if __has_feature(objc_arc)
#error "Compile Tweak.m with -fno-objc-arc so init... IMP forwarding and block copies preserve exact retain ownership."
#endif

// Cached ivar offsets resolved dynamically from LightSpeedCore (Messenger) or FBCameraFramework (Facebook).
static ptrdiff_t gDisableReadReceiptsOff = -1;
static ptrdiff_t gScrollTargetOff = -1;
static ptrdiff_t gMessageIslandIdOff = -1;
static ptrdiff_t gCollectionViewOff = -1;
static ptrdiff_t gLayoutOff = -1;
static ptrdiff_t gThreadVCMsgListOff = -1;
static ptrdiff_t gThreadVCThreadViewOff = -1;
static ptrdiff_t gThreadVCNavBarManagerOff = -1;
static ptrdiff_t gThreadVCThemeManagerOff = -1;
static ptrdiff_t gThreadVCThreadQueryKeyOff = -1;
static ptrdiff_t gThreadViewBgViewOff = -1;
static ptrdiff_t gBgViewForceUpdateOff = -1;
static ptrdiff_t gThemeMgrCacheKeyOff = -1;
static ptrdiff_t gThemeMgrNavBarSetOff = -1;
static ptrdiff_t gMSGThreadThemeAppThemeOff = -1;
static ptrdiff_t gNavChildBlurViewOff = -1;
static ptrdiff_t gNavChildColorOverlayOff = -1;
static ptrdiff_t gNavChildVC_Off = -1;
static ptrdiff_t gNavChildHorizontalBarOff = -1;
static ptrdiff_t gNavBarViewBackItemOff = -1;
static ptrdiff_t gNavBarViewLeftStackOff = -1;
static ptrdiff_t gNavBarViewRightStackOff = -1;
static ptrdiff_t gNavBarViewCustomTitleOff = -1;
static ptrdiff_t gNavBarViewTitleLabelOff = -1;
static ptrdiff_t gTitleViewBackBtnOff = -1;
static ptrdiff_t gTitleViewAvatarOff = -1;
static ptrdiff_t gTitleViewTitleLblOff = -1;
static ptrdiff_t gTitleViewSubtitleLblOff = -1;
static ptrdiff_t gTitleViewSubtitleStackOff = -1;
static ptrdiff_t gTitleViewBarBtnStackOff = -1;

// Associated object keys (unique pointer addresses).
static const void *kFocusStateKey = &kFocusStateKey;
static const void *kLayoutForceBottomKey = &kLayoutForceBottomKey;
static const void *kChatThemeStateKey = &kChatThemeStateKey;
static const void *kSRLFullscreenNavItemKey = &kSRLFullscreenNavItemKey;
static const void *kSRLNavBarHidBgKey = &kSRLNavBarHidBgKey;

// Original IMP typedefs.
typedef id (*InitMLVCIMP)(
    id, SEL,
    id, id, id, int, id, id, id, id, id, id, id, NSUInteger,
    id, id, BOOL, id, id, BOOL, double, id, id, id,
    int64_t, int64_t, BOOL, BOOL, BOOL, id, id, id, BOOL, BOOL
);
typedef void (*VoidNoArgIMP)(id, SEL);
typedef void (*VoidBoolIMP)(id, SEL, BOOL);
typedef void (*VoidObjIMP)(id, SEL, id);
typedef void (*VoidObjObjIMP)(id, SEL, id, id);
typedef void (*ListDidUpdateIMP)(id, SEL, id, id, id);
typedef NSInteger (*IntNoArgIMP)(id, SEL);
typedef void (*ApplyThemeUpdateIMP)(id, SEL, id, id, id, id, id);

// Part 1: Silent read + newest focus originals (Messenger LightSpeedCore + Facebook FBCameraFramework).
static InitMLVCIMP gOrigInitMLVC = NULL;
static VoidNoArgIMP gOrigViewDidLoad = NULL;
static VoidBoolIMP gOrigViewWillAppear = NULL;
static VoidBoolIMP gOrigViewDidAppear = NULL;
static VoidObjIMP gOrigSetThreadModel = NULL;
static VoidObjIMP gOrigDidBecomeActive = NULL;
static VoidObjIMP gOrigWindowHidden = NULL;
static ListDidUpdateIMP gOrigListDidUpdate = NULL;
static VoidObjIMP gOrigWillBeginDragging = NULL;
static VoidObjIMP gOrigSetFirstLayoutAnchor = NULL;
static VoidObjIMP gOrigShowThreadInstance = NULL;

// Part 3: Per-chat light/dark theme toggle + fullscreen header originals (Messenger LightSpeedCore + Facebook FBCameraFramework).
static ApplyThemeUpdateIMP gOrigApplyThemeUpdate = NULL;
static IntNoArgIMP gOrigThreadThemeKeyboardAppearance = NULL;
static VoidNoArgIMP gOrigUpdateRightBarButtonItems = NULL;
static VoidObjIMP gOrigForwardRightBarButtonViews = NULL;
static VoidObjObjIMP gOrigSetRightBarButtonsToView = NULL;
static VoidNoArgIMP gOrigNavChildViewDidLayout = NULL;
static VoidBoolIMP gOrigNavChildSetBlurHidden = NULL;
static VoidNoArgIMP gOrigNavChildRefreshStyle = NULL;
static VoidNoArgIMP gOrigMDSNavBarLayoutSubviews = NULL;
static VoidBoolIMP gOrigThreadVCViewWillAppear = NULL;
static VoidNoArgIMP gOrigThreadVCViewDidLayout = NULL;
static VoidBoolIMP gOrigThreadVCViewWillDisappear = NULL;
static VoidNoArgIMP gOrigTitleViewLayoutSubviews = NULL;
static VoidNoArgIMP gOrigTitleViewTintDidChange = NULL;

#pragma mark - Part 1: Focus State & Helpers

@interface SRLFocusState : NSObject {
@public
    BOOL appeared;
    BOOL userDragged;
    BOOL settled;
}
@end

@implementation SRLFocusState
@end

static SRLFocusState *SRLGetFocusState(id vc) {
    SRLFocusState *st = objc_getAssociatedObject(vc, kFocusStateKey);
    if (!st) {
        st = [[SRLFocusState alloc] init];
        objc_setAssociatedObject(vc, kFocusStateKey, st, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        [st release];
    }
    return st;
}

static inline void SRLForceDisableReadReceipts(id mlvc) {
    if (!mlvc || gDisableReadReceiptsOff < 0) return;
    *(BOOL *)((uint8_t *)mlvc + gDisableReadReceiptsOff) = YES;
}

static inline id SRLReadObjIvar(id obj, ptrdiff_t off) {
    if (!obj || off < 0) return nil;
    return *(id *)((uint8_t *)obj + off);
}

static inline BOOL SRLHasExplicitMessageAnchor(id mlvc) {
    id islandId = SRLReadObjIvar(mlvc, gMessageIslandIdOff);
    return [islandId isKindOfClass:[NSString class]] && [(NSString *)islandId length] > 0;
}

static void SRLClearScrollTarget(id mlvc) {
    if (!mlvc || gScrollTargetOff < 0) return;
    id *slot = (id *)((uint8_t *)mlvc + gScrollTargetOff);
    id old = *slot;
    if (old) {
        // _scrollTarget is a strong ivar (released via objc_storeStrong in .cxx_destruct).
        *slot = nil;
        [old release];
    }
}

static void SRLMarkLayoutForceBottom(id mlvc) {
    id layout = SRLReadObjIvar(mlvc, gLayoutOff);
    if (!layout) return;
    NSNumber *flag = SRLHasExplicitMessageAnchor(mlvc) ? @NO : @YES;
    objc_setAssociatedObject(layout, kLayoutForceBottomKey, flag, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
}

static BOOL SRLScrollCollectionViewToBottom(id mlvc) {
    if (!mlvc || SRLHasExplicitMessageAnchor(mlvc)) return NO;
    SRLFocusState *st = SRLGetFocusState(mlvc);
    if (st->userDragged) return NO;

    UICollectionView *cv = (UICollectionView *)SRLReadObjIvar(mlvc, gCollectionViewOff);
    if (![cv isKindOfClass:[UICollectionView class]]) return NO;
    if (cv.isTracking || cv.isDragging || cv.isDecelerating) {
        st->userDragged = YES;
        st->settled = YES;
        return NO;
    }

    NSInteger sections = [cv numberOfSections];
    if (sections <= 0) return NO;
    NSInteger items = [cv numberOfItemsInSection:sections - 1];
    if (items <= 0) return NO;

    [cv layoutIfNeeded];
    CGFloat contentH = cv.collectionViewLayout.collectionViewContentSize.height;
    CGFloat boundsH = CGRectGetHeight(cv.bounds);
    if (contentH <= 0.0 || boundsH <= 0.0) return NO;

    UIEdgeInsets inset = cv.adjustedContentInset;
    CGFloat minY = -inset.top;
    CGFloat bottomY = contentH - boundsH + inset.bottom;
    if (bottomY < minY) bottomY = minY;

    CGPoint cur = cv.contentOffset;
    if (fabs(cur.y - bottomY) > 1.0) {
        [cv setContentOffset:CGPointMake(cur.x, bottomY) animated:NO];
    }
    return YES;
}

static void SRLScheduleInitialBottomFocus(id mlvc) {
    SRLFocusState *st = SRLGetFocusState(mlvc);
    if (st->settled || st->userDragged || SRLHasExplicitMessageAnchor(mlvc)) return;

    SRLScrollCollectionViewToBottom(mlvc);
    dispatch_async(dispatch_get_main_queue(), ^{
        SRLFocusState *asyncState = SRLGetFocusState(mlvc);
        if (!asyncState->userDragged && !asyncState->settled) {
            if (SRLScrollCollectionViewToBottom(mlvc) && asyncState->appeared) {
                asyncState->settled = YES;
            }
        }
    });
}

#pragma mark - Part 1: MSGMessageListViewController & Layout Hooks

static id hook_initMLVC(
    id self, SEL _cmd,
    id mailbox, id threadQueryKey, id threadModel, int threadEntryPoint,
    id participants, id threadTheme, id capabilities, id threadViewModelMap,
    id mediaManager, id mediaUploadHandler, id backgroundTaskManager, NSUInteger messageSource,
    id threadSessionIdentifier, id initialMessageId, BOOL disableReadReceipts,
    id metricContextsContainer, id platformFoAContext, BOOL isOmnipickerPreview,
    double parentViewHeight, id attributionIDV2, id composerSendBlock, id composerFillBlock,
    int64_t minPrimarySortKeyLimit, int64_t maxPrimarySortKeyLimit,
    BOOL hideNullStateHeader, BOOL shouldHideIcebreakerOnLaunch, BOOL shouldHideMessagingLoadingIndicator,
    id minMessageTimestampMsFilter, id threadNavigationData, id analyticsModule,
    BOOL shouldDisableInitialMessageReply, BOOL jumpToOldestUnread
) {
    // Setting disableReadReceipts=YES in init ensures LEM 2.1.3 snapshots orig=YES
    // and never resets it in viewDidLoad/viewWillAppear:.
    // Setting jumpToOldestUnread=NO skips _resolveOldestUnreadThenBuildDataSourceAndLoad
    // so DataSource always loads the newest page at the bottom of the chat.
    (void)disableReadReceipts;
    (void)jumpToOldestUnread;

    id inst = gOrigInitMLVC(
        self, _cmd,
        mailbox, threadQueryKey, threadModel, threadEntryPoint,
        participants, threadTheme, capabilities, threadViewModelMap,
        mediaManager, mediaUploadHandler, backgroundTaskManager, messageSource,
        threadSessionIdentifier, initialMessageId, YES,
        metricContextsContainer, platformFoAContext, isOmnipickerPreview,
        parentViewHeight, attributionIDV2, composerSendBlock, composerFillBlock,
        minPrimarySortKeyLimit, maxPrimarySortKeyLimit,
        hideNullStateHeader, shouldHideIcebreakerOnLaunch, shouldHideMessagingLoadingIndicator,
        minMessageTimestampMsFilter, threadNavigationData, analyticsModule,
        shouldDisableInitialMessageReply, NO
    );

    if (inst) {
        SRLForceDisableReadReceipts(inst);
        SRLMarkLayoutForceBottom(inst);
    }
    return inst;
}

static void hook_viewDidLoad(id self, SEL _cmd) {
    SRLForceDisableReadReceipts(self);
    gOrigViewDidLoad(self, _cmd);
    SRLForceDisableReadReceipts(self);
    SRLMarkLayoutForceBottom(self);
    // Orig viewDidLoad sets _scrollTarget = MSGScrollTargetNewMessagesIndicator,
    // which jumps up to the unread divider when the thread stays unread.
    if (!SRLHasExplicitMessageAnchor(self)) {
        SRLClearScrollTarget(self);
    }
}

static void hook_viewWillAppear(id self, SEL _cmd, BOOL animated) {
    SRLForceDisableReadReceipts(self);
    gOrigViewWillAppear(self, _cmd, animated);
    SRLForceDisableReadReceipts(self);
    SRLMarkLayoutForceBottom(self);
}

static void hook_viewDidAppear(id self, SEL _cmd, BOOL animated) {
    SRLForceDisableReadReceipts(self);
    gOrigViewDidAppear(self, _cmd, animated);
    SRLForceDisableReadReceipts(self);

    SRLFocusState *st = SRLGetFocusState(self);
    st->appeared = YES;
    SRLScheduleInitialBottomFocus(self);
}

static void hook_setThreadModel(id self, SEL _cmd, id model) {
    SRLForceDisableReadReceipts(self);
    gOrigSetThreadModel(self, _cmd, model);
    SRLForceDisableReadReceipts(self);
}

static void hook_didBecomeActive(id self, SEL _cmd, id note) {
    SRLForceDisableReadReceipts(self);
    gOrigDidBecomeActive(self, _cmd, note);
}

static void hook_windowHidden(id self, SEL _cmd, id note) {
    SRLForceDisableReadReceipts(self);
    gOrigWindowHidden(self, _cmd, note);
}

static void hook_listDidUpdate(id self, SEL _cmd, id oldVMs, id newVMs, id diffResult) {
    SRLForceDisableReadReceipts(self);
    SRLMarkLayoutForceBottom(self);
    if (!SRLHasExplicitMessageAnchor(self)) {
        SRLClearScrollTarget(self);
    }
    gOrigListDidUpdate(self, _cmd, oldVMs, newVMs, diffResult);
    SRLForceDisableReadReceipts(self);

    SRLFocusState *st = SRLGetFocusState(self);
    if (!st->settled && !st->userDragged && !SRLHasExplicitMessageAnchor(self)) {
        SEL countSel = @selector(count);
        if (newVMs && [newVMs respondsToSelector:countSel]) {
            NSUInteger count = ((NSUInteger (*)(id, SEL))objc_msgSend)(newVMs, countSel);
            if (count > 0) {
                SRLScheduleInitialBottomFocus(self);
            }
        }
    }
}

static void hook_willBeginDragging(id self, SEL _cmd, id scrollView) {
    SRLFocusState *st = SRLGetFocusState(self);
    st->userDragged = YES;
    st->settled = YES;
    gOrigWillBeginDragging(self, _cmd, scrollView);
}

static void hook_setFirstLayoutAnchor(id self, SEL _cmd, id indexNumber) {
    NSNumber *forceBottom = objc_getAssociatedObject(self, kLayoutForceBottomKey);
    if (forceBottom && [forceBottom boolValue]) {
        // Returning nil lets prepareLayout use its native bottom contentOffset on frame 1.
        gOrigSetFirstLayoutAnchor(self, _cmd, nil);
        return;
    }
    gOrigSetFirstLayoutAnchor(self, _cmd, indexNumber);
}

static void hook_showThreadInstance(id self, SEL _cmd, id input) {
    // When popping out of a long-press chat preview, orig checks viewOptions.disableReadReceipts;
    // if YES, it clears msgListVC->_disableReadReceipts=NO and calls _sendReadReceiptIfNeeded directly.
    // Clearing viewOptions.disableReadReceipts beforehand skips that branch while mlvc stays YES.
    id threadVC = nil;
    SEL tvSel = sel_registerName("threadViewController");
    if (input && [input respondsToSelector:tvSel]) {
        threadVC = ((id (*)(id, SEL))objc_msgSend)(input, tvSel);
    }
    SEL optsSel = sel_registerName("viewOptions");
    SEL setDisableSel = sel_registerName("setDisableReadReceipts:");
    if (threadVC && [threadVC respondsToSelector:optsSel]) {
        id opts = ((id (*)(id, SEL))objc_msgSend)(threadVC, optsSel);
        if (opts && [opts respondsToSelector:setDisableSel]) {
            ((void (*)(id, SEL, BOOL))objc_msgSend)(opts, setDisableSel, NO);
        }
    }

    gOrigShowThreadInstance(self, _cmd, input);

    if (threadVC && gThreadVCMsgListOff >= 0) {
        id mlvc = SRLReadObjIvar(threadVC, gThreadVCMsgListOff);
        SRLForceDisableReadReceipts(mlvc);
    }
}

#pragma mark - Part 3: Per-Chat Light/Dark Toggle & Header Button

// Mode values stored per thread key in NSUserDefaults:
// 0 = Auto (follow app theme), 1 = Light, 2 = Dark.
static NSString * const kSRLChatThemeModesKey = @"SRLChatThemeModes_v1";

static id gLightMDSTheme = nil;
static id gDarkMDSTheme = nil;
static __unsafe_unretained id gActiveNavBarThreadVC = nil;
static BOOL gInApplyThemeReentry = NO;

@interface SRLFakeThemeVariant : NSObject {
@public
    int viewModeValue;
}
- (int)viewMode;
@end

@implementation SRLFakeThemeVariant
- (int)viewMode {
    return viewModeValue;
}
@end

@class SRLChatThemeButton;
static void SRLToggleChatThemeForVC(id vc);
static void SRLResetChatThemeForVC(id vc);
static void SRLApplyReadableShadowToView(UIView *view, BOOL isAvatar, UIColor *fgHint);

@interface SRLChatThemeButton : UIButton {
@public
    __unsafe_unretained id ownerVC;
    BOOL showingDark;
}
- (void)srl_updateIconForDark:(BOOL)isDark;
@end

@implementation SRLChatThemeButton

- (instancetype)initWithOwnerVC:(id)vc {
    self = [super initWithFrame:CGRectMake(0.0, 0.0, 32.0, 32.0)];
    if (self) {
        ownerVC = vc;
        showingDark = NO;
        self.translatesAutoresizingMaskIntoConstraints = NO;
        self.contentMode = UIViewContentModeCenter;
        self.accessibilityLabel = @"Toggle Chat Light/Dark Theme";

        NSLayoutConstraint *w = [self.widthAnchor constraintEqualToConstant:32.0];
        NSLayoutConstraint *h = [self.heightAnchor constraintEqualToConstant:32.0];
        w.priority = UILayoutPriorityRequired - 1;
        h.priority = UILayoutPriorityRequired - 1;
        w.active = YES;
        h.active = YES;

        [self addTarget:self action:@selector(srl_tapped) forControlEvents:UIControlEventTouchUpInside];
        UILongPressGestureRecognizer *lp = [[UILongPressGestureRecognizer alloc] initWithTarget:self action:@selector(srl_longPressed:)];
        lp.minimumPressDuration = 0.5;
        [self addGestureRecognizer:lp];
        [lp release];

        [self srl_updateIconForDark:NO];
    }
    return self;
}

- (CGSize)intrinsicContentSize {
    return CGSizeMake(32.0, 32.0);
}

- (void)srl_updateIconForDark:(BOOL)isDark {
    showingDark = isDark;
    NSString *sym = isDark ? @"sun.max.fill" : @"moon.fill";
    UIImageSymbolConfiguration *cfg = [UIImageSymbolConfiguration configurationWithPointSize:19.0 weight:UIImageSymbolWeightMedium];
    UIImage *img = [UIImage systemImageNamed:sym withConfiguration:cfg];
    if (img) {
        [self setImage:[img imageWithRenderingMode:UIImageRenderingModeAlwaysTemplate] forState:UIControlStateNormal];
    }
}

- (void)srl_tapped {
    id vc = ownerVC;
    if (!vc) return;
    SRLToggleChatThemeForVC(vc);
}

- (void)srl_longPressed:(UILongPressGestureRecognizer *)gr {
    if (gr.state != UIGestureRecognizerStateBegan) return;
    id vc = ownerVC;
    if (!vc) return;
    SRLResetChatThemeForVC(vc);
}

- (void)tintColorDidChange {
    [super tintColorDidChange];
    SRLApplyReadableShadowToView(self, NO, self.tintColor);
}

- (void)didMoveToWindow {
    [super didMoveToWindow];
    if (self.window) {
        SRLApplyReadableShadowToView(self, NO, self.tintColor);
    }
}

@end

@interface SRLChatThemeState : NSObject {
@public
    SRLChatThemeButton *button;
    id lastOriginalAppTheme;
    BOOL currentlyDark;
    BOOL savedNavBarBlurState;
    BOOL prevNavBarBlurDisabled;
}
@end

@implementation SRLChatThemeState
- (void)dealloc {
    if (button) {
        button->ownerVC = nil;
        [button removeTarget:button action:NULL forControlEvents:UIControlEventAllEvents];
        [button release];
        button = nil;
    }
    [lastOriginalAppTheme release];
    lastOriginalAppTheme = nil;
    [super dealloc];
}
@end

static SRLChatThemeState *SRLGetChatThemeState(id vc) {
    if (!vc) return nil;
    SRLChatThemeState *st = objc_getAssociatedObject(vc, kChatThemeStateKey);
    if (!st) {
        st = [[SRLChatThemeState alloc] init];
        objc_setAssociatedObject(vc, kChatThemeStateKey, st, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        [st release];
    }
    return st;
}

static SRLChatThemeButton *SRLGetOrCreateThemeButton(id vc) {
    SRLChatThemeState *st = SRLGetChatThemeState(vc);
    if (!st) return nil;
    if (!st->button) {
        st->button = [[SRLChatThemeButton alloc] initWithOwnerVC:vc];
        [st->button srl_updateIconForDark:st->currentlyDark];
    }
    return st->button;
}

static NSString *SRLThreadKeyStringForVC(id vc) {
    id qk = SRLReadObjIvar(vc, gThreadVCThreadQueryKeyOff);
    if (qk) {
        SEL sel = sel_registerName("threadKeyOrClientThreadPK");
        if ([qk respondsToSelector:sel]) {
            int64_t key = ((int64_t (*)(id, SEL))objc_msgSend)(qk, sel);
            if (key != 0) {
                return [NSString stringWithFormat:@"%lld", (long long)key];
            }
        }
    }
    return @"__default__";
}

static NSInteger SRLSavedChatThemeModeForKey(NSString *threadKey) {
    if ([threadKey length] == 0) return 0;
    NSDictionary *dict = [[NSUserDefaults standardUserDefaults] dictionaryForKey:kSRLChatThemeModesKey];
    id val = [dict isKindOfClass:[NSDictionary class]] ? [dict objectForKey:threadKey] : nil;
    if ([val isKindOfClass:[NSNumber class]]) {
        NSInteger m = [(NSNumber *)val integerValue];
        if (m == 1 || m == 2) return m;
    }
    return 0;
}

static void SRLSaveChatThemeModeForKey(NSString *threadKey, NSInteger mode) {
    if ([threadKey length] == 0) return;
    NSUserDefaults *ud = [NSUserDefaults standardUserDefaults];
    NSDictionary *existing = [ud dictionaryForKey:kSRLChatThemeModesKey];
    NSMutableDictionary *mut = [existing isKindOfClass:[NSDictionary class]]
        ? [existing mutableCopy]
        : [[NSMutableDictionary alloc] init];
    if (mode == 1 || mode == 2) {
        [mut setObject:@(mode) forKey:threadKey];
    } else {
        [mut removeObjectForKey:threadKey];
    }
    [ud setObject:mut forKey:kSRLChatThemeModesKey];
    [mut release];
}

static NSInteger SRLMDSThemeOption(id mdsTheme) {
    if (!mdsTheme) return 0;
    SEL sel = sel_registerName("themeOption");
    if (![mdsTheme respondsToSelector:sel]) return 0;
    return ((NSInteger (*)(id, SEL))objc_msgSend)(mdsTheme, sel);
}

static void SRLCacheMDSThemeIfKnown(id mdsTheme) {
    if (!mdsTheme) return;
    NSInteger opt = SRLMDSThemeOption(mdsTheme);
    if (opt == 0 && !gLightMDSTheme) {
        gLightMDSTheme = [mdsTheme retain];
    } else if (opt == 1 && !gDarkMDSTheme) {
        gDarkMDSTheme = [mdsTheme retain];
    }
}

static id SRLResolveMDSTheme(NSInteger mode, id fallbackAppTheme) {
    SRLCacheMDSThemeIfKnown(fallbackAppTheme);
    if (mode != 1 && mode != 2) return fallbackAppTheme;

    BOOL wantDark = (mode == 2);
    if (wantDark && gDarkMDSTheme) return gDarkMDSTheme;
    if (!wantDark && gLightMDSTheme) return gLightMDSTheme;

    // 1) Messenger exports MDSLightTheme / MDSDarkTheme directly from LightSpeedCore.
    typedef id (*SRLMDSThemeFn)(void);
    SRLMDSThemeFn fn = (SRLMDSThemeFn)dlsym(RTLD_DEFAULT, wantDark ? "MDSDarkTheme" : "MDSLightTheme");
    if (fn) {
        id resolved = fn();
        if (resolved) {
            SRLCacheMDSThemeIfKnown(resolved);
            return resolved;
        }
    }

    // 2) Facebook keeps MDSLightTheme/MDSDarkTheme internal inside FBCameraFramework.
    // shortcut: fallback MDSTheme extraction probes MSGThreadTheme._updateThemeOptionIfNecessary: via fake viewMode 4/5, upgrade if Meta removes viewMode override.
    Class lsThemeCls = objc_getClass("LSThreadTheme");
    Class msgThemeCls = objc_getClass("MSGThreadTheme");
    if (lsThemeCls && msgThemeCls && fallbackAppTheme && gMSGThreadThemeAppThemeOff >= 0) {
        SRLFakeThemeVariant *fakeVar = [[SRLFakeThemeVariant alloc] init];
        fakeVar->viewModeValue = wantDark ? 4 : 5;

        SEL lsInitSel = sel_registerName(
            "initWithCacheKey:defaultVariant:variantsByColorMode:variantsByHash:"
            "themeVariantsList:enableHashing:darkTestEnabled:shouldRegenerateOnPayloadChange:"
            "payload:defaultChromeAccentEligible:"
        );
        id fakeLS = ((id (*)(id, SEL, id, id, id, id, id, BOOL, BOOL, BOOL, id, BOOL))objc_msgSend)(
            [lsThemeCls alloc], lsInitSel,
            @"srl_theme_probe", fakeVar, nil, nil, nil, NO, NO, NO, nil, NO
        );
        if (fakeLS) {
            SEL msgInitSel = sel_registerName("initWithThreadTheme:appTheme:location:mailbox:");
            id probe = ((id (*)(id, SEL, id, id, NSInteger, id))objc_msgSend)(
                [msgThemeCls alloc], msgInitSel,
                fakeLS, fallbackAppTheme, 1, nil
            );
            if (probe) {
                SEL updSel = sel_registerName("_updateThemeOptionIfNecessary:");
                if ([probe respondsToSelector:updSel]) {
                    ((void (*)(id, SEL, id))objc_msgSend)(probe, updSel, fallbackAppTheme);
                }
                id extracted = SRLReadObjIvar(probe, gMSGThreadThemeAppThemeOff);
                if (extracted && SRLMDSThemeOption(extracted) == (wantDark ? 1 : 0)) {
                    SRLCacheMDSThemeIfKnown(extracted);
                }
                [probe release];
            }
            [fakeLS release];
        }
        [fakeVar release];
    }

    if (wantDark && gDarkMDSTheme) return gDarkMDSTheme;
    if (!wantDark && gLightMDSTheme) return gLightMDSTheme;
    return fallbackAppTheme;
}

static CGFloat SRLColorLuminance(UIColor *color, UITraitCollection *traits) {
    if (!color) return 1.0;
    UIColor *resolved = traits ? [color resolvedColorWithTraitCollection:traits] : color;
    CGFloat r = 0.0, g = 0.0, b = 0.0, a = 0.0;
    if ([resolved getRed:&r green:&g blue:&b alpha:&a]) {
        return 0.299 * r + 0.587 * g + 0.114 * b;
    }
    CGFloat w = 0.0;
    if ([resolved getWhite:&w alpha:&a]) {
        return w;
    }
    return 1.0;
}

static BOOL SRLIsDefaultSystemBlue(UIColor *color, UITraitCollection *traits) {
    if (!color) return NO;
    UIColor *c1 = traits ? [color resolvedColorWithTraitCollection:traits] : color;
    UIColor *sys = traits ? [[UIColor systemBlueColor] resolvedColorWithTraitCollection:traits] : [UIColor systemBlueColor];
    CGFloat r1 = 0.0, g1 = 0.0, b1 = 0.0, a1 = 0.0;
    CGFloat r2 = 0.0, g2 = 0.0, b2 = 0.0, a2 = 0.0;
    if (![c1 getRed:&r1 green:&g1 blue:&b1 alpha:&a1] ||
        ![sys getRed:&r2 green:&g2 blue:&b2 alpha:&a2]) {
        return NO;
    }
    return fabs(r1 - r2) < 0.02 && fabs(g1 - g2) < 0.02 && fabs(b1 - b2) < 0.02 && fabs(a1 - a2) < 0.02;
}

static void SRLApplyReadableShadowToView(UIView *view, BOOL isAvatar, UIColor *fgHint) {
    if (!view || ![view isKindOfClass:[UIView class]]) return;
    CALayer *layer = view.layer;
    if (!layer) return;
    // Never disable masksToBounds on a circular/masked view or avatar clipping breaks.
    if (view.clipsToBounds && (layer.cornerRadius > 0.0 || layer.mask != nil)) {
        return;
    }
    if (view.clipsToBounds) view.clipsToBounds = NO;
    if (layer.masksToBounds) layer.masksToBounds = NO;

    CGColorRef targetColor = NULL;
    float targetOpacity = 0.0f;
    CGFloat targetRadius = 0.0;
    CGSize targetOffset = CGSizeZero;

    if (isAvatar) {
        targetColor = [UIColor blackColor].CGColor;
        targetOpacity = 0.50f;
        targetRadius = 3.5;
        targetOffset = CGSizeMake(0.0, 1.5);
    } else {
        UIColor *fg = fgHint;
        if (!fg && [view isKindOfClass:[UILabel class]]) {
            UILabel *lbl = (UILabel *)view;
            if (lbl.attributedText.length > 0) {
                id attrColor = [lbl.attributedText attribute:NSForegroundColorAttributeName atIndex:0 effectiveRange:NULL];
                if ([attrColor isKindOfClass:[UIColor class]]) {
                    fg = (UIColor *)attrColor;
                }
            }
            if (!fg) fg = lbl.textColor;
        }
        if (!fg) fg = view.tintColor;

        CGFloat lum = SRLColorLuminance(fg, view.traitCollection);
        if (lum < 0.42) {
            // Subtle white halo keeps dark text/icons legible over dark message bubbles.
            targetColor = [UIColor whiteColor].CGColor;
            targetOpacity = 0.88f;
            targetRadius = 3.5;
            targetOffset = CGSizeZero;
        } else {
            targetColor = [UIColor blackColor].CGColor;
            targetOpacity = 0.78f;
            targetRadius = 3.0;
            targetOffset = CGSizeMake(0.0, 1.0);
        }
    }

    if (layer.shadowColor != NULL &&
        CGColorEqualToColor(layer.shadowColor, targetColor) &&
        fabsf(layer.shadowOpacity - targetOpacity) < 0.01f &&
        fabs(layer.shadowRadius - targetRadius) < 0.01 &&
        CGSizeEqualToSize(layer.shadowOffset, targetOffset)) {
        return;
    }

    layer.shadowColor = targetColor;
    layer.shadowOpacity = targetOpacity;
    layer.shadowRadius = targetRadius;
    layer.shadowOffset = targetOffset;
}

static void SRLApplyShadowToHeaderButtonTree(UIView *view, int depth) {
    if (!view || depth > 4 || view.hidden) return;
    if ([view isKindOfClass:[UIButton class]] ||
        [view isKindOfClass:[UILabel class]] ||
        [view isKindOfClass:[UIImageView class]]) {
        SRLApplyReadableShadowToView(view, NO, nil);
        return;
    }
    for (UIView *sub in view.subviews) {
        SRLApplyShadowToHeaderButtonTree(sub, depth + 1);
    }
}

static void SRLApplyShadowsToThreadTitleView(UIView *titleView) {
    if (!titleView) return;
    Class cls = objc_getClass("MSGNavigationThreadViewTitleView");
    if (!cls || ![titleView isKindOfClass:cls]) return;

    SRLApplyReadableShadowToView((UIView *)SRLReadObjIvar(titleView, gTitleViewBackBtnOff), NO, nil);
    SRLApplyReadableShadowToView((UIView *)SRLReadObjIvar(titleView, gTitleViewAvatarOff), YES, nil);
    SRLApplyReadableShadowToView((UIView *)SRLReadObjIvar(titleView, gTitleViewTitleLblOff), NO, nil);
    SRLApplyReadableShadowToView((UIView *)SRLReadObjIvar(titleView, gTitleViewSubtitleLblOff), NO, nil);
    SRLApplyShadowToHeaderButtonTree((UIView *)SRLReadObjIvar(titleView, gTitleViewSubtitleStackOff), 0);
    SRLApplyShadowToHeaderButtonTree((UIView *)SRLReadObjIvar(titleView, gTitleViewBarBtnStackOff), 0);
}

static void SRLApplyShadowsToMDSNavBarView(UIView *barView) {
    if (!barView) return;
    Class cls = objc_getClass("MDSNavigationBarView");
    if (!cls || ![barView isKindOfClass:cls]) return;

    if (!barView.backgroundColor || !CGColorEqualToColor(barView.backgroundColor.CGColor, [UIColor clearColor].CGColor)) {
        barView.backgroundColor = [UIColor clearColor];
    }
    if (barView.opaque) barView.opaque = NO;

    SRLApplyShadowToHeaderButtonTree((UIView *)SRLReadObjIvar(barView, gNavBarViewBackItemOff), 0);
    SRLApplyShadowToHeaderButtonTree((UIView *)SRLReadObjIvar(barView, gNavBarViewLeftStackOff), 0);
    SRLApplyShadowToHeaderButtonTree((UIView *)SRLReadObjIvar(barView, gNavBarViewRightStackOff), 0);
    SRLApplyReadableShadowToView((UIView *)SRLReadObjIvar(barView, gNavBarViewTitleLabelOff), NO, nil);

    UIView *customTitle = (UIView *)SRLReadObjIvar(barView, gNavBarViewCustomTitleOff);
    if (customTitle) {
        Class titleViewCls = objc_getClass("MSGNavigationThreadViewTitleView");
        if (titleViewCls && [customTitle isKindOfClass:titleViewCls]) {
            SRLApplyShadowsToThreadTitleView(customTitle);
        } else {
            SRLApplyShadowToHeaderButtonTree(customTitle, 0);
        }
    }
}

static BOOL SRLIsThreadVC(id obj) {
    if (!obj) return NO;
    Class tvcCls = objc_getClass("MSGThreadViewController");
    return tvcCls != Nil && [obj isKindOfClass:tvcCls];
}

static BOOL SRLContainerChildIsThreadVC(id container) {
    if (!container) return NO;
    return SRLIsThreadVC(SRLReadObjIvar(container, gNavChildVC_Off));
}

static UINavigationBarAppearance *SRLTransparentNavBarAppearance(void) {
    static UINavigationBarAppearance *appearance = nil;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{
        appearance = [[UINavigationBarAppearance alloc] init];
        [appearance configureWithTransparentBackground];
        appearance.backgroundColor = [UIColor clearColor];
        appearance.backgroundEffect = nil;
        appearance.shadowColor = nil;
    });
    return appearance;
}

static void SRLHideBackdropView(UIView *view, BOOL clearBg) {
    if (!view || ![view isKindOfClass:[UIView class]]) return;
    if (!view.hidden) view.hidden = YES;
    if (view.alpha != 0.0) view.alpha = 0.0;
    if (view.userInteractionEnabled) view.userInteractionEnabled = NO;
    if (clearBg && (!view.backgroundColor || !CGColorEqualToColor(view.backgroundColor.CGColor, [UIColor clearColor].CGColor))) {
        view.backgroundColor = [UIColor clearColor];
    }
}

static void SRLApplyFullscreenToNavChildContainer(id container) {
    if (!SRLContainerChildIsThreadVC(container)) return;
    SRLHideBackdropView((UIView *)SRLReadObjIvar(container, gNavChildBlurViewOff), NO);
    SRLHideBackdropView((UIView *)SRLReadObjIvar(container, gNavChildColorOverlayOff), YES);
    SRLApplyShadowsToMDSNavBarView((UIView *)SRLReadObjIvar(container, gNavChildHorizontalBarOff));
}

static UIColor *SRLFindAttachedLeafTintInView(UIView *view, UIView *skipBtn, UIColor *superTint, int depth) {
    if (!view || view == skipBtn || depth > 4 || view.hidden || !view.window) return nil;
    if ([view isKindOfClass:[UIButton class]] || [view isKindOfClass:[UIImageView class]]) {
        UIColor *tc = view.tintColor;
        UITraitCollection *traits = view.traitCollection;
        if (tc && !SRLIsDefaultSystemBlue(tc, traits)) {
            if (!superTint) return tc;
            UIColor *rc = [tc resolvedColorWithTraitCollection:traits];
            UIColor *rs = [superTint resolvedColorWithTraitCollection:traits];
            if (!CGColorEqualToColor(rc.CGColor, rs.CGColor)) {
                return tc;
            }
        }
        return nil;
    }
    for (UIView *sub in view.subviews) {
        UIColor *found = SRLFindAttachedLeafTintInView(sub, skipBtn, superTint, depth + 1);
        if (found) return found;
    }
    return nil;
}

static UIColor *SRLFindAttachedSiblingTintColor(NSArray *views, UIView *skipBtn, UIColor *superTint) {
    if (![views isKindOfClass:[NSArray class]]) return nil;
    for (id v in views) {
        if (v == skipBtn || ![v isKindOfClass:[UIView class]]) continue;
        UIColor *found = SRLFindAttachedLeafTintInView((UIView *)v, skipBtn, superTint, 0);
        if (found) return found;
    }
    return nil;
}

static void SRLSyncThemeButtonVisuals(id vc, NSArray *siblingViews) {
    SRLChatThemeState *st = SRLGetChatThemeState(vc);
    if (!st || !st->button) return;
    [st->button srl_updateIconForDark:st->currentlyDark];

    // Never capture UIKit's default system blue before the button is attached to a window.
    if (!st->button.window) {
        st->button.tintColor = nil;
        return;
    }

    UIColor *superTint = st->button.superview.tintColor;
    UIColor *tint = SRLFindAttachedSiblingTintColor(siblingViews, st->button, superTint);
    if (!tint && st->button.superview) {
        tint = SRLFindAttachedSiblingTintColor(st->button.superview.subviews, st->button, superTint);
    }
    if (!tint && [vc isKindOfClass:[UIViewController class]]) {
        NSArray *rightItems = ((UIViewController *)vc).navigationItem.rightBarButtonItems;
        if ([rightItems count] > 0) {
            NSMutableArray *customViews = [NSMutableArray arrayWithCapacity:[rightItems count]];
            for (UIBarButtonItem *item in rightItems) {
                if (item.customView) [customViews addObject:item.customView];
            }
            tint = SRLFindAttachedSiblingTintColor(customViews, st->button, superTint);
        }
    }
    // Setting tintColor = nil lets UIKit natively inherit topTintColor from MDSNavigationBarView / UINavigationBar.
    st->button.tintColor = tint;
    SRLApplyReadableShadowToView(st->button, NO, st->button.tintColor);
}

static void SRLApplyFullscreenHeaderForThreadVC(id vc) {
    if (![vc isKindOfClass:[UIViewController class]] || !SRLIsThreadVC(vc)) return;
    UIViewController *vcObj = (UIViewController *)vc;
    if (vcObj.edgesForExtendedLayout != UIRectEdgeAll) {
        vcObj.edgesForExtendedLayout = UIRectEdgeAll;
    }
    if (!vcObj.extendedLayoutIncludesOpaqueBars) {
        vcObj.extendedLayoutIncludesOpaqueBars = YES;
    }

    UINavigationItem *navItem = vcObj.navigationItem;
    if (navItem && ![objc_getAssociatedObject(navItem, kSRLFullscreenNavItemKey) boolValue]) {
        objc_setAssociatedObject(navItem, kSRLFullscreenNavItemKey, @YES, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        UINavigationBarAppearance *app = SRLTransparentNavBarAppearance();
        navItem.standardAppearance = app;
        navItem.scrollEdgeAppearance = app;
        navItem.compactAppearance = app;
    }

    UIViewController *parent = vcObj.parentViewController;
    Class navChildCls = objc_getClass("MDSNavigationChildContainerViewController");
    if (navChildCls && [parent isKindOfClass:navChildCls]) {
        SRLApplyFullscreenToNavChildContainer(parent);
    } else if (vcObj.navigationController) {
        UINavigationController *nc = vcObj.navigationController;
        SEL apiSel = sel_registerName("mds_navigationBarAPI");
        if ([nc respondsToSelector:apiSel]) {
            id api = ((id (*)(id, SEL))objc_msgSend)(nc, apiSel);
            SEL getBlurSel = sel_registerName("disableBlurEffect");
            SEL setBlurSel = sel_registerName("setDisableBlurEffect:");
            if (api && [api respondsToSelector:setBlurSel]) {
                SRLChatThemeState *st = SRLGetChatThemeState(vc);
                if (st && !st->savedNavBarBlurState && [api respondsToSelector:getBlurSel]) {
                    st->prevNavBarBlurDisabled = ((BOOL (*)(id, SEL))objc_msgSend)(api, getBlurSel);
                    st->savedNavBarBlurState = YES;
                }
                ((void (*)(id, SEL, BOOL))objc_msgSend)(api, setBlurSel, YES);
            }
        }
        [nc.navigationBar setNeedsLayout];
        if (navItem.titleView) {
            SRLApplyShadowsToThreadTitleView(navItem.titleView);
        }
        for (UIBarButtonItem *item in navItem.leftBarButtonItems) {
            if (item.customView) SRLApplyShadowToHeaderButtonTree(item.customView, 0);
        }
        for (UIBarButtonItem *item in navItem.rightBarButtonItems) {
            if (item.customView) SRLApplyShadowToHeaderButtonTree(item.customView, 0);
        }
    }

    if (navItem.titleView) {
        SRLApplyShadowsToThreadTitleView(navItem.titleView);
    }
    SRLSyncThemeButtonVisuals(vc, nil);
}

static void SRLReapplyChatThemeForVC(id vc) {
    if (!vc || gInApplyThemeReentry) return;
    SRLChatThemeState *st = SRLGetChatThemeState(vc);
    id themeMgr = SRLReadObjIvar(vc, gThreadVCThemeManagerOff);
    id threadView = SRLReadObjIvar(vc, gThreadVCThreadViewOff);
    id navBarMgr = SRLReadObjIvar(vc, gThreadVCNavBarManagerOff);
    id baseAppTheme = st ? st->lastOriginalAppTheme : nil;
    if (!themeMgr || !threadView || !baseAppTheme) return;

    // Clear MSGThreadViewThemeManager caches so applyThemeUpdate: always re-applies navBar + subviews.
    if (gThemeMgrCacheKeyOff >= 0) {
        id *slot = (id *)((uint8_t *)themeMgr + gThemeMgrCacheKeyOff);
        id old = *slot;
        if (old) {
            *slot = nil;
            [old release];
        }
    }
    if (gThemeMgrNavBarSetOff >= 0) {
        *(BOOL *)((uint8_t *)themeMgr + gThemeMgrNavBarSetOff) = NO;
    }

    // Force MSGThreadThemeBackgroundView to reload the light/dark wallpaper variant even if themeFbid matches.
    id bgView = SRLReadObjIvar(threadView, gThreadViewBgViewOff);
    if (bgView && gBgViewForceUpdateOff >= 0) {
        Class bgCls = objc_getClass("MSGThreadThemeBackgroundView");
        if (bgCls && [bgView isKindOfClass:bgCls]) {
            *(BOOL *)((uint8_t *)bgView + gBgViewForceUpdateOff) = YES;
        }
    }

    id titleViewItem = nil;
    if (navBarMgr) {
        SEL loaderSel = sel_registerName("titleViewRendererLoader");
        if ([navBarMgr respondsToSelector:loaderSel]) {
            id loader = ((id (*)(id, SEL))objc_msgSend)(navBarMgr, loaderSel);
            SEL itemSel = sel_registerName("item");
            if (loader && [loader respondsToSelector:itemSel]) {
                titleViewItem = ((id (*)(id, SEL))objc_msgSend)(loader, itemSel);
            }
        }
    }

    SEL applySel = sel_registerName("applyThemeUpdate:threadView:titleViewLoaderItem:sideswipePillView:viewController:");
    if ([themeMgr respondsToSelector:applySel]) {
        ((void (*)(id, SEL, id, id, id, id, id))objc_msgSend)(
            themeMgr, applySel,
            baseAppTheme, threadView, titleViewItem, nil, vc
        );
    }

    if ([vc isKindOfClass:[UIViewController class]]) {
        [(UIViewController *)vc setNeedsStatusBarAppearanceUpdate];
    }

    // Sync button tint on next runloop tick once sibling nav bar buttons finish applying MDSTheme colors.
    dispatch_async(dispatch_get_main_queue(), ^{
        SRLSyncThemeButtonVisuals(vc, nil);
    });
}

static void SRLToggleChatThemeForVC(id vc) {
    SRLChatThemeState *st = SRLGetChatThemeState(vc);
    if (!st) return;
    NSInteger newMode = st->currentlyDark ? 1 : 2;
    SRLSaveChatThemeModeForKey(SRLThreadKeyStringForVC(vc), newMode);

    UIImpactFeedbackGenerator *haptic = [[UIImpactFeedbackGenerator alloc] initWithStyle:UIImpactFeedbackStyleLight];
    [haptic impactOccurred];
    [haptic release];

    SRLReapplyChatThemeForVC(vc);
}

static void SRLResetChatThemeForVC(id vc) {
    SRLSaveChatThemeModeForKey(SRLThreadKeyStringForVC(vc), 0);

    UIImpactFeedbackGenerator *haptic = [[UIImpactFeedbackGenerator alloc] initWithStyle:UIImpactFeedbackStyleMedium];
    [haptic impactOccurred];
    [haptic release];

    SRLReapplyChatThemeForVC(vc);
}

static void SRLForceDarkKeyboardInView(UIView *view, int depth) {
    if (!view || depth > 10) return;
    if ([view isKindOfClass:[UITextView class]]) {
        UITextView *tv = (UITextView *)view;
        if (tv.keyboardAppearance != UIKeyboardAppearanceDark) {
            tv.keyboardAppearance = UIKeyboardAppearanceDark;
            if ([tv isFirstResponder]) {
                [tv reloadInputViews];
            }
        }
    } else if ([view isKindOfClass:[UITextField class]]) {
        UITextField *tf = (UITextField *)view;
        if (tf.keyboardAppearance != UIKeyboardAppearanceDark) {
            tf.keyboardAppearance = UIKeyboardAppearanceDark;
            if ([tf isFirstResponder]) {
                [tf reloadInputViews];
            }
        }
    }
    for (UIView *sub in view.subviews) {
        SRLForceDarkKeyboardInView(sub, depth + 1);
    }
}

static NSInteger hook_threadThemeKeyboardAppearance(id self, SEL _cmd) {
    (void)self;
    (void)_cmd;
    // Keep the chat composer keyboard dark even when the chat theme is switched to Light.
    return UIKeyboardAppearanceDark;
}

static void hook_applyThemeUpdate(
    id self, SEL _cmd,
    id appTheme, id threadView, id titleViewLoaderItem, id sideswipePillView, id viewController
) {
    SRLCacheMDSThemeIfKnown(appTheme);

    id effectiveAppTheme = appTheme;
    NSInteger mode = 0;
    if (viewController) {
        SRLChatThemeState *st = SRLGetChatThemeState(viewController);
        if (st && appTheme && st->lastOriginalAppTheme != appTheme) {
            [st->lastOriginalAppTheme release];
            st->lastOriginalAppTheme = [appTheme retain];
        }
        mode = SRLSavedChatThemeModeForKey(SRLThreadKeyStringForVC(viewController));
        if (mode == 1 || mode == 2) {
            effectiveAppTheme = SRLResolveMDSTheme(mode, appTheme);
        }
        BOOL isDark = (SRLMDSThemeOption(effectiveAppTheme) == 1);
        if (st) {
            st->currentlyDark = isDark;
        }
        if ([viewController isKindOfClass:[UIViewController class]] && !gInApplyThemeReentry) {
            UIUserInterfaceStyle desiredStyle = (mode == 2) ? UIUserInterfaceStyleDark
                : ((mode == 1) ? UIUserInterfaceStyleLight : UIUserInterfaceStyleUnspecified);
            UIViewController *vcObj = (UIViewController *)viewController;
            if (vcObj.overrideUserInterfaceStyle != desiredStyle) {
                gInApplyThemeReentry = YES;
                vcObj.overrideUserInterfaceStyle = desiredStyle;
                gInApplyThemeReentry = NO;
            }
        }
    }

    gInApplyThemeReentry = YES;
    gOrigApplyThemeUpdate(self, _cmd, effectiveAppTheme, threadView, titleViewLoaderItem, sideswipePillView, viewController);
    gInApplyThemeReentry = NO;

    if (threadView) {
        SEL compSel = sel_registerName("composerView");
        if ([threadView respondsToSelector:compSel]) {
            id compView = ((id (*)(id, SEL))objc_msgSend)(threadView, compSel);
            if ([compView isKindOfClass:[UIView class]]) {
                SRLForceDarkKeyboardInView((UIView *)compView, 0);
            }
        }
    }

    if (viewController) {
        SRLApplyFullscreenHeaderForThreadVC(viewController);
        dispatch_async(dispatch_get_main_queue(), ^{
            SRLApplyFullscreenHeaderForThreadVC(viewController);
        });
    }
}

static void hook_navChildViewDidLayout(id self, SEL _cmd) {
    gOrigNavChildViewDidLayout(self, _cmd);
    if (SRLContainerChildIsThreadVC(self)) {
        SRLApplyFullscreenToNavChildContainer(self);
    }
}

static void hook_navChildSetBlurHidden(id self, SEL _cmd, BOOL hidden) {
    BOOL isChat = SRLContainerChildIsThreadVC(self);
    gOrigNavChildSetBlurHidden(self, _cmd, isChat ? YES : hidden);
    if (isChat) {
        SRLApplyFullscreenToNavChildContainer(self);
    }
}

static void hook_navChildRefreshStyle(id self, SEL _cmd) {
    gOrigNavChildRefreshStyle(self, _cmd);
    if (SRLContainerChildIsThreadVC(self)) {
        SRLApplyFullscreenToNavChildContainer(self);
        dispatch_async(dispatch_get_main_queue(), ^{
            if (SRLContainerChildIsThreadVC(self)) {
                SRLApplyFullscreenToNavChildContainer(self);
            }
        });
    }
}

static void hook_mdsNavBarLayoutSubviews(id self, SEL _cmd) {
    gOrigMDSNavBarLayoutSubviews(self, _cmd);
    if (![self isKindOfClass:[UINavigationBar class]]) return;
    UINavigationBar *bar = (UINavigationBar *)self;
    BOOL isChat = [objc_getAssociatedObject(bar.topItem, kSRLFullscreenNavItemKey) boolValue];
    BOOL didHidBefore = [objc_getAssociatedObject(bar, kSRLNavBarHidBgKey) boolValue];
    if (!isChat && !didHidBefore) return;

    Class titleViewCls = objc_getClass("MSGNavigationThreadViewTitleView");
    BOOL restoredAny = NO;
    for (UIView *sub in bar.subviews) {
        NSString *clsName = NSStringFromClass([sub class]);
        if ([clsName rangeOfString:@"BarBackground"].location != NSNotFound) {
            if (isChat) {
                SRLHideBackdropView(sub, YES);
            } else {
                sub.hidden = NO;
                sub.alpha = 1.0;
                restoredAny = YES;
            }
        } else if (isChat) {
            if (titleViewCls && [sub isKindOfClass:titleViewCls]) {
                SRLApplyShadowsToThreadTitleView(sub);
            } else {
                SRLApplyShadowToHeaderButtonTree(sub, 0);
            }
        }
    }
    if (isChat) {
        objc_setAssociatedObject(bar, kSRLNavBarHidBgKey, @YES, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    } else if (restoredAny) {
        objc_setAssociatedObject(bar, kSRLNavBarHidBgKey, nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    }
}

static NSHashTable *SRLVisibleThreads;
static NSUInteger SRLAccentRevision;
static char SRLThreadRevisionKey, SRLComposerRevisionKey, SRLSendStyleKey;
static void hook_threadVCViewWillAppear(id self, SEL _cmd, BOOL animated) {
    gOrigThreadVCViewWillAppear(self, _cmd, animated);
    if (!SRLVisibleThreads) SRLVisibleThreads = [[NSHashTable weakObjectsHashTable] retain];
    [SRLVisibleThreads addObject:self];
    if ([objc_getAssociatedObject(self, &SRLThreadRevisionKey) unsignedIntegerValue] != SRLAccentRevision) {
        objc_setAssociatedObject(self, &SRLThreadRevisionKey, @(SRLAccentRevision), OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        SRLReapplyChatThemeForVC(self);
    }
    SRLApplyFullscreenHeaderForThreadVC(self);
}

static void hook_threadVCViewDidLayout(id self, SEL _cmd) {
    gOrigThreadVCViewDidLayout(self, _cmd);
    SRLApplyFullscreenHeaderForThreadVC(self);
}

static void hook_threadVCViewWillDisappear(id self, SEL _cmd, BOOL animated) {
    [SRLVisibleThreads removeObject:self];
    gOrigThreadVCViewWillDisappear(self, _cmd, animated);
    SRLChatThemeState *st = SRLGetChatThemeState(self);
    if (!st || !st->savedNavBarBlurState || ![self isKindOfClass:[UIViewController class]]) return;

    UINavigationController *nc = ((UIViewController *)self).navigationController;
    UIViewController *topVC = nc.topViewController;
    if (!topVC) return;
    Class navChildCls = objc_getClass("MDSNavigationChildContainerViewController");
    BOOL topIsThread = (navChildCls && [topVC isKindOfClass:navChildCls])
        ? SRLContainerChildIsThreadVC(topVC)
        : SRLIsThreadVC(topVC);
    if (!topIsThread) {
        SEL apiSel = sel_registerName("mds_navigationBarAPI");
        SEL setBlurSel = sel_registerName("setDisableBlurEffect:");
        if ([nc respondsToSelector:apiSel]) {
            id api = ((id (*)(id, SEL))objc_msgSend)(nc, apiSel);
            if (api && [api respondsToSelector:setBlurSel]) {
                ((void (*)(id, SEL, BOOL))objc_msgSend)(api, setBlurSel, st->prevNavBarBlurDisabled);
            }
        }
        st->savedNavBarBlurState = NO;
    }
}

static void hook_titleViewLayoutSubviews(id self, SEL _cmd) {
    gOrigTitleViewLayoutSubviews(self, _cmd);
    SRLApplyShadowsToThreadTitleView((UIView *)self);
}

static id SRLFindThreadVCForView(UIView *view);

static void hook_titleViewTintDidChange(id self, SEL _cmd) {
    gOrigTitleViewTintDidChange(self, _cmd);
    SRLApplyShadowsToThreadTitleView((UIView *)self);
    id vc = SRLFindThreadVCForView((UIView *)self);
    if (vc) {
        SRLSyncThemeButtonVisuals(vc, nil);
    }
}

static void hook_updateRightBarButtonItems(id self, SEL _cmd) {
    id prev = gActiveNavBarThreadVC;
    SEL delSel = sel_registerName("delegate");
    if ([self respondsToSelector:delSel]) {
        gActiveNavBarThreadVC = ((id (*)(id, SEL))objc_msgSend)(self, delSel);
    }
    gOrigUpdateRightBarButtonItems(self, _cmd);
    gActiveNavBarThreadVC = prev;
}

static NSArray *SRLInjectThemeButtonIntoViews(NSArray *views, id vc) {
    if (!vc || ![views isKindOfClass:[NSArray class]] || [views count] == 0) return views;
    Class tvcCls = objc_getClass("MSGThreadViewController");
    if (!tvcCls || ![vc isKindOfClass:tvcCls]) return views;

    SRLChatThemeButton *btn = SRLGetOrCreateThemeButton(vc);
    if (!btn) return views;
    SRLSyncThemeButtonVisuals(vc, views);
    if ([views containsObject:btn]) return views;

    NSMutableArray *aug = [NSMutableArray arrayWithCapacity:[views count] + 1];
    [aug addObject:btn];
    [aug addObjectsFromArray:views];
    return aug;
}

static void hook_forwardRightBarButtonViews(id self, SEL _cmd, id views) {
    id vc = nil;
    SEL delSel = sel_registerName("delegate");
    if ([self respondsToSelector:delSel]) {
        vc = ((id (*)(id, SEL))objc_msgSend)(self, delSel);
    }
    NSArray *outViews = SRLInjectThemeButtonIntoViews((NSArray *)views, vc);
    gOrigForwardRightBarButtonViews(self, _cmd, outViews);
}

static id SRLFindThreadVCForView(UIView *view) {
    Class tvcCls = objc_getClass("MSGThreadViewController");
    if (!tvcCls) return nil;
    UIResponder *r = view;
    while (r) {
        if ([r isKindOfClass:tvcCls]) return r;
        r = [r nextResponder];
    }
    return nil;
}

static void hook_setRightBarButtonsToView(id self, SEL _cmd, id buttons, id titleView) {
    id vc = gActiveNavBarThreadVC;
    Class tvcCls = objc_getClass("MSGThreadViewController");
    if (!vc || (tvcCls && ![vc isKindOfClass:tvcCls])) {
        if ([titleView isKindOfClass:[UIView class]]) {
            vc = SRLFindThreadVCForView((UIView *)titleView);
        }
    }
    NSArray *outButtons = SRLInjectThemeButtonIntoViews((NSArray *)buttons, vc);
    gOrigSetRightBarButtonsToView(self, _cmd, outButtons, titleView);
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
static os_unfair_lock gInstallLock = OS_UNFAIR_LOCK_INIT;
static BOOL gChatInstalled         = NO;

static void SRLInstallChatHooksLocked(void) {
    Class mlvcCls = objc_getClass("MSGMessageListViewController");
    if (!mlvcCls) return;
    gChatInstalled = YES;

    Ivar iv;
    if ((iv = class_getInstanceVariable(mlvcCls, "_disableReadReceipts"))) gDisableReadReceiptsOff = ivar_getOffset(iv);
    if ((iv = class_getInstanceVariable(mlvcCls, "_scrollTarget")))        gScrollTargetOff        = ivar_getOffset(iv);
    if ((iv = class_getInstanceVariable(mlvcCls, "_messageIslandId")))     gMessageIslandIdOff     = ivar_getOffset(iv);
    if ((iv = class_getInstanceVariable(mlvcCls, "_collectionView")))      gCollectionViewOff      = ivar_getOffset(iv);
    if ((iv = class_getInstanceVariable(mlvcCls, "_layout")))              gLayoutOff              = ivar_getOffset(iv);

    Class tvcCls = objc_getClass("MSGThreadViewController");
    if (tvcCls) {
        if ((iv = class_getInstanceVariable(tvcCls, "_messageListViewController"))) gThreadVCMsgListOff      = ivar_getOffset(iv);
        if ((iv = class_getInstanceVariable(tvcCls, "_threadView")))                gThreadVCThreadViewOff   = ivar_getOffset(iv);
        if ((iv = class_getInstanceVariable(tvcCls, "_navBarManager")))             gThreadVCNavBarManagerOff = ivar_getOffset(iv);
        if ((iv = class_getInstanceVariable(tvcCls, "_themeManager")))              gThreadVCThemeManagerOff = ivar_getOffset(iv);
        if ((iv = class_getInstanceVariable(tvcCls, "_threadQueryKey")))            gThreadVCThreadQueryKeyOff = ivar_getOffset(iv);
    }

    Class tvCls = objc_getClass("MSGThreadView");
    if (tvCls && (iv = class_getInstanceVariable(tvCls, "_backgroundView"))) {
        gThreadViewBgViewOff = ivar_getOffset(iv);
    }

    Class bgCls = objc_getClass("MSGThreadThemeBackgroundView");
    if (bgCls && (iv = class_getInstanceVariable(bgCls, "_themeForceUpdate"))) {
        gBgViewForceUpdateOff = ivar_getOffset(iv);
    }

    Class tmCls = objc_getClass("MSGThreadViewThemeManager");
    if (tmCls) {
        if ((iv = class_getInstanceVariable(tmCls, "_themeCacheKey")))         gThemeMgrCacheKeyOff = ivar_getOffset(iv);
        if ((iv = class_getInstanceVariable(tmCls, "_navigationBarThemeSet"))) gThemeMgrNavBarSetOff = ivar_getOffset(iv);
    }

    Class msgThemeCls = objc_getClass("MSGThreadTheme");
    if (msgThemeCls && (iv = class_getInstanceVariable(msgThemeCls, "_appTheme"))) {
        gMSGThreadThemeAppThemeOff = ivar_getOffset(iv);
    }

    Class navChildCls = objc_getClass("MDSNavigationChildContainerViewController");
    if (navChildCls) {
        if ((iv = class_getInstanceVariable(navChildCls, "_blurView")))            gNavChildBlurViewOff = ivar_getOffset(iv);
        if ((iv = class_getInstanceVariable(navChildCls, "_colorOverlayView")))    gNavChildColorOverlayOff = ivar_getOffset(iv);
        if ((iv = class_getInstanceVariable(navChildCls, "_childViewController"))) gNavChildVC_Off = ivar_getOffset(iv);
        if ((iv = class_getInstanceVariable(navChildCls, "_horizontalBar")))       gNavChildHorizontalBarOff = ivar_getOffset(iv);
    }

    Class navBarViewCls = objc_getClass("MDSNavigationBarView");
    if (navBarViewCls) {
        if ((iv = class_getInstanceVariable(navBarViewCls, "_backBarButtonItemView")))   gNavBarViewBackItemOff = ivar_getOffset(iv);
        if ((iv = class_getInstanceVariable(navBarViewCls, "_leftBarButtonItemsStack"))) gNavBarViewLeftStackOff = ivar_getOffset(iv);
        if ((iv = class_getInstanceVariable(navBarViewCls, "_rightBarButtonItemsStack"))) gNavBarViewRightStackOff = ivar_getOffset(iv);
        if ((iv = class_getInstanceVariable(navBarViewCls, "_customTitleView")))         gNavBarViewCustomTitleOff = ivar_getOffset(iv);
        if ((iv = class_getInstanceVariable(navBarViewCls, "_titleLabel")))              gNavBarViewTitleLabelOff = ivar_getOffset(iv);
    }

    Class titleViewCls = objc_getClass("MSGNavigationThreadViewTitleView");
    if (titleViewCls) {
        if ((iv = class_getInstanceVariable(titleViewCls, "_backButton")))         gTitleViewBackBtnOff = ivar_getOffset(iv);
        if ((iv = class_getInstanceVariable(titleViewCls, "_avatarView")))         gTitleViewAvatarOff = ivar_getOffset(iv);
        if ((iv = class_getInstanceVariable(titleViewCls, "_titleLabel")))         gTitleViewTitleLblOff = ivar_getOffset(iv);
        if ((iv = class_getInstanceVariable(titleViewCls, "_subtitleLabel")))      gTitleViewSubtitleLblOff = ivar_getOffset(iv);
        if ((iv = class_getInstanceVariable(titleViewCls, "_subtitleLabelView")))  gTitleViewSubtitleStackOff = ivar_getOffset(iv);
        if ((iv = class_getInstanceVariable(titleViewCls, "_barButtonStackView"))) gTitleViewBarBtnStackOff = ivar_getOffset(iv);
    }

    // shortcut: 32-arg designated init selector is pinned to Messenger 591 / Facebook 588, upgrade when targeting a newer IPA.
    const char *initSel =
        "initWithMailbox:threadQueryKey:threadModel:threadEntryPoint:participants:threadTheme:"
        "capabilities:threadViewModelMap:mediaManager:mediaUploadHandler:backgroundTaskManager:"
        "messageSource:threadSessionIdentifier:initialMessageId:disableReadReceipts:"
        "metricContextsContainer:platformFoAContext:isOmnipickerPreview:parentViewHeight:"
        "attributionIDV2:composerSendBlock:composerFillBlock:minPrimarySortKeyLimit:"
        "maxPrimarySortKeyLimit:hideNullStateHeader:shouldHideIcebreakerOnLaunch:"
        "shouldHideMessagingLoadingIndicator:minMessageTimestampMsFilter:threadNavigationData:"
        "analyticsModule:shouldDisableInitialMessageReply:jumpToOldestUnread:";

    SRLReplaceMethod(mlvcCls, initSel, (IMP)hook_initMLVC, (void **)&gOrigInitMLVC);
    SRLReplaceMethod(mlvcCls, "viewDidLoad", (IMP)hook_viewDidLoad, (void **)&gOrigViewDidLoad);
    SRLReplaceMethod(mlvcCls, "viewWillAppear:", (IMP)hook_viewWillAppear, (void **)&gOrigViewWillAppear);
    SRLReplaceMethod(mlvcCls, "viewDidAppear:", (IMP)hook_viewDidAppear, (void **)&gOrigViewDidAppear);
    SRLReplaceMethod(mlvcCls, "setThreadModel:", (IMP)hook_setThreadModel, (void **)&gOrigSetThreadModel);
    SRLReplaceMethod(mlvcCls, "_handleApplicationDidBecomeActive:", (IMP)hook_didBecomeActive, (void **)&gOrigDidBecomeActive);
    SRLReplaceMethod(mlvcCls, "_handleWindowDidBecomeHidden:", (IMP)hook_windowHidden, (void **)&gOrigWindowHidden);
    SRLReplaceMethod(mlvcCls, "_listDidUpdateWithOldViewModels:newViewModels:diffingResult:", (IMP)hook_listDidUpdate, (void **)&gOrigListDidUpdate);
    SRLReplaceMethod(mlvcCls, "scrollViewWillBeginDragging:", (IMP)hook_willBeginDragging, (void **)&gOrigWillBeginDragging);

    Class layoutCls = objc_getClass("MSGMessageListCollectionViewLayout");
    SRLReplaceMethod(layoutCls, "setFirstLayoutAnchorTopVisibleItemIndex:", (IMP)hook_setFirstLayoutAnchor, (void **)&gOrigSetFirstLayoutAnchor);

    Class pluginCls = objc_getClass("MSGThreadViewUserScopedPlugin");
    SRLReplaceMethod(pluginCls, "MSGThreadViewControllerProvider_MSGShowThreadViewControllerInstance:", (IMP)hook_showThreadInstance, (void **)&gOrigShowThreadInstance);

    SRLReplaceMethod(tmCls, "applyThemeUpdate:threadView:titleViewLoaderItem:sideswipePillView:viewController:", (IMP)hook_applyThemeUpdate, (void **)&gOrigApplyThemeUpdate);
    SRLReplaceMethod(msgThemeCls, "_keyboardAppearance", (IMP)hook_threadThemeKeyboardAppearance, (void **)&gOrigThreadThemeKeyboardAppearance);

    Class navBarMgrCls = objc_getClass("MSGThreadViewNavBarManager");
    SRLReplaceMethod(navBarMgrCls, "updateRightBarButtonItems", (IMP)hook_updateRightBarButtonItems, (void **)&gOrigUpdateRightBarButtonItems);
    SRLReplaceMethod(navBarMgrCls, "_forwardRightBarButtonViews:", (IMP)hook_forwardRightBarButtonViews, (void **)&gOrigForwardRightBarButtonViews);

    Class titleRendererCls = objc_getClass("MSGThreadNavigationTitleViewDefaultRenderer");
    SRLReplaceMethod(titleRendererCls, "setRightBarButtons:toView:", (IMP)hook_setRightBarButtonsToView, (void **)&gOrigSetRightBarButtonsToView);

    SRLReplaceMethod(navChildCls, "viewDidLayoutSubviews", (IMP)hook_navChildViewDidLayout, (void **)&gOrigNavChildViewDidLayout);
    SRLReplaceMethod(navChildCls, "setNavigationBarBlurViewHidden:", (IMP)hook_navChildSetBlurHidden, (void **)&gOrigNavChildSetBlurHidden);
    SRLReplaceMethod(navChildCls, "refreshCurrentNavigationItemStyleConfiguration", (IMP)hook_navChildRefreshStyle, (void **)&gOrigNavChildRefreshStyle);

    Class mdsNavBarCls = objc_getClass("MDSNavigationBar");
    SRLReplaceMethod(mdsNavBarCls, "layoutSubviews", (IMP)hook_mdsNavBarLayoutSubviews, (void **)&gOrigMDSNavBarLayoutSubviews);

    SRLReplaceMethod(tvcCls, "viewWillAppear:", (IMP)hook_threadVCViewWillAppear, (void **)&gOrigThreadVCViewWillAppear);
    SRLReplaceMethod(tvcCls, "viewDidLayoutSubviews", (IMP)hook_threadVCViewDidLayout, (void **)&gOrigThreadVCViewDidLayout);
    SRLReplaceMethod(tvcCls, "viewWillDisappear:", (IMP)hook_threadVCViewWillDisappear, (void **)&gOrigThreadVCViewWillDisappear);

    SRLReplaceMethod(titleViewCls, "layoutSubviews", (IMP)hook_titleViewLayoutSubviews, (void **)&gOrigTitleViewLayoutSubviews);
    SRLReplaceMethod(titleViewCls, "tintColorDidChange", (IMP)hook_titleViewTintDidChange, (void **)&gOrigTitleViewTintDidChange);
}

// Messenger 591: the field decoration is separate from the editable text,
// and the composer bar has its own blur above the keyboard backdrop.
static UIView *SRLComposerSubview(id owner, const char *name) {
    if (!owner) return nil;
    Ivar iv = class_getInstanceVariable(object_getClass(owner), name);
    if (!iv || ivar_getTypeEncoding(iv)[0] != '@') return nil;
    id value = object_getIvar(owner, iv);
    return [value isKindOfClass:UIView.class] ? value : nil;
}

static void SRLClearComposerFill(UIView *view) {
    if (!view) return;
    if (view.opaque) view.opaque = NO;
    if (view.backgroundColor && CGColorGetAlpha(view.backgroundColor.CGColor) > 0)
        view.backgroundColor = UIColor.clearColor;
}

static void SRLClearComposerBar(UIView *bar) {
    if (!bar) return;
    SRLClearComposerFill(bar);
    SRLClearComposerFill(SRLComposerSubview(bar, "_composerStackView"));
    SRLClearComposerFill(SRLComposerSubview(bar, "_composerBarStackView"));
    UIView *blur = SRLComposerSubview(bar, "_composerBarBlurBackgroundView");
    if (blur && blur.alpha != 0) blur.alpha = 0;
    // Preserve the native capsule and text-field decoration. Only suppress
    // the full-width backdrop behind the composer row.
    UIView *backdrop = SRLComposerSubview(bar, "_topBackgroundView");
    if (bar.bounds.size.width > 0 && backdrop.bounds.size.width >= bar.bounds.size.width * 0.95)
        SRLClearComposerFill(backdrop);
}

static NSHashTable *SRLComposers;
static void SRLRefreshComposerAccent(id controller);
static char SRLBackdropRequested;
static void (*gComposerLayout)(id, SEL);
static void (*gComposerStackLayout)(id, SEL);
static void SRLComposerLayout(id controller, SEL cmd) {
    gComposerLayout(controller, cmd);
    UIView *bar = SRLComposerSubview(controller, "_composerView");
    if (!bar) return;
    if (!SRLComposers) SRLComposers = [[NSHashTable weakObjectsHashTable] retain];
    if (![SRLComposers containsObject:controller]) [SRLComposers addObject:controller];
    if ([objc_getAssociatedObject(controller, &SRLComposerRevisionKey) unsignedIntegerValue] != SRLAccentRevision)
        SRLRefreshComposerAccent(controller);
    SEL hide = sel_registerName("setComposerBackgroundHidden:");
    if (!objc_getAssociatedObject(bar, &SRLBackdropRequested) && [controller respondsToSelector:hide]) {
        objc_setAssociatedObject(bar, &SRLBackdropRequested, @YES, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        ((void (*)(id, SEL, BOOL))objc_msgSend)(controller, hide, YES);
    }
    SRLClearComposerBar(bar);
}

static void SRLComposerStackLayout(id bar, SEL cmd) {
    gComposerStackLayout(bar, cmd);
    SRLClearComposerBar(bar);
}

static VoidObjIMP gComposerDidChange = NULL;
static void SRLComposerDidChange(id controller, SEL cmd, id input);

static id (*SRLNativeThreadPalette)(id, SEL);
static id SRLThreadPalette(id theme, SEL cmd);
static NSInteger SRLSelectedAccent(void);
static UIColor *SRLAccentColor(NSInteger row);
static id (*SRLNativeButtonTint)(id, SEL, id);
static id (*SRLNativeSendFill)(id, SEL, NSInteger);
static id (*SRLNativeSendInk)(id, SEL, NSInteger);
static void (*SRLNativeIconUpdate)(id, SEL, id, id, id);
static void (*SRLNativeSendUpdate)(id, SEL, id, NSInteger);

// Never infer a default theme from its RGB value or from the last open chat.
static BOOL SRLUsesDefaultChrome(id theme) {
    if (![theme isKindOfClass:objc_getClass("LSThreadTheme")]) return NO;
    Ivar flag = class_getInstanceVariable(object_getClass(theme), "_defaultChromeAccentEligible");
    if (!flag || strcmp(ivar_getTypeEncoding(flag), "B")) return NO;
    BOOL eligible = NO;
    memcpy(&eligible, (const uint8_t *)theme + ivar_getOffset(flag), sizeof(eligible));
    SEL custom = sel_registerName("hasCustomizedBackground");
    return eligible && [theme respondsToSelector:custom] &&
        !((BOOL (*)(id, SEL))objc_msgSend)(theme, custom);
}

static NSInteger SRLComposerAccentRow(id controller) {
    NSInteger row = SRLSelectedAccent();
    SEL getTheme = sel_registerName("threadTheme");
    if (row < 0 || ![controller respondsToSelector:getTheme]) return -1;
    id theme = ((id (*)(id, SEL))objc_msgSend)(controller, getTheme);
    return SRLUsesDefaultChrome(theme) ? row : -1;
}

static void SRLUpdateComposerIcon(id self, SEL cmd, id button, id accent, id gradient) {
    if (NSThread.isMainThread && (!accent || [accent isKindOfClass:UIColor.class])) {
        for (id controller in SRLComposers.allObjects) {
            Ivar iv = class_getInstanceVariable(object_getClass(controller), "_gradientIconMasker");
            if (!iv || ivar_getTypeEncoding(iv)[0] != '@' || object_getIvar(controller, iv) != self) continue;
            NSInteger row = SRLComposerAccentRow(controller);
            if (row >= 0) {
                accent = SRLAccentColor(row);
                gradient = nil;
            }
            break;
        }
    }
    SRLNativeIconUpdate(self, cmd, button, accent, gradient);
}

static void SRLUpdateSendButton(id self, SEL cmd, id button, NSInteger style) {
    if (button && button == SRLComposerSubview(self, "_sendButton"))
        objc_setAssociatedObject(button, &SRLSendStyleKey, @(style), OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    SRLNativeSendUpdate(self, cmd, button, style);
}

static void SRLRefreshComposerAccent(id controller) {
    // Mark before invoking UIKit: the refresh can synchronously trigger layout.
    objc_setAssociatedObject(controller, &SRLComposerRevisionKey, @(SRLAccentRevision), OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    SEL refresh = sel_registerName("_updateBarButtonsItemColors");
    if ([controller respondsToSelector:refresh])
        ((void (*)(id, SEL))objc_msgSend)(controller, refresh);
    UIView *send = SRLComposerSubview(controller, "_sendButton");
    NSNumber *style = send ? objc_getAssociatedObject(send, &SRLSendStyleKey) : nil;
    if (style && SRLNativeSendUpdate)
        SRLNativeSendUpdate(controller, sel_registerName("_updateSendBarButton:withStyle:"), send, style.integerValue);
}

static UIColor *SRLComposerAccent(id controller, id native) {
    if (![native isKindOfClass:UIColor.class] || CGColorGetAlpha([native CGColor]) == 0) return nil;
    NSInteger row = SRLComposerAccentRow(controller);
    return row < 0 ? nil : SRLAccentColor(row);
}

static id SRLButtonTint(id self, SEL cmd, id button) {
    id native = SRLNativeButtonTint(self, cmd, button);
    if (button == SRLComposerSubview(self, "_sendButton")) return native;
    return SRLComposerAccent(self, native) ?: native;
}

static id SRLSendFill(id self, SEL cmd, NSInteger style) {
    id native = SRLNativeSendFill(self, cmd, style);
    return SRLComposerAccent(self, native) ?: native;
}

static id SRLSendInk(id self, SEL cmd, NSInteger style) {
    id native = SRLNativeSendInk(self, cmd, style);
    UIColor *accent = SRLComposerAccent(self, native);
    if (!SRLNativeSendFill || !accent) return native;
    UIColor *fill = SRLComposerAccent(self, SRLNativeSendFill(self,
        sel_registerName("_sendBarButtonBackgroundColorForStyle:"), style));
    if (!fill) return accent;
    CGFloat r = 0, g = 0, b = 0;
    if (![fill getRed:&r green:&g blue:&b alpha:NULL]) return native;
    return (0.299*r + 0.587*g + 0.114*b > 0.55) ? UIColor.blackColor : UIColor.whiteColor;
}

static void SRLInstallComposerColor(Class cls, const char *name, const char *encoding,
                                    IMP replacement, void **original) {
    if (!cls || *original) return;
    SEL sel = sel_registerName(name);
    Method m = class_getInstanceMethod(cls, sel);
    if (m && m != class_getInstanceMethod(class_getSuperclass(cls), sel) &&
        !strcmp(method_getTypeEncoding(m), encoding))
        SRLReplaceMethod(cls, name, replacement, original);
}

static void SRLInstallLocalPinFallback(void);
static void SRLInstallHooksIfReady(void) {
    os_unfair_lock_lock(&gInstallLock);
    SRLInstallLocalPinFallback();
    Class composer = objc_getClass("LSComposerViewController");
    SRLInstallComposerColor(objc_getClass("LSComposerGradientIconMasker"),
                            "_updateButton:accentColor:gradientImage:", "v40@0:8@16@24@32",
                            (IMP)SRLUpdateComposerIcon, (void **)&SRLNativeIconUpdate);
    SRLInstallComposerColor(composer, "_updateSendBarButton:withStyle:", "v32@0:8@16q24",
                            (IMP)SRLUpdateSendButton, (void **)&SRLNativeSendUpdate);
    SRLInstallComposerColor(composer, "_getTintColorForButton:", "@24@0:8@16",
                            (IMP)SRLButtonTint, (void **)&SRLNativeButtonTint);
    SRLInstallComposerColor(composer, "_sendBarButtonBackgroundColorForStyle:", "@24@0:8q16",
                            (IMP)SRLSendFill, (void **)&SRLNativeSendFill);
    SRLInstallComposerColor(composer, "_sendBarButtonTintColorForStyle:", "@24@0:8q16",
                            (IMP)SRLSendInk, (void **)&SRLNativeSendInk);
    SRLInstallComposerColor(objc_getClass("LSThreadTheme"), "_eligibleAccentPalette", "@16@0:8",
                            (IMP)SRLThreadPalette, (void **)&SRLNativeThreadPalette);
    if (!gComposerLayout) {
        Class controller = objc_getClass("LSComposerViewController");
        Method layout = class_getInstanceMethod(controller, @selector(viewDidLayoutSubviews));
        // Do not replace an inherited UIKit implementation on other versions.
        if (layout && layout != class_getInstanceMethod(class_getSuperclass(controller), @selector(viewDidLayoutSubviews)))
            SRLReplaceMethod(controller, "viewDidLayoutSubviews", (IMP)SRLComposerLayout, (void **)&gComposerLayout);
    }
    if (!gComposerStackLayout)
        SRLReplaceMethod(objc_getClass("LSComposerView"), "composerComponentStackViewDidLayoutSubviews",
                         (IMP)SRLComposerStackLayout, (void **)&gComposerStackLayout);
    if (!gComposerDidChange)
        SRLReplaceMethod(objc_getClass("LSComposerViewController"), "textViewDidChange:",
                         (IMP)SRLComposerDidChange, (void **)&gComposerDidChange);
    if (!gChatInstalled) SRLInstallChatHooksLocked();
    os_unfair_lock_unlock(&gInstallLock);
}

static void SRLImageAddedCallback(const struct mach_header *mh, intptr_t vmaddr_slide) {
    (void)mh;
    (void)vmaddr_slide;
    SRLInstallHooksIfReady();
}

// Local UIKit accent. Keep the original tint separately for each window.
static NSString * const SRLAccentKey = @"SRLLocalAccent_v1";
static char SRLAccentGestureKey, SRLOriginalTintKey;
static const struct { NSString *name; unsigned rgb; } SRLAccents[] = {
    {@"Xanh da trời của Facebook", 0x1A78F4},
    {@"Tím thạch anh", 0x7828AB},
    {@"Hồng đỗ quyên", 0x873388},
    {@"Hồng ửng đỏ", 0x6E4D56},
    {@"Hồng hoa đăng", 0xA81156},
    {@"Đỏ cherry", 0xB0041E},
    {@"Nâu đỏ", 0x982B02},
    {@"Hổ phách", 0x82471B},
    {@"Vàng mù tạt", 0x6E5600},
    {@"Xanh cỏ ba lá", 0x025F02},
    {@"Ngọc bích", 0x20644D},
    {@"Xanh lơ", 0x315C62},
    {@"Xanh việt quất", 0x0155B7},
    {@"Trắng", 0xFFFFFF},
};
static const NSInteger SRLAccentCount = sizeof(SRLAccents) / sizeof(SRLAccents[0]);

static UIColor *SRLAccentColor(NSInteger row) {
    unsigned rgb = SRLAccents[row].rgb;
    return [UIColor colorWithRed:(rgb >> 16) / 255.0
                          green:((rgb >> 8) & 255) / 255.0
                           blue:(rgb & 255) / 255.0 alpha:1];
}

static NSInteger SRLSelectedAccent(void) {
    NSInteger value = [[NSUserDefaults standardUserDefaults] integerForKey:SRLAccentKey];
    return value > 0 && value <= SRLAccentCount ? value - 1 : -1;
}

// Copy a default thread's palette instead of mutating a shared palette.
static id SRLThreadPalette(id theme, SEL cmd) {
    id native = SRLNativeThreadPalette(theme, cmd);
    NSInteger row = SRLSelectedAccent();
    if (!native || row < 0 || !SRLUsesDefaultChrome(theme) ||
        [NSBundle.mainBundle.executablePath.lastPathComponent isEqualToString:@"Facebook"])
        return native;
    Class cls = objc_getClass("MDSAccentPalette");
    SEL init = sel_registerName("initWithBubbleColor:bubbleTextColor:lightAccentColor:darkAccentColor:");
    Method ctor = class_getInstanceMethod(cls, init);
    if (object_getClass(native) != cls || !ctor || strcmp(method_getTypeEncoding(ctor), "@32@0:8I16I20I24I28"))
        return native;
    const char *names[] = {"bubbleColor", "bubbleTextColor", "lightAccentColor", "darkAccentColor"};
    uint32_t colors[4];
    for (int i = 0; i < 4; ++i) {
        SEL sel = sel_registerName(names[i]);
        Method getter = class_getInstanceMethod(cls, sel);
        if (!getter || strcmp(method_getTypeEncoding(getter), "I16@0:8")) return native;
        colors[i] = ((uint32_t (*)(id, SEL))objc_msgSend)(native, sel);
        if (i >= 2) colors[i] = (colors[i] & 0xff000000u) | SRLAccents[row].rgb;
    }
    id copy = ((id (*)(id, SEL, uint32_t, uint32_t, uint32_t, uint32_t))objc_msgSend)(
        [cls alloc], init, colors[0], colors[1], colors[2], colors[3]);
    return [copy autorelease] ?: native;
}

static void SRLApplyAccent(UIWindow *window) {
    if (!window) return;
    if (![NSBundle.mainBundle.executablePath.lastPathComponent isEqualToString:@"Facebook"]) return;
    NSInteger row = SRLSelectedAccent();
    UIColor *original = objc_getAssociatedObject(window, &SRLOriginalTintKey);
    if (row >= 0) {
        if (!original) objc_setAssociatedObject(window, &SRLOriginalTintKey,
            window.tintColor, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        window.tintColor = SRLAccentColor(row);
    } else if (original) {
        window.tintColor = original;
        objc_setAssociatedObject(window, &SRLOriginalTintKey, nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    }
}

@interface SRLAccentPicker : UITableViewController <UIGestureRecognizerDelegate>
@end

static BOOL SRLIsThemeTitle(NSString *title) {
    if (![title isKindOfClass:[NSString class]]) return NO;
    NSString *name = [title stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceAndNewlineCharacterSet].lowercaseString;
    return [name isEqualToString:@"chủ đề của ứng dụng"] || [name isEqualToString:@"app theme"];
}

static BOOL SRLHasThemeTitle(UIView *view) {
    if (view.hidden || view.alpha < 0.01) return NO;
    if ([view isKindOfClass:[UILabel class]] && SRLIsThemeTitle(((UILabel *)view).text)) return YES;
    for (UIView *child in view.subviews) {
        if (SRLHasThemeTitle(child)) return YES;
    }
    return NO;
}

@implementation SRLAccentPicker
+ (BOOL)gestureRecognizer:(UIGestureRecognizer *)gesture shouldReceiveTouch:(UITouch *)touch {
    for (UIView *view = touch.view; view; view = view.superview) {
        if ([view isKindOfClass:[UITableViewCell class]] || [view isKindOfClass:[UICollectionViewCell class]]) {
            return SRLIsThemeTitle(view.accessibilityLabel) || SRLHasThemeTitle(view);
        }
    }
    return NO;
}

+ (void)openPicker:(UIGestureRecognizer *)gesture {
    if (gesture.state != ([gesture isKindOfClass:[UITapGestureRecognizer class]]
                          ? UIGestureRecognizerStateRecognized : UIGestureRecognizerStateBegan)) return;
    UIViewController *host = [(UIWindow *)gesture.view rootViewController];
    while (host.presentedViewController) host = host.presentedViewController;
    if (!host.viewIfLoaded.window || host.isBeingDismissed ||
        [host isKindOfClass:[UIAlertController class]] ||
        ([host isKindOfClass:[UINavigationController class]] &&
         [[(UINavigationController *)host topViewController] isKindOfClass:self])) return;
    SRLAccentPicker *picker = [[[self alloc] initWithStyle:UITableViewStyleInsetGrouped] autorelease];
    UINavigationController *nav = [[[UINavigationController alloc] initWithRootViewController:picker] autorelease];
    [host presentViewController:nav animated:YES completion:nil];
}

- (void)viewDidLoad {
    [super viewDidLoad];
    self.title = @"Chủ đề của ứng dụng";
    [self updateSelectionTint];
    self.tableView.rowHeight = MAX(46, [UIFont preferredFontForTextStyle:UIFontTextStyleBody].lineHeight + 20);
    self.navigationItem.rightBarButtonItem = [[[UIBarButtonItem alloc]
        initWithBarButtonSystemItem:UIBarButtonSystemItemDone target:self action:@selector(closePicker)] autorelease];
    [self.tableView registerClass:[UITableViewCell class] forCellReuseIdentifier:@"accent"];
}

- (void)updateSelectionTint {
    NSInteger row = SRLSelectedAccent();
    UIColor *color = row < 0 ? UIColor.systemBlueColor : SRLAccentColor(row);
    if (row >= 0 && SRLAccents[row].rgb == 0xFFFFFF &&
        self.traitCollection.userInterfaceStyle == UIUserInterfaceStyleLight) color = UIColor.labelColor;
    self.tableView.tintColor = color;
    self.navigationController.navigationBar.tintColor = color;
}

- (void)closePicker {
    [self dismissViewControllerAnimated:YES completion:nil];
}

- (NSInteger)tableView:(UITableView *)tableView numberOfRowsInSection:(NSInteger)section {
    return SRLAccentCount + 1;
}

- (UITableViewCell *)tableView:(UITableView *)tableView cellForRowAtIndexPath:(NSIndexPath *)path {
    UITableViewCell *cell = [tableView dequeueReusableCellWithIdentifier:@"accent" forIndexPath:path];
    NSInteger row = path.row - 1;
    UIListContentConfiguration *content = [cell defaultContentConfiguration];
    content.text = row < 0 ? @"Mặc định" : SRLAccents[row].name;
    BOOL white = row >= 0 && SRLAccents[row].rgb == 0xFFFFFF;
    content.image = [UIImage systemImageNamed:row < 0 ? @"arrow.counterclockwise" : @"circle.fill"];
    if (white) {
        UIGraphicsBeginImageContextWithOptions(CGSizeMake(22, 22), NO, 0);
        UIBezierPath *circle = [UIBezierPath bezierPathWithOvalInRect:CGRectMake(0.5, 0.5, 21, 21)];
        [UIColor.whiteColor setFill];
        [circle fill];
        [UIColor.systemGrayColor setStroke];
        [circle stroke];
        content.image = [UIGraphicsGetImageFromCurrentImageContext() imageWithRenderingMode:UIImageRenderingModeAlwaysOriginal];
        UIGraphicsEndImageContext();
    }
    content.imageProperties.preferredSymbolConfiguration = [UIImageSymbolConfiguration configurationWithPointSize:20];
    content.imageProperties.tintColor = row < 0 ? UIColor.secondaryLabelColor : SRLAccentColor(row);
    cell.contentConfiguration = content;
    cell.accessoryType = row == SRLSelectedAccent() ? UITableViewCellAccessoryCheckmark : UITableViewCellAccessoryNone;
    return cell;
}

- (void)tableView:(UITableView *)tableView didSelectRowAtIndexPath:(NSIndexPath *)path {
    [[NSUserDefaults standardUserDefaults] setInteger:path.row forKey:SRLAccentKey];
    [self updateSelectionTint];
    if ([NSBundle.mainBundle.executablePath.lastPathComponent isEqualToString:@"Facebook"]) {
        SRLApplyAccent(self.view.window);
    } else {
        SRLAccentRevision++;
        for (UIViewController *thread in SRLVisibleThreads.allObjects) {
            if (!thread.viewIfLoaded.window) continue;
            objc_setAssociatedObject(thread, &SRLThreadRevisionKey, @(SRLAccentRevision), OBJC_ASSOCIATION_RETAIN_NONATOMIC);
            SRLReapplyChatThemeForVC(thread);
        }
        for (UIViewController *controller in SRLComposers.allObjects) {
            if (!controller.viewIfLoaded.window) continue;
            SRLRefreshComposerAccent(controller);
            [controller.view setNeedsLayout];
        }
    }
    [tableView reloadData];
}
@end

static void SRLAttachAccentPicker(UIWindow *window) {
    if (!window || window.windowLevel != UIWindowLevelNormal || !window.rootViewController) return;
    if (!objc_getAssociatedObject(window, &SRLAccentGestureKey)) {
        UITapGestureRecognizer *tap = [[UITapGestureRecognizer alloc]
            initWithTarget:[SRLAccentPicker class] action:@selector(openPicker:)];
        tap.delegate = (id<UIGestureRecognizerDelegate>)[SRLAccentPicker class];
        tap.cancelsTouchesInView = YES;
        [window addGestureRecognizer:tap];
        [tap release];
        UILongPressGestureRecognizer *press = [[UILongPressGestureRecognizer alloc]
            initWithTarget:[SRLAccentPicker class] action:@selector(openPicker:)];
        press.numberOfTouchesRequired = 2;
        press.minimumPressDuration = 0.8;
        press.cancelsTouchesInView = NO;
        [window addGestureRecognizer:press];
        objc_setAssociatedObject(window, &SRLAccentGestureKey, press, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        [press release];
    }
    SRLApplyAccent(window);
}

// Messenger-only local shortcuts, independent of the server's pinned threads.
static NSString * const SRLPinsKey = @"SRLLocalPins_v1";
static char SRLPinRequestKey, SRLInboxButtonKey;
static NSHashTable *SRLInboxHosts;
static void SRLUpdateInboxButton(UIViewController *host);
typedef void (*SRLRowAction)(id, SEL, id, id, id, int64_t, int64_t, double, id);
static SRLRowAction SRLNativePinRow, SRLNativeUnpinRow;
static void (*SRLNativePinLimit)(id, SEL, id, id);
static void (*SRLNativePinKey)(id, SEL, id, int64_t, int64_t, int, id, BOOL, id);
static void (*SRLInboxLayout)(id, SEL);

static void SRLPinsChanged(void) {
    for (UIViewController *host in SRLInboxHosts.allObjects) SRLUpdateInboxButton(host);
}

static void SRLRecordPin(NSDictionary *request, BOOL remove) {
    NSString *key = request[@"id"];
    if (!key.length) return;
    NSUserDefaults *defaults = NSUserDefaults.standardUserDefaults;
    NSMutableArray *pins = [NSMutableArray arrayWithArray:[defaults arrayForKey:SRLPinsKey] ?: @[]];
    NSUInteger index = [[pins valueForKey:@"id"] indexOfObject:key];
    if (remove) {
        if (index == NSNotFound) return;
        [pins removeObjectAtIndex:index];
    } else {
        if (index != NSNotFound) return;
        NSString *name = [request[@"name"] stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceAndNewlineCharacterSet];
        [pins insertObject:@{@"id":key, @"name":name.length ? name : key} atIndex:0];
    }
    [defaults setObject:pins forKey:SRLPinsKey];
    SRLPinsChanged();
}

static NSDictionary *SRLPinRowInfo(id row) {
    SEL keySel = sel_registerName("threadKey"), nameSel = sel_registerName("threadName");
    Method keyMethod = class_getInstanceMethod(object_getClass(row), keySel);
    if (!keyMethod || strcmp(method_getTypeEncoding(keyMethod), "q16@0:8")) return nil;
    int64_t key = ((int64_t (*)(id, SEL))objc_msgSend)(row, keySel);
    if (!key) return nil;
    Method nameMethod = class_getInstanceMethod(object_getClass(row), nameSel);
    id name = nameMethod && !strcmp(method_getTypeEncoding(nameMethod), "@16@0:8")
        ? ((id (*)(id, SEL))objc_msgSend)(row, nameSel) : nil;
    return @{@"id":@(key).stringValue, @"name":[name isKindOfClass:NSString.class] ? name : @""};
}

static NSString * const SRLActivePin = @"W00T.activeInboxPin";
static void SRLRememberPin(id coordinator, NSDictionary *request) {
    if (!coordinator || !request) return;
    objc_setAssociatedObject(coordinator, &SRLPinRequestKey, request, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, 15 * NSEC_PER_SEC), dispatch_get_main_queue(), ^{
        if (objc_getAssociatedObject(coordinator, &SRLPinRequestKey) == request)
            objc_setAssociatedObject(coordinator, &SRLPinRequestKey, nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    });
}

static void SRLPinInboxRow(id cls, SEL cmd, id mailbox, id row, id coordinator,
                           int64_t target, int64_t unit, double delay, id completion) {
    NSDictionary *request = SRLPinRowInfo(row);
    NSMutableDictionary *scope = NSThread.currentThread.threadDictionary;
    id previous = [[scope[SRLActivePin] retain] autorelease];
    scope[SRLActivePin] = request;
    SRLRememberPin(coordinator, request);
    @try {
        SRLNativePinRow(cls, cmd, mailbox, row, coordinator, target, unit, delay, completion);
    } @finally {
        scope[SRLActivePin] = previous;
    }
}

static void SRLPinByKey(id cls, SEL cmd, id mailbox, int64_t key, int64_t mailboxType,
                        int type, id coordinator, BOOL silent, id completion) {
    NSMutableDictionary *scope = NSThread.currentThread.threadDictionary;
    NSDictionary *previous = [[scope[SRLActivePin] retain] autorelease];
    NSDictionary *request = previous ?: objc_getAssociatedObject(coordinator, &SRLPinRequestKey);
    if (key && [request[@"id"] longLongValue] != key)
        request = @{@"id":@(key).stringValue, @"name":previous[@"name"] ?: @""};
    scope[SRLActivePin] = request;
    SRLRememberPin(coordinator, request);
    @try {
        SRLNativePinKey(cls, cmd, mailbox, key, mailboxType, type, coordinator, silent, completion);
    } @finally {
        scope[SRLActivePin] = previous;
    }
}

static void SRLUnpinInboxRow(id cls, SEL cmd, id mailbox, id row, id coordinator,
                             int64_t target, int64_t unit, double delay, id completion) {
    NSDictionary *request = SRLPinRowInfo(row);
    if (request) dispatch_async(dispatch_get_main_queue(), ^{ SRLRecordPin(request, YES); });
    SRLNativeUnpinRow(cls, cmd, mailbox, row, coordinator, target, unit, delay, completion);
}

static void SRLPinLimit(id cls, SEL cmd, id coordinator, id handler) {
    NSDictionary *request = NSThread.currentThread.threadDictionary[SRLActivePin] ?:
        objc_getAssociatedObject(coordinator, &SRLPinRequestKey);
    if (!request) {
        SRLNativePinLimit(cls, cmd, coordinator, handler);
        return;
    }
    void (^dismiss)(UIAlertAction *) = handler;
    dispatch_async(dispatch_get_main_queue(), ^{
        SRLRecordPin(request, NO);
        if (dismiss) dismiss([UIAlertAction actionWithTitle:@"OK" style:UIAlertActionStyleCancel handler:nil]);
    });
    if (coordinator) objc_setAssociatedObject(coordinator, &SRLPinRequestKey, nil, OBJC_ASSOCIATION_ASSIGN);
}

static void SRLLayoutInbox(UIViewController *host, SEL cmd) {
    SRLInboxLayout(host, cmd);
    if (!SRLInboxHosts) SRLInboxHosts = [[NSHashTable weakObjectsHashTable] retain];
    if (![SRLInboxHosts containsObject:host]) [SRLInboxHosts addObject:host];
    SRLUpdateInboxButton(host);
}

static void SRLInstallLocalPinFallback(void) {
    if (SRLNativePinRow && SRLNativePinLimit && SRLInboxLayout && SRLNativePinKey && SRLNativeUnpinRow) return;
    Class meta = object_getClass(objc_getClass("MSGThreadListActionFavoriteActionHandler"));
    if (!meta) return;
    const char *row = "handleWithMailbox:inboxRow:navigationCoordinator:clickTarget:unitType:delay:actionCompletion:";
    const char *limit = "presentTooManyThreadsAlertViewWithNavigationCoordinator:handler:";
    Method a = class_getInstanceMethod(meta, sel_registerName(row));
    Method b = class_getInstanceMethod(meta, sel_registerName(limit));
    if (!a || !b || strcmp(method_getTypeEncoding(a), "v72@0:8@16@24@32q40q48d56@?64") ||
        strcmp(method_getTypeEncoding(b), "v32@0:8@16@?24")) return;
    SRLInstallComposerColor(objc_getClass("MSGInboxViewController"), "viewDidLayoutSubviews",
        "v16@0:8", (IMP)SRLLayoutInbox, (void **)&SRLInboxLayout);
    SRLInstallComposerColor(meta,
        "favoriteThreadWithMailbox:threadKeyOfThreadsTable:mailboxType:threadType:navigationCoordinator:shouldFailSilently:actionCompletion:",
        "v64@0:8@16q24q32i40@44B52@?56", (IMP)SRLPinByKey, (void **)&SRLNativePinKey);
    SRLInstallComposerColor(object_getClass(objc_getClass("MSGThreadListActionUnfavoriteActionHandler")),
        row, "v72@0:8@16@24@32q40q48d56@?64", (IMP)SRLUnpinInboxRow, (void **)&SRLNativeUnpinRow);
    if (!SRLNativePinRow && SRLNativeUnpinRow) {
        const char *adapters[] = {"MSGInboxRowAdapter", "MSGMuseInboxRowAdapter",
            "MCSSThreadListRowDataAsInboxRowAdapter", "_TtC30MSGThreadListDataSourceSupport26MSGThreadManagerRowAdapter"};
        SEL fav = sel_registerName("isFavorited"), key = sel_registerName("threadKey");
        for (NSUInteger i = 0; i < sizeof(adapters)/sizeof(*adapters); i++) {
            Class adapter = objc_getClass(adapters[i]);
            Method m = class_getInstanceMethod(adapter, fav), k = class_getInstanceMethod(adapter, key);
            if (!m || !k || strcmp(method_getTypeEncoding(m), "B16@0:8") ||
                strcmp(method_getTypeEncoding(k), "q16@0:8")) continue;
            BOOL (*native)(id, SEL) = (BOOL (*)(id, SEL))method_getImplementation(m);
            IMP local = imp_implementationWithBlock(^BOOL(id item) {
                if (native(item, fav)) return YES;
                int64_t tid = ((int64_t (*)(id, SEL))objc_msgSend)(item, key);
                NSArray *pins = [NSUserDefaults.standardUserDefaults arrayForKey:SRLPinsKey];
                for (NSDictionary *pin in pins)
                    if ([pin[@"id"] longLongValue] == tid && tid) return YES;
                return NO;
            });
            class_replaceMethod(adapter, fav, local, method_getTypeEncoding(m));
        }
    }
    if (!SRLNativePinLimit) SRLReplaceMethod(meta, limit, (IMP)SRLPinLimit, (void **)&SRLNativePinLimit);
    if (!SRLNativePinRow) SRLReplaceMethod(meta, row, (IMP)SRLPinInboxRow, (void **)&SRLNativePinRow);
}
static char SRLPinGestureKey;

// Read only the visible sticker artwork, never the full cell or chat window.
static void SRLCollectStickerArtwork(UIView *view, NSMutableArray *images) {
    if (view.hidden || view.alpha < 0.01 || !view.window || images.count >= 100) return;
    if ([view isKindOfClass:NSClassFromString(@"LSStickerPickerCollectionViewCell")] ||
        [view isKindOfClass:NSClassFromString(@"MSGStickerListCell")]) {
        Ivar iv = class_getInstanceVariable(view.class, "_imageView");
        if (!iv || ivar_getTypeEncoding(iv)[0] != '@') return;
        UIView *art = object_getIvar(view, iv);
        if (![art isKindOfClass:UIView.class] || art.hidden || art.alpha < 0.01 ||
            ![art isDescendantOfView:view] || CGRectIsEmpty(art.bounds) ||
            art.bounds.size.width > 512 || art.bounds.size.height > 512) return;
        CGRect visible = [art convertRect:art.bounds toView:view.window];
        for (UIView *parent = art.superview; parent; parent = parent.superview) {
            if (parent.hidden || parent.alpha < 0.01) return;
            if (parent.clipsToBounds || parent == view.window)
                visible = CGRectIntersection(visible, [parent convertRect:parent.bounds toView:view.window]);
        }
        if (CGRectIsEmpty(visible)) return;
        UIImage *image = [art isKindOfClass:UIImageView.class] ? ((UIImageView *)art).image : nil;
        if (!image) {
            UIGraphicsBeginImageContextWithOptions(art.bounds.size, NO, 0);
            BOOL drawn = [art drawViewHierarchyInRect:(CGRect){CGPointZero, art.bounds.size} afterScreenUpdates:NO];
            if (drawn) image = UIGraphicsGetImageFromCurrentImageContext();
            UIGraphicsEndImageContext();
        }
        if (image) [images addObject:image];
        return;
    }
    for (UIView *child in view.subviews) SRLCollectStickerArtwork(child, images);
}

// Keep a bounded, opt-in collection only while the same picker is open.
static char SRLStickerBatchKey;
@interface SRLStickerBatch : NSObject
@property(nonatomic, retain) NSMutableOrderedSet *artwork;
@property(nonatomic, retain) NSHashTable *picker;
@property(nonatomic, assign) NSUInteger misses;
@property(nonatomic, assign) NSUInteger ticks;
@end

static UIView *SRLStickerGrid(UIView *view) {
    if (view.hidden || view.alpha < 0.01) return nil;
    if ([view isKindOfClass:NSClassFromString(@"LSStickerPickerPackCollectionView")]) return view;
    for (UIView *child in view.subviews) {
        UIView *grid = SRLStickerGrid(child);
        if (grid) return grid;
    }
    return nil;
}

@implementation SRLStickerBatch
- (void)dealloc {
    [_artwork release];
    [_picker release];
    [super dealloc];
}
- (void)collect:(NSArray *)images {
    for (UIImage *image in images) {
        if (self.artwork.count >= 150) break;
        NSData *png = UIImagePNGRepresentation(image);
        if (png.length && png.length <= 512 * 1024) [self.artwork addObject:png];
    }
}
@end

@interface SRLLocalPins : UITableViewController <UIDocumentPickerDelegate>
@property(nonatomic, retain) NSHashTable *stickerGrid;
@property(nonatomic, assign) BOOL collectedBatch;
@property(nonatomic, copy) NSArray *stickerImages;
@property(nonatomic, retain) NSURL *stickerExportRoot;
@property(nonatomic, copy) NSString *threadKey;
@property(nonatomic, copy) NSString *threadName;
@property(nonatomic, retain) NSMutableArray *pins;
@end

@implementation SRLLocalPins
+ (void)openInboxPins:(UIButton *)button {
    UIViewController *host = button.window.rootViewController;
    while (host.presentedViewController) host = host.presentedViewController;
    if (!host.viewIfLoaded.window || host.isBeingDismissed) return;
    SRLLocalPins *list = [[[self alloc] initWithStyle:UITableViewStyleInsetGrouped] autorelease];
    UINavigationController *nav = [[[UINavigationController alloc] initWithRootViewController:list] autorelease];
    [host presentViewController:nav animated:YES completion:nil];
}
- (void)dealloc {
    [_stickerImages release];
    [_stickerGrid release];
    [_stickerExportRoot release];
    [_threadKey release];
    [_threadName release];
    [_pins release];
    [super dealloc];
}

+ (void)show:(UILongPressGestureRecognizer *)press {
    if (press.state != UIGestureRecognizerStateBegan) return;
    UIWindow *window = (UIWindow *)press.view;
    UIViewController *host = window.rootViewController;
    while (host.presentedViewController) host = host.presentedViewController;
    if (!host.viewIfLoaded.window || host.isBeingDismissed ||
        [host isKindOfClass:[UIAlertController class]] ||
        ([host isKindOfClass:[UINavigationController class]] &&
         [[(UINavigationController *)host topViewController] isKindOfClass:self])) return;
    UIView *hit = [window hitTest:[press locationInView:window] withEvent:nil];
    UIViewController *thread = SRLFindThreadVCForView(hit);
    SRLLocalPins *list = [[[self alloc] initWithStyle:UITableViewStyleInsetGrouped] autorelease];
    NSMutableArray *images = [NSMutableArray array];
    UIView *grid = SRLStickerGrid(window);
    SRLCollectStickerArtwork(grid ?: window, images);
    if (grid) {
        list.stickerGrid = [NSHashTable weakObjectsHashTable];
        [list.stickerGrid addObject:grid];
        SRLStickerBatch *batch = objc_getAssociatedObject(grid, &SRLStickerBatchKey);
        if (batch) {
            [batch collect:images];
            [images setArray:batch.artwork.array];
            list.collectedBatch = YES;
            objc_setAssociatedObject(grid, &SRLStickerBatchKey, nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        }
    }
    list.stickerImages = images;
    if (thread) {
        NSString *key = SRLThreadKeyStringForVC(thread);
        if (key.longLongValue > 0) {
            list.threadKey = key;
            list.threadName = thread.navigationItem.title ?: thread.title;
        }
    }
    UINavigationController *nav = [[[UINavigationController alloc] initWithRootViewController:list] autorelease];
    [host presentViewController:nav animated:YES completion:nil];
}

- (void)viewDidLoad {
    [super viewDidLoad];
    self.title = @"Ghim trên thiết bị";
    self.pins = [NSMutableArray arrayWithArray:[[NSUserDefaults standardUserDefaults] arrayForKey:SRLPinsKey] ?: @[]];
    // Keep the controls visible even when the selected accent is white.
    self.navigationController.navigationBar.tintColor = SRLAccentColor(0);
    UIBarButtonItem *done = [[[UIBarButtonItem alloc]
        initWithBarButtonSystemItem:UIBarButtonSystemItemDone target:self action:@selector(closePins)] autorelease];
    UIBarButtonItem *palette = [[[UIBarButtonItem alloc]
        initWithImage:[UIImage systemImageNamed:@"paintpalette"] style:UIBarButtonItemStylePlain
        target:self action:@selector(showMessengerColors)] autorelease];
    palette.accessibilityLabel = @"Đổi màu Messenger";
    self.navigationItem.rightBarButtonItems = @[done, palette];
    if (self.threadKey && ![[self.pins valueForKey:@"id"] containsObject:self.threadKey])
        self.navigationItem.leftBarButtonItem = [[[UIBarButtonItem alloc]
            initWithBarButtonSystemItem:UIBarButtonSystemItemAdd target:self action:@selector(addPin)] autorelease];
    [self.tableView registerClass:UITableViewCell.class forCellReuseIdentifier:@"pin"];
    if (self.stickerImages.count) {
        UIButton *backup = [UIButton buttonWithType:UIButtonTypeSystem];
        backup.frame = CGRectMake(0, 0, self.tableView.bounds.size.width, 52);
        [backup setTitle:[NSString stringWithFormat:@"Lưu sticker (%lu)", (unsigned long)self.stickerImages.count]
                forState:UIControlStateNormal];
        [backup addTarget:self action:@selector(chooseStickerGroup) forControlEvents:UIControlEventTouchUpInside];
        self.tableView.tableHeaderView = backup;
    }
}

- (void)showMessengerColors {
    SRLAccentPicker *picker = [[[SRLAccentPicker alloc] initWithStyle:UITableViewStyleInsetGrouped] autorelease];
    UINavigationController *nav = [[[UINavigationController alloc] initWithRootViewController:picker] autorelease];
    [self presentViewController:nav animated:YES completion:nil];
}

- (void)chooseStickerGroup {
    UIAlertController *menu = [UIAlertController alertControllerWithTitle:@"Sao lưu sticker"
        message:@"Chọn nhóm đang xem. Lưu ảnh PNG tĩnh vào thư mục riêng của tài khoản trong iCloud Drive. Ảnh không tự trở lại các tab Messenger."
        preferredStyle:UIAlertControllerStyleAlert];
    if (self.stickerGrid.anyObject && !self.collectedBatch) {
        [menu addAction:[UIAlertAction actionWithTitle:@"Gom khi cuộn trong một tab (tối đa 150)"
            style:UIAlertActionStyleDefault handler:^(UIAlertAction *action) {
                UIView *grid = self.stickerGrid.anyObject;
                if (!grid) return;
                SRLStickerBatch *batch = [[[SRLStickerBatch alloc] init] autorelease];
                batch.artwork = [NSMutableOrderedSet orderedSet];
                batch.picker = self.stickerGrid;
                [batch collect:self.stickerImages];
                objc_setAssociatedObject(grid, &SRLStickerBatchKey, batch, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
                [self closePins];
                [NSTimer scheduledTimerWithTimeInterval:0.8 repeats:YES block:^(NSTimer *timer) {
                    UIView *picker = batch.picker.anyObject;
                    if (!picker || objc_getAssociatedObject(picker, &SRLStickerBatchKey) != batch) {
                        [timer invalidate];
                        return;
                    }
                    if (++batch.ticks >= 150) {
                        [timer invalidate];
                        return;
                    }
                    if (!picker.window || picker.hidden || UIApplication.sharedApplication.applicationState != UIApplicationStateActive) {
                        if (++batch.misses >= 3) {
                            objc_setAssociatedObject(picker, &SRLStickerBatchKey, nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
                            [timer invalidate];
                        }
                        return;
                    }
                    batch.misses = 0;
                    NSMutableArray *visible = [NSMutableArray array];
                    SRLCollectStickerArtwork(picker, visible);
                    [batch collect:visible];
                    if (batch.artwork.count >= 150) [timer invalidate];
                }];
            }]];
    }
    for (NSString *group in @[@"Yêu thích", @"Gần đây", @"Tự tạo"]) {
        [menu addAction:[UIAlertAction actionWithTitle:group style:UIAlertActionStyleDefault handler:^(UIAlertAction *action) {
            [self exportStickerGroup:group];
        }]];
    }
    [menu addAction:[UIAlertAction actionWithTitle:@"Hủy" style:UIAlertActionStyleCancel handler:nil]];
    [self presentViewController:menu animated:YES completion:nil];
}

- (void)clearStickerExport {
    if (self.stickerExportRoot) {
        [[NSFileManager defaultManager] removeItemAtURL:self.stickerExportRoot error:nil];
        self.stickerExportRoot = nil;
    }
}

- (void)exportStickerGroup:(NSString *)group {
    if (self.stickerExportRoot) return;
    NSURL *root = [[NSURL fileURLWithPath:NSTemporaryDirectory() isDirectory:YES]
        URLByAppendingPathComponent:NSUUID.UUID.UUIDString isDirectory:YES];
    self.stickerExportRoot = root;
    NSDateFormatter *date = [[[NSDateFormatter alloc] init] autorelease];
    date.dateFormat = @"yyyy-MM-dd HH-mm-ss";
    NSString *name = [NSString stringWithFormat:@"%@ %@", group, [date stringFromDate:NSDate.date]];
    NSURL *folder = [root URLByAppendingPathComponent:name isDirectory:YES];
    self.tableView.tableHeaderView.userInteractionEnabled = NO;
    dispatch_async(dispatch_get_global_queue(QOS_CLASS_USER_INITIATED, 0), ^{
        @autoreleasepool {
            NSError *error = nil;
            BOOL ok = [[NSFileManager defaultManager] createDirectoryAtURL:folder
                withIntermediateDirectories:YES attributes:nil error:&error];
            NSUInteger index = 0;
            for (id image in self.stickerImages) {
                if (!ok) break;
                @autoreleasepool {
                    NSString *file = [NSString stringWithFormat:@"%03lu.png", (unsigned long)++index];
                    NSData *data = [image isKindOfClass:NSData.class] ? image : UIImagePNGRepresentation(image);
                    ok = data.length && [data writeToURL:[folder URLByAppendingPathComponent:file]
                        options:NSDataWritingAtomic error:&error];
                }
            }
            dispatch_async(dispatch_get_main_queue(), ^{
                self.tableView.tableHeaderView.userInteractionEnabled = YES;
                if (!self.viewIfLoaded.window || !ok) {
                    [self clearStickerExport];
                    if (!self.viewIfLoaded.window) return;
                    UIAlertController *alert = [UIAlertController alertControllerWithTitle:@"Không thể lưu sticker"
                        message:error.localizedDescription ?: @"Đợi ảnh tải xong rồi thử lại."
                        preferredStyle:UIAlertControllerStyleAlert];
                    [alert addAction:[UIAlertAction actionWithTitle:@"OK" style:UIAlertActionStyleDefault handler:nil]];
                    [self presentViewController:alert animated:YES completion:nil];
                    return;
                }
                UIDocumentPickerViewController *picker = [[[UIDocumentPickerViewController alloc]
                    initForExportingURLs:@[folder] asCopy:YES] autorelease];
                picker.delegate = self;
                [self presentViewController:picker animated:YES completion:nil];
            });
        }
    });
}

- (void)documentPickerWasCancelled:(UIDocumentPickerViewController *)controller {
    [self clearStickerExport];
}

- (void)documentPicker:(UIDocumentPickerViewController *)controller didPickDocumentsAtURLs:(NSArray<NSURL *> *)urls {
    [self clearStickerExport];
}

- (void)closePins {
    [self dismissViewControllerAnimated:YES completion:nil];
}

- (void)savePins {
    [[NSUserDefaults standardUserDefaults] setObject:self.pins forKey:SRLPinsKey];
    SRLPinsChanged();
    [self.tableView reloadData];
}

- (void)addPin {
    UIAlertController *alert = [UIAlertController alertControllerWithTitle:@"Ghim cuộc trò chuyện"
        message:@"Tên này hiển thị cho mọi tài khoản trong ứng dụng trên thiết bị này."
        preferredStyle:UIAlertControllerStyleAlert];
    [alert addTextFieldWithConfigurationHandler:^(UITextField *field) {
        field.placeholder = @"Tên cuộc trò chuyện";
        field.text = self.threadName;
    }];
    UITextField *field = alert.textFields.firstObject;
    [alert addAction:[UIAlertAction actionWithTitle:@"Hủy" style:UIAlertActionStyleCancel handler:nil]];
    [alert addAction:[UIAlertAction actionWithTitle:@"Ghim" style:UIAlertActionStyleDefault handler:^(UIAlertAction *action) {
        NSString *name = [field.text stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceAndNewlineCharacterSet];
        [self.pins insertObject:@{@"id":self.threadKey, @"name":name.length ? name : self.threadKey} atIndex:0];
        self.navigationItem.leftBarButtonItem = nil;
        [self savePins];
    }]];
    [self presentViewController:alert animated:YES completion:nil];
}

- (NSInteger)tableView:(UITableView *)tableView numberOfRowsInSection:(NSInteger)section {
    return self.pins.count;
}

- (NSString *)tableView:(UITableView *)tableView titleForFooterInSection:(NSInteger)section {
    return @"Nhấn giữ hai ngón tay trong cuộc trò chuyện rồi chọn + để ghim. Vuốt sang trái để bỏ ghim.";
}

- (UITableViewCell *)tableView:(UITableView *)tableView cellForRowAtIndexPath:(NSIndexPath *)path {
    UITableViewCell *cell = [tableView dequeueReusableCellWithIdentifier:@"pin" forIndexPath:path];
    UIListContentConfiguration *content = [cell defaultContentConfiguration];
    content.image = [UIImage systemImageNamed:@"pin.fill"];
    content.text = self.pins[path.row][@"name"];
    cell.contentConfiguration = content;
    cell.accessoryType = UITableViewCellAccessoryDisclosureIndicator;
    return cell;
}

- (void)tableView:(UITableView *)tableView commitEditingStyle:(UITableViewCellEditingStyle)style forRowAtIndexPath:(NSIndexPath *)path {
    if (style != UITableViewCellEditingStyleDelete) return;
    BOOL current = [self.threadKey isEqualToString:self.pins[path.row][@"id"]];
    [self.pins removeObjectAtIndex:path.row];
    if (current) self.navigationItem.leftBarButtonItem = [[[UIBarButtonItem alloc]
        initWithBarButtonSystemItem:UIBarButtonSystemItemAdd target:self action:@selector(addPin)] autorelease];
    [self savePins];
}

- (void)tableView:(UITableView *)tableView didSelectRowAtIndexPath:(NSIndexPath *)path {
    [tableView deselectRowAtIndexPath:path animated:YES];
    NSString *key = self.pins[path.row][@"id"];
    if ([key isEqualToString:self.threadKey]) { [self closePins]; return; }
    NSURL *url = [NSURL URLWithString:[NSString stringWithFormat:@"fb-messenger://thread/%lld", key.longLongValue]];
    [UIApplication.sharedApplication openURL:url options:@{} completionHandler:^(BOOL opened) {
        if (opened) { [self closePins]; return; }
        UIAlertController *error = [UIAlertController alertControllerWithTitle:@"Không thể mở cuộc trò chuyện"
            message:@"Messenger không hỗ trợ liên kết này." preferredStyle:UIAlertControllerStyleAlert];
        [error addAction:[UIAlertAction actionWithTitle:@"OK" style:UIAlertActionStyleDefault handler:nil]];
        [self presentViewController:error animated:YES completion:nil];
    }];
}
@end

static void SRLUpdateInboxButton(UIViewController *host) {
    UIView *view = host.viewIfLoaded;
    if (!view) return;
    NSUInteger count = [NSUserDefaults.standardUserDefaults arrayForKey:SRLPinsKey].count;
    UIButton *button = objc_getAssociatedObject(host, &SRLInboxButtonKey);
    if (!count) { [button removeFromSuperview]; return; }
    if (!button) {
        button = [UIButton buttonWithType:UIButtonTypeSystem];
        button.backgroundColor = UIColor.systemBlueColor;
        button.tintColor = UIColor.whiteColor;
        button.layer.cornerRadius = 22;
        [button setImage:[UIImage systemImageNamed:@"pin.fill"] forState:UIControlStateNormal];
        [button addTarget:SRLLocalPins.class action:@selector(openInboxPins:) forControlEvents:UIControlEventTouchUpInside];
        button.accessibilityLabel = @"Ghim trên thiết bị";
        objc_setAssociatedObject(host, &SRLInboxButtonKey, button, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    }
    if (button.superview != view) [view addSubview:button];
    NSString *title = [NSString stringWithFormat:@" %lu", (unsigned long)count];
    if (![button.currentTitle isEqualToString:title]) [button setTitle:title forState:UIControlStateNormal];
    CGRect safe = view.safeAreaLayoutGuide.layoutFrame;
    CGFloat width = MAX(64, button.intrinsicContentSize.width + 24);
    button.frame = CGRectMake(CGRectGetMaxX(safe) - width - 14, CGRectGetMaxY(safe) - 60, width, 44);
}

static void SRLAttachLocalPicker(UIWindow *window) {
    if ([NSBundle.mainBundle.executablePath.lastPathComponent isEqualToString:@"Facebook"]) {
        SRLAttachAccentPicker(window);
        return;
    }
    if (!window || window.windowLevel != UIWindowLevelNormal || !window.rootViewController) return;
    if (objc_getAssociatedObject(window, &SRLPinGestureKey)) return;
    UILongPressGestureRecognizer *press = [[UILongPressGestureRecognizer alloc]
        initWithTarget:SRLLocalPins.class action:@selector(show:)];
    press.numberOfTouchesRequired = 2;
    press.minimumPressDuration = 0.8;
    press.cancelsTouchesInView = NO;
    [window addGestureRecognizer:press];
    objc_setAssociatedObject(window, &SRLPinGestureKey, press, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    [press release];
}

static BOOL SRLIsComposerInput(UITextView *input) {
    if (![input isKindOfClass:UITextView.class] || input.secureTextEntry) return NO;
    if ([input.delegate isKindOfClass:NSClassFromString(@"LSComposerViewController")]) return YES;
    for (UIView *v = input.superview; v; v = v.superview) {
        if ([v isKindOfClass:NSClassFromString(@"LSComposerView")] ||
            [v isKindOfClass:NSClassFromString(@"LSComposerTextViewStackView")]) return YES;
    }
    return SRLFindThreadVCForView(input) != nil;
}

static char SRLCaretRectKey, SRLCaretViewKey;

static CGRect SRLCaretFrame(UITextView *input) {
    UITextRange *selection = input.selectedTextRange;
    if (!input.window || !input.isFirstResponder || !input.editable || input.secureTextEntry ||
        !selection || !selection.empty || input.markedTextRange || UIAccessibilityIsReduceMotionEnabled())
        return CGRectNull;
    CGRect rect = [input caretRectForPosition:selection.end];
    if (CGRectIsNull(rect) || CGRectIsInfinite(rect) || rect.size.height <= 0) return CGRectNull;
    rect.size.width = MAX(1.5, rect.size.width);
    return CGRectIntersectsRect(input.bounds, rect) ? rect : CGRectNull;
}

static void SRLFinishCaret(UITextView *input) {
    UIView *cursor = objc_getAssociatedObject(input, &SRLCaretViewKey);
    if (!cursor) return;
    if (CGColorGetAlpha(input.tintColor.CGColor) == 0) {
        input.tintColor = nil;
        if (![input.tintColor isEqual:cursor.backgroundColor]) input.tintColor = cursor.backgroundColor;
    }
    [cursor removeFromSuperview];
    objc_setAssociatedObject(input, &SRLCaretViewKey, nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
}

static char SRLTypedTextKey, SRLGlyphViewsKey, SRLGlyphMaskKey;

static UIView *SRLFindGlyphCanvas(UIView *root, NSUInteger depth) {
    if (!depth) return nil;
    for (UIView *child in root.subviews) {
        if (child.hidden || [child isKindOfClass:UILabel.class] ||
            [child isKindOfClass:UITextView.class]) continue;
        NSString *name = NSStringFromClass(child.class);
        if ([name containsString:@"TextLayoutCanvasView"] || [name containsString:@"TextContainerView"])
            return child;
        UIView *nested = SRLFindGlyphCanvas(child, depth - 1);
        if (nested) return nested;
    }
    return nil;
}

static char SRLGlyphHostKey;

static BOOL SRLUpdateGlyphMask(UITextView *input) {
    NSArray *views = objc_getAssociatedObject(input, &SRLGlyphViewsKey);
    CAShapeLayer *mask = objc_getAssociatedObject(input, &SRLGlyphMaskKey);
    NSHashTable *hosts = objc_getAssociatedObject(input, &SRLGlyphHostKey);
    UIView *canvas = hosts.anyObject;
    if (!views.count) {
        if (mask && canvas.layer.mask == mask) canvas.layer.mask = nil;
        objc_setAssociatedObject(input, &SRLGlyphMaskKey, nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        objc_setAssociatedObject(input, &SRLGlyphHostKey, nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        return NO;
    }
    // An opaque text view can supply its own exact fill. Never guess from
    // ancestors, which can sit behind a separate tinted composer bubble.
    UIColor *ownFill = [input.backgroundColor resolvedColorWithTraitCollection:input.traitCollection];
    if (!mask && ownFill && CGColorGetAlpha(ownFill.CGColor) == 1.0) {
        for (UIView *v in views) v.backgroundColor = ownFill;
        return YES;
    }
    if (!canvas) canvas = SRLFindGlyphCanvas(input, 5);
    if (!canvas || CGRectIsEmpty(canvas.bounds) || (canvas.layer.mask && canvas.layer.mask != mask) ||
        (canvas.backgroundColor && CGColorGetAlpha(canvas.backgroundColor.CGColor) > 0)) {
        // Some Messenger versions draw directly into a transparent text view.
        // Mask its text while rendering the moving letters above it in the parent.
        if (!input.superview || (input.layer.mask && input.layer.mask != mask) ||
            (ownFill && CGColorGetAlpha(ownFill.CGColor) > 0)) return NO;
        if (mask && canvas.layer.mask == mask) canvas.layer.mask = nil;
        canvas = input;
    }
    if (canvas == input) {
        for (UIView *v in views) {
            if (v.superview != input) continue;
            CGRect frame = [input convertRect:v.frame toView:input.superview];
            [input.superview insertSubview:v aboveSubview:input];
            v.frame = frame;
        }
    }
    if (hosts.anyObject != canvas) {
        hosts = [NSHashTable weakObjectsHashTable];
        [hosts addObject:canvas];
        objc_setAssociatedObject(input, &SRLGlyphHostKey, hosts, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    }
    if (!mask) {
        mask = [CAShapeLayer layer];
        mask.fillRule = kCAFillRuleEvenOdd;
        objc_setAssociatedObject(input, &SRLGlyphMaskKey, mask, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    }
    UIBezierPath *path = [UIBezierPath bezierPathWithRect:canvas.bounds];
    for (UIView *v in views)
        [path appendPath:[UIBezierPath bezierPathWithRect:[v convertRect:v.bounds toView:canvas]]];
    [CATransaction begin];
    [CATransaction setDisableActions:YES];
    mask.bounds = canvas.bounds;
    mask.position = CGPointMake(CGRectGetMidX(canvas.bounds), CGRectGetMidY(canvas.bounds));
    mask.path = path.CGPath;
    canvas.layer.mask = mask;
    [CATransaction commit];
    return YES;
}

static void SRLClearGlyphs(UITextView *input) {
    NSArray *views = objc_getAssociatedObject(input, &SRLGlyphViewsKey);
    for (UIView *v in [[views copy] autorelease]) [v removeFromSuperview];
    objc_setAssociatedObject(input, &SRLGlyphViewsKey, nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    SRLUpdateGlyphMask(input);
}

static void SRLRevealTypedGlyphs(UITextView *input) {
    NSString *before = [[objc_getAssociatedObject(input, &SRLTypedTextKey) retain] autorelease];
    NSString *text = input.text ?: @"";
    if (!input.markedTextRange)
        objc_setAssociatedObject(input, &SRLTypedTextKey, text, OBJC_ASSOCIATION_COPY_NONATOMIC);
    BOOL canAnimate = input.window && input.isFirstResponder && input.editable &&
        !input.secureTextEntry && !input.markedTextRange && input.selectedRange.length == 0 &&
        !UIAccessibilityIsReduceMotionEnabled();
    if (!canAnimate || !before || ![text hasPrefix:before]) SRLClearGlyphs(input);
    if (!canAnimate || [text isEqualToString:before]) return;
    NSUInteger end = input.selectedRange.location;
    if (!end || end > text.length || text.length < before.length) return;
    // A late delegate attachment may miss the begin-editing notification.
    if (!before) before = [text stringByReplacingCharactersInRange:
        [text rangeOfComposedCharacterSequenceAtIndex:end - 1] withString:@""];
    NSUInteger count = text.length - before.length;
    if (count > 16 || count > end) return;
    if (!count && [text characterAtIndex:end-1] == [before characterAtIndex:end-1]) return;
    NSRange added = [text rangeOfComposedCharacterSequencesForRange:NSMakeRange(end-MAX(count,1), MAX(count,1))];
    NSMutableArray *views = objc_getAssociatedObject(input, &SRLGlyphViewsKey);
    if (!views) {
        views = [NSMutableArray array];
        objc_setAssociatedObject(input, &SRLGlyphViewsKey, views, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    }
    [text enumerateSubstringsInRange:added options:NSStringEnumerationByComposedCharacterSequences
        usingBlock:^(NSString *part, NSRange range, NSRange enclosing, BOOL *stop) {
            if (![part stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceAndNewlineCharacterSet].length ||
                NSMaxRange(range) > input.textStorage.length ||
                [input.textStorage attribute:NSAttachmentAttributeName atIndex:range.location effectiveRange:NULL]) return;
            UITextPosition *a = [input positionFromPosition:input.beginningOfDocument offset:range.location];
            UITextPosition *b = [input positionFromPosition:input.beginningOfDocument offset:NSMaxRange(range)];
            if (!a || !b) return;
            UITextRange *span = [input textRangeFromPosition:a toPosition:b];
            if (!span) return;
            CGRect rect = [input firstRectForRange:span];
            if (CGRectIsEmpty(rect) || CGRectIsInfinite(rect)) {
                CGRect left = [input caretRectForPosition:a], right = [input caretRectForPosition:b];
                if (CGRectIsNull(left) || CGRectIsNull(right) || CGRectIsInfinite(left) ||
                    CGRectIsInfinite(right) || fabs(left.origin.y - right.origin.y) > 1) return;
                rect = CGRectMake(MIN(left.origin.x, right.origin.x), left.origin.y,
                                  fabs(right.origin.x - left.origin.x), left.size.height);
            }
            if (CGRectIsEmpty(rect) || CGRectIsInfinite(rect) || !CGRectIntersectsRect(input.bounds, rect)) return;
            UIView *cover = [[[UIView alloc] initWithFrame:rect] autorelease];
            cover.backgroundColor = UIColor.clearColor;
            cover.opaque = NO;
            cover.userInteractionEnabled = NO;
            cover.accessibilityElementsHidden = YES;
            UILabel *letter = [[[UILabel alloc] initWithFrame:cover.bounds] autorelease];
            letter.font = input.font;
            letter.textColor = input.textColor ?: UIColor.labelColor;
            NSMutableAttributedString *glyph = [[[input.textStorage attributedSubstringFromRange:range] mutableCopy] autorelease];
            [glyph removeAttribute:NSBackgroundColorAttributeName range:NSMakeRange(0, glyph.length)];
            letter.attributedText = glyph;
            letter.backgroundColor = UIColor.clearColor;
            letter.opaque = NO;
            letter.lineBreakMode = NSLineBreakByClipping;
            letter.alpha = 0;
            letter.transform = CGAffineTransformMakeTranslation(0, 5);
            [cover addSubview:letter];
            [input addSubview:cover];
            [views addObject:cover];
            if (!SRLUpdateGlyphMask(input)) {
                [views removeObjectIdenticalTo:cover];
                [cover removeFromSuperview];
                return;
            }
            [UIView animateWithDuration:0.20 delay:0 options:UIViewAnimationOptionCurveEaseOut |
                UIViewAnimationOptionAllowUserInteraction animations:^{
                    letter.alpha = 1;
                    letter.transform = CGAffineTransformIdentity;
                } completion:^(BOOL finished) {
                    [cover removeFromSuperview];
                    [views removeObjectIdenticalTo:cover];
                    SRLUpdateGlyphMask(input);
                }];
        }];
}

static void SRLAnimateComposerEdit(UITextView *input) {
    if (!input.isFirstResponder || input.secureTextEntry) return;
    // Copy the value before replacing the association releases the previous box.
    NSValue *box = objc_getAssociatedObject(input, &SRLCaretRectKey);
    CGRect old = box ? box.CGRectValue : CGRectNull;
    CGRect target = SRLCaretFrame(input);
    SRLRevealTypedGlyphs(input);
    objc_setAssociatedObject(input, &SRLCaretRectKey, CGRectIsNull(target) ? nil : [NSValue valueWithCGRect:target],
                             OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    // Let UIKit handle wrapping, selection, composition and large jumps.
    if (CGRectIsNull(old) || CGRectIsNull(target) || fabs(old.origin.y - target.origin.y) > 1 ||
        fabs(old.origin.x - target.origin.x) > 100) {
        SRLFinishCaret(input);
        return;
    }
    if (CGRectEqualToRect(old, target)) return;
    UIView *cursor = objc_getAssociatedObject(input, &SRLCaretViewKey);
    if (!cursor) {
        UIColor *color = input.tintColor;
        if (!color || CGColorGetAlpha(color.CGColor) == 0) return;
        cursor = [[[UIView alloc] initWithFrame:old] autorelease];
        cursor.userInteractionEnabled = NO;
        cursor.accessibilityElementsHidden = YES;
        cursor.backgroundColor = color;
        cursor.layer.cornerRadius = 0.8;
        objc_setAssociatedObject(input, &SRLCaretViewKey, cursor, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        [input addSubview:cursor];
        input.tintColor = UIColor.clearColor;
    }
    // Keep the moving cursor outside the fallback mask as it crosses a letter.
    if (input.layer.mask && input.layer.mask == objc_getAssociatedObject(input, &SRLGlyphMaskKey) &&
        cursor.superview == input && input.superview) {
        CGRect frame = [input convertRect:cursor.frame toView:input.superview];
        [input.superview insertSubview:cursor aboveSubview:input];
        cursor.frame = frame;
    }
    UIView *cursorHost = cursor.superview;
    [cursorHost bringSubviewToFront:cursor];
    CGRect destination = [input convertRect:target toView:cursorHost];
    NSInteger generation = ++cursor.tag;
    [UIView animateWithDuration:0.085 delay:0 options:UIViewAnimationOptionBeginFromCurrentState |
        UIViewAnimationOptionAllowUserInteraction | UIViewAnimationOptionCurveEaseOut animations:^{
            cursor.frame = destination;
        } completion:^(BOOL finished) {
            if (cursor.tag == generation && objc_getAssociatedObject(input, &SRLCaretViewKey) == cursor)
                SRLFinishCaret(input);
        }];
}

static char SRLComposerPendingKey;
static void SRLQueueComposerEdit(UITextView *input) {
    if (![input isKindOfClass:UITextView.class] || input.secureTextEntry ||
        objc_getAssociatedObject(input, &SRLComposerPendingKey)) return;
    objc_setAssociatedObject(input, &SRLComposerPendingKey, @YES, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    dispatch_async(dispatch_get_main_queue(), ^{
        objc_setAssociatedObject(input, &SRLComposerPendingKey, nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        [input.superview layoutIfNeeded];
        SRLAnimateComposerEdit(input);
    });
}

static void SRLComposerDidChange(id controller, SEL cmd, id input) {
    gComposerDidChange(controller, cmd, input);
    SRLQueueComposerEdit(input);
}

__attribute__((constructor))
static void SRLInit(void) {
    @autoreleasepool {
        NSString *bundlePath = [[NSBundle mainBundle] bundlePath];
        if (![bundlePath hasSuffix:@".appex"]) {
            if ([NSBundle.mainBundle.executablePath.lastPathComponent isEqualToString:@"Facebook"] ||
                [NSBundle.mainBundle.executablePath.lastPathComponent isEqualToString:@"Messenger"] ||
                objc_getClass("LSAppDelegate")) {
                dispatch_async(dispatch_get_main_queue(), ^{
                    [[NSNotificationCenter defaultCenter] addObserverForName:UITextViewTextDidBeginEditingNotification
                        object:nil queue:[NSOperationQueue mainQueue] usingBlock:^(NSNotification *note) {
                            UITextView *input = note.object;
                            if (!SRLIsComposerInput(input)) return;
                            objc_setAssociatedObject(input, &SRLTypedTextKey, input.text ?: @"", OBJC_ASSOCIATION_COPY_NONATOMIC);
                            SRLQueueComposerEdit(input);
                        }];
                    [[NSNotificationCenter defaultCenter] addObserverForName:UITextViewTextDidEndEditingNotification
                        object:nil queue:[NSOperationQueue mainQueue] usingBlock:^(NSNotification *note) {
                            UITextView *input = note.object;
                            SRLFinishCaret(input);
                            SRLClearGlyphs(input);
                            objc_setAssociatedObject(input, &SRLTypedTextKey, nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
                            objc_setAssociatedObject(input, &SRLCaretRectKey, nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
                        }];
                    [[NSNotificationCenter defaultCenter] addObserverForName:UITextViewTextDidChangeNotification
                        object:nil queue:[NSOperationQueue mainQueue] usingBlock:^(NSNotification *note) {
                            if (SRLIsComposerInput(note.object)) SRLQueueComposerEdit(note.object);
                        }];
                    [[NSNotificationCenter defaultCenter] addObserverForName:UIWindowDidBecomeKeyNotification
                        object:nil queue:[NSOperationQueue mainQueue] usingBlock:^(NSNotification *note) {
                            SRLAttachLocalPicker(note.object);
                        }];
                    for (UIScene *scene in UIApplication.sharedApplication.connectedScenes) {
                        if ([scene isKindOfClass:[UIWindowScene class]])
                            SRLAttachLocalPicker(((UIWindowScene *)scene).keyWindow);
                    }
                });
            }
            SRLInstallHooksIfReady();
            // Always register dyld image callback so lazy-loaded frameworks (e.g. Facebook's FBCameraFramework) get hooked on load.
            _dyld_register_func_for_add_image(SRLImageAddedCallback);
        }
    }
}
