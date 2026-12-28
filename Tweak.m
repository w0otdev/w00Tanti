// W00TW34K.dylib — Standalone anonymous read, focus-newest-message, local themes and pins
// Compatible with both Messenger (591.0.0 + LEM 2.1.3) and Facebook (588.1.0 + MaxFB / FacebookPlus / FBSideloadfix).
// Compile with: -fno-objc-arc -arch arm64 -miphoneos-version-min=15.1 -dynamiclib

#import <CoreFoundation/CoreFoundation.h>
#import <CommonCrypto/CommonDigest.h>
#import <Foundation/Foundation.h>
#import <ImageIO/ImageIO.h>
#import <QuartzCore/QuartzCore.h>
#import <UIKit/UIKit.h>
#import <UniformTypeIdentifiers/UniformTypeIdentifiers.h>
#import <string.h>
#import <objc/message.h>
#import <objc/runtime.h>
#import <dlfcn.h>
#import <mach-o/dyld.h>
#import <mach-o/loader.h>
#import <os/lock.h>
#import <math.h>
#import <stdatomic.h>
#import <stdint.h>
#import "W00TAccent.h"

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
    BOOL focusPending;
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
    if (st->settled || st->userDragged || st->focusPending || SRLHasExplicitMessageAnchor(mlvc)) return;

    // Coalesce model updates and viewDidAppear into one layout follow-up.
    st->focusPending = YES;
    SRLScrollCollectionViewToBottom(mlvc);
    dispatch_async(dispatch_get_main_queue(), ^{
        SRLFocusState *asyncState = SRLGetFocusState(mlvc);
        if (!asyncState->userDragged && !asyncState->settled &&
            SRLScrollCollectionViewToBottom(mlvc) && asyncState->appeared) {
            asyncState->settled = YES;
        }
        asyncState->focusPending = NO;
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
    if (!st->settled && !st->userDragged && !st->focusPending && !SRLHasExplicitMessageAnchor(self)) {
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
    if (showingDark == isDark && [self imageForState:UIControlStateNormal]) return;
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

static UIView *SRLSubviewIvar(id owner, const char *name) {
    if (!owner) return nil;
    Ivar iv = class_getInstanceVariable(object_getClass(owner), name);
    if (!iv || ivar_getTypeEncoding(iv)[0] != '@') return nil;
    id value = object_getIvar(owner, iv);
    return [value isKindOfClass:UIView.class] ? value : nil;
}

// One live backdrop per edge. Its mask controls the blur radius from the
// outer edge towards the conversation, independent of the wallpaper color.
static CALayer *SRLVariableBackdrop(CAGradientLayer *gradient, CGFloat radius) {
    Class backdropClass = NSClassFromString(@"CABackdropLayer");
    Class filterClass = NSClassFromString(@"CAFilter");
    SEL create = sel_registerName("filterWithType:");
    if (!backdropClass || ![filterClass respondsToSelector:create]) return nil;
    @try {
        id filter = ((id (*)(id, SEL, id))objc_msgSend)(filterClass, create, @"variableBlur");
        if (!filter) return nil;
        // A small normalized alpha ramp scales with the backdrop. Never
        // capture chat content or regenerate an image while scrolling.
        gradient.frame = CGRectMake(0, 0, 4, 256);
        UIGraphicsImageRendererFormat *format = [UIGraphicsImageRendererFormat preferredFormat];
        format.scale = 1;
        format.opaque = NO;
        UIGraphicsImageRenderer *renderer = [[[UIGraphicsImageRenderer alloc]
            initWithSize:gradient.bounds.size format:format] autorelease];
        UIImage *mask = [renderer imageWithActions:^(UIGraphicsImageRendererContext *context) {
            [gradient renderInContext:context.CGContext];
        }];
        if (!mask.CGImage) return nil;
        [filter setValue:@(radius) forKey:@"inputRadius"];
        [filter setValue:(id)mask.CGImage forKey:@"inputMaskImage"];
        [filter setValue:@YES forKey:@"inputNormalizeEdges"];
        CALayer *backdrop = [backdropClass layer];
        [backdrop setValue:@[filter] forKey:@"filters"];
        return backdrop;
    } @catch (__unused NSException *exception) {
        return nil;
    }
}

@interface SRLChatEdgeBlur : UIView {
    CALayer *_backdrop;
}
- (instancetype)initAtTop:(BOOL)top;
@end

@implementation SRLChatEdgeBlur
- (instancetype)initAtTop:(BOOL)top {
    self = [super initWithFrame:CGRectZero];
    if (!self) return nil;
    self.userInteractionEnabled = NO;
    self.accessibilityElementsHidden = YES;
    self.opaque = NO;
    self.clipsToBounds = YES;
    self.autoresizingMask = UIViewAutoresizingFlexibleWidth;

    CAGradientLayer *gradient = [CAGradientLayer layer];
    gradient.startPoint = CGPointMake(0.5, top ? 0 : 1);
    gradient.endPoint = CGPointMake(0.5, top ? 1 : 0);
    // Sample smoothstep once per edge so the radius tapers gently at both ends.
    const NSUInteger steps = 16;
    NSMutableArray *colors = [NSMutableArray arrayWithCapacity:steps + 1];
    for (NSUInteger i = 0; i <= steps; i++) {
        CGFloat t = (CGFloat)i / steps;
        CGFloat alpha = 1.0 - t * t * (3.0 - 2.0 * t);
        [colors addObject:(id)[UIColor colorWithWhite:0 alpha:alpha].CGColor];
    }
    gradient.colors = colors;
    _backdrop = SRLVariableBackdrop(gradient, top ? 14.0 : 11.0);
    if (_backdrop) {
        [self.layer addSublayer:_backdrop];
    } else {
        // UIKit fallback on systems without the variable-radius filter.
        UIBlurEffect *effect = [UIBlurEffect effectWithStyle:UIBlurEffectStyleSystemUltraThinMaterial];
        UIVisualEffectView *blur = [[[UIVisualEffectView alloc] initWithEffect:effect] autorelease];
        blur.frame = self.bounds;
        blur.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
        [self addSubview:blur];
    }
    // The radius image is already baked. Fade the filtered pixels too, so
    // fine text comes into focus before the last few points of the blur.
    gradient.startPoint = CGPointMake(0.5, top ? 0.28 : 0.72);
    CALayer *effectLayer = _backdrop ?: self.layer;
    effectLayer.mask = gradient;
    return self;
}

- (void)layoutSubviews {
    [super layoutSubviews];
    [CATransaction begin];
    [CATransaction setDisableActions:YES];
    _backdrop.frame = self.bounds;
    CALayer *effectLayer = _backdrop ?: self.layer;
    effectLayer.mask.frame = self.bounds;
    [CATransaction commit];
}
@end

static char SRLChatEdgeBlurKey;
static void SRLSetChatEdgeBlur(UIView *host, CGRect frame, BOOL top) {
    SRLChatEdgeBlur *blur = objc_getAssociatedObject(host, &SRLChatEdgeBlurKey);
    if (CGRectIsEmpty(frame) || CGRectIsInfinite(frame)) {
        [blur removeFromSuperview];
        return;
    }
    if (!blur) {
        blur = [[[SRLChatEdgeBlur alloc] initAtTop:top] autorelease];
        objc_setAssociatedObject(host, &SRLChatEdgeBlurKey, blur, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    }
    if (!CGRectEqualToRect(blur.frame, frame)) blur.frame = frame;
    if (top) {
        UIView *content = SRLSubviewIvar(host, "_contentView");
        if (content && content.superview == host) {
            NSArray *siblings = host.subviews;
            if (blur.superview != host || [siblings indexOfObjectIdenticalTo:blur] < [siblings indexOfObjectIdenticalTo:content])
                [host insertSubview:blur aboveSubview:content];
        } else if (blur.superview != host) {
            [host addSubview:blur];
        }
    } else if (blur.superview != host) {
        [host insertSubview:blur atIndex:0];
    }
}

static void SRLUpdateHeaderBlur(UIViewController *vc, UIView *bar) {
    UIView *thread = gThreadVCThreadViewOff >= 0 ? SRLReadObjIvar(vc, gThreadVCThreadViewOff) : vc.viewIfLoaded;
    if (![thread isKindOfClass:UIView.class] || !thread.window || CGRectIsEmpty(thread.bounds)) return;
    CGFloat top = CGRectGetMinY(thread.bounds);
    CGFloat bottom = top + thread.safeAreaInsets.top;
    if ([bar isKindOfClass:UIView.class] && bar.window == thread.window && !bar.hidden && !CGRectIsEmpty(bar.bounds)) {
        bottom = MAX(bottom, CGRectGetMaxY([bar convertRect:bar.bounds toView:thread]));
    } else {
        CGFloat statusHeight = thread.window.safeAreaInsets.top;
        bottom = MAX(bottom, top + statusHeight + 44.0);
    }
    CGFloat height = MIN(bottom - top + 52.0, CGRectGetHeight(thread.bounds) * 0.45);
    SRLSetChatEdgeBlur(thread, CGRectMake(CGRectGetMinX(thread.bounds), top, CGRectGetWidth(thread.bounds), height), YES);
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
    UIView *bar = SRLReadObjIvar(container, gNavChildHorizontalBarOff);
    SRLUpdateHeaderBlur(SRLReadObjIvar(container, gNavChildVC_Off), bar);
    SRLApplyShadowsToMDSNavBarView(bar);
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
    BOOL refreshBar = navItem && ![objc_getAssociatedObject(navItem, kSRLFullscreenNavItemKey) boolValue];
    if (refreshBar) {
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
    } else {
        UINavigationController *nc = vcObj.navigationController;
        SRLUpdateHeaderBlur(vcObj, nc.navigationBar);
        SEL apiSel = sel_registerName("mds_navigationBarAPI");
        if ([nc respondsToSelector:apiSel]) {
            id api = ((id (*)(id, SEL))objc_msgSend)(nc, apiSel);
            SEL getBlurSel = sel_registerName("disableBlurEffect");
            SEL setBlurSel = sel_registerName("setDisableBlurEffect:");
            if (api && [api respondsToSelector:setBlurSel]) {
                SRLChatThemeState *st = SRLGetChatThemeState(vc);
                BOOL canRead = [api respondsToSelector:getBlurSel];
                BOOL disabled = canRead && ((BOOL (*)(id, SEL))objc_msgSend)(api, getBlurSel);
                if (st && !st->savedNavBarBlurState && canRead) {
                    st->prevNavBarBlurDisabled = disabled;
                    st->savedNavBarBlurState = YES;
                }
                if (!disabled) {
                    ((void (*)(id, SEL, BOOL))objc_msgSend)(api, setBlurSel, YES);
                    refreshBar = YES;
                }
            }
        }
        if (refreshBar || !objc_getAssociatedObject(nc.navigationBar, kSRLNavBarHidBgKey))
            [nc.navigationBar setNeedsLayout];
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
    if (isChat && !didHidBefore) {
        objc_setAssociatedObject(bar, kSRLNavBarHidBgKey, @YES, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    } else if (restoredAny) {
        objc_setAssociatedObject(bar, kSRLNavBarHidBgKey, nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    }
}

static void hook_threadVCViewWillAppear(id self, SEL _cmd, BOOL animated) {
    gOrigThreadVCViewWillAppear(self, _cmd, animated);
    SRLApplyFullscreenHeaderForThreadVC(self);
}

static void hook_threadVCViewDidLayout(id self, SEL _cmd) {
    gOrigThreadVCViewDidLayout(self, _cmd);
    SRLApplyFullscreenHeaderForThreadVC(self);
}

static void hook_threadVCViewWillDisappear(id self, SEL _cmd, BOOL animated) {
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

static void SRLClearComposerFill(UIView *view) {
    if (!view) return;
    if (view.opaque) view.opaque = NO;
    if (view.backgroundColor && CGColorGetAlpha(view.backgroundColor.CGColor) > 0)
        view.backgroundColor = UIColor.clearColor;
}

static void SRLUpdateComposerBlur(UIView *bar, UIView *row) {
    // LSComposerView also hosts the expandable sticker and media sheets.
    // Follow just the text/button row, including when it grows to several lines.
    if (!row || row.hidden || CGRectIsEmpty(row.bounds)) {
        row = SRLSubviewIvar(bar, "_textViewWithButtonsStackView") ?: SRLSubviewIvar(bar, "_textView");
    }
    if (!bar.window || !SRLFindThreadVCForView(bar) || row.hidden ||
        ![row isDescendantOfView:bar] || CGRectIsEmpty(row.bounds)) {
        SRLSetChatEdgeBlur(bar, CGRectZero, NO);
        return;
    }
    CGRect zone = CGRectIntersection(bar.bounds, [row convertRect:row.bounds toView:bar]);
    if (CGRectIsEmpty(zone)) {
        SRLSetChatEdgeBlur(bar, CGRectZero, NO);
        return;
    }
    CGFloat top = CGRectGetMinY(zone) - 42.0;
    if (bar.clipsToBounds) top = MAX(top, CGRectGetMinY(bar.bounds));
    CGFloat bottom = MIN(CGRectGetMaxY(bar.bounds), CGRectGetMaxY(zone) + 8.0);
    CGRect frame = CGRectMake(CGRectGetMinX(bar.bounds), top, CGRectGetWidth(bar.bounds), MAX(0, bottom - top));
    SRLSetChatEdgeBlur(bar, frame, NO);
}

static void SRLClearComposerBar(UIView *bar) {
    if (!bar) return;
    SRLClearComposerFill(bar);
    SRLClearComposerFill(SRLSubviewIvar(bar, "_composerStackView"));
    UIView *row = SRLSubviewIvar(bar, "_composerBarStackView");
    SRLClearComposerFill(row);
    UIView *blur = SRLSubviewIvar(bar, "_composerBarBlurBackgroundView");
    if (blur && blur.alpha != 0) blur.alpha = 0;
    // Preserve the native capsule and text-field decoration. Only suppress
    // the full-width backdrop behind the composer row.
    UIView *backdrop = SRLSubviewIvar(bar, "_topBackgroundView");
    if (bar.bounds.size.width > 0 && backdrop.bounds.size.width >= bar.bounds.size.width * 0.95)
        SRLClearComposerFill(backdrop);
    SRLUpdateComposerBlur(bar, row);
}

static char SRLBackdropRequested;
static void (*gComposerLayout)(id, SEL);
static void (*gComposerStackLayout)(id, SEL);
static void SRLComposerLayout(id controller, SEL cmd) {
    gComposerLayout(controller, cmd);
    UIView *bar = SRLSubviewIvar(controller, "_composerView");
    if (!bar) return;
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

// Keep UIKit's timing on the originating screen. Messenger supplies the actual
// inset, including safe-area and accessory adjustments, through LSComposerView.
@interface SRLKeyboardTransition : NSObject {
@public
    CFTimeInterval deadline;
    UIViewAnimationOptions options;
}
@end
@implementation SRLKeyboardTransition
@end

static char SRLKeyboardTransitionKey;
static void SRLKeyboardFrameWillChange(NSNotification *note) {
    UIScreen *screen = [note.object isKindOfClass:UIScreen.class] ? note.object : UIScreen.mainScreen;
    NSDictionary *info = note.userInfo;
    NSTimeInterval duration = [info[UIKeyboardAnimationDurationUserInfoKey] doubleValue];
    CGRect start = [info[UIKeyboardFrameBeginUserInfoKey] CGRectValue];
    CGRect end = [info[UIKeyboardFrameEndUserInfoKey] CGRectValue];
    NSNumber *local = info[UIKeyboardIsLocalUserInfoKey];
    // Zero-duration updates track the user's finger during an interactive drag.
    // Discard any outstanding timing immediately, including on a cancelled drag.
    SRLKeyboardTransition *transition = nil;
    if (duration > 0 && (!local || local.boolValue) && !UIAccessibilityIsReduceMotionEnabled() &&
        fabs(CGRectGetMinY(start) - CGRectGetMinY(end)) > 0.5) {
        transition = [[[SRLKeyboardTransition alloc] init] autorelease];
        transition->deadline = CACurrentMediaTime() + duration;
        NSUInteger curve = [info[UIKeyboardAnimationCurveUserInfoKey] unsignedIntegerValue];
        transition->options = (curve << 16) | UIViewAnimationOptionBeginFromCurrentState |
                              UIViewAnimationOptionAllowUserInteraction;
    }
    objc_setAssociatedObject(screen, &SRLKeyboardTransitionKey, transition, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
}

static void (*gComposerKeyboardInset)(UIView *, SEL, CGFloat);
static void SRLComposerKeyboardInset(UIView *bar, SEL cmd, CGFloat inset) {
    UIWindow *window = bar.window;
    if (!window.isKeyWindow || !SRLFindThreadVCForView(bar) || UIAccessibilityIsReduceMotionEnabled()) {
        gComposerKeyboardInset(bar, cmd, inset);
        return;
    }

    SRLKeyboardTransition *transition = objc_getAssociatedObject(window.screen, &SRLKeyboardTransitionKey);
    NSTimeInterval remaining = transition ? transition->deadline - CACurrentMediaTime() : 0;
    void (^applyInset)(void) = ^{
        gComposerKeyboardInset(bar, cmd, inset);
        SRLChatEdgeBlur *blur = objc_getAssociatedObject(bar, &SRLChatEdgeBlurKey);
        // Scrub the fade continuously when the keyboard follows a drag.
        CGFloat travel = MAX(0.0, inset - window.safeAreaInsets.bottom);
        CGFloat progress = MIN(1.0, travel / 180.0);
        blur.alpha = 1.0 - 0.14 * progress * progress * (3.0 - 2.0 * progress);
    };
    // Inherit Messenger's own animation when present. Only bridge layout passes
    // that would otherwise jump directly to the keyboard's final position.
    if (remaining <= 0 || [UIView inheritedAnimationDuration] > 0 || ![UIView areAnimationsEnabled]) {
        applyInset();
        return;
    }
    [UIView animateWithDuration:remaining delay:0 options:transition->options animations:^{
        applyInset();
        [bar.superview layoutIfNeeded];
    } completion:nil];
}

static VoidObjIMP gComposerDidChange = NULL;
static void SRLComposerDidChange(id controller, SEL cmd, id input);
static VoidNoArgIMP gComposerUnmark = NULL;
static void SRLComposerUnmark(UITextView *input, SEL cmd);

static void SRLInstallCheckedMethod(Class cls, const char *name, const char *encoding,
                                    IMP replacement, void **original) {
    if (!cls || *original) return;
    SEL sel = sel_registerName(name);
    Method m = class_getInstanceMethod(cls, sel);
    if (m && m != class_getInstanceMethod(class_getSuperclass(cls), sel) &&
        !strcmp(method_getTypeEncoding(m), encoding))
        SRLReplaceMethod(cls, name, replacement, original);
}

// All four composer pages inherit their colors from the expressions tray.
// UIKit handles system controls, while Messenger resolves its own MDS colors
// from the nearest view with a theme override (option 1 is dark in 591).
static void SRLApplyDarkTrayTheme(UIView *view) {
    if (!view) return;
    if (view.overrideUserInterfaceStyle != UIUserInterfaceStyleDark)
        view.overrideUserInterfaceStyle = UIUserInterfaceStyleDark;

    static dispatch_once_t once;
    static id darkOverride;
    static void (*setOverride)(UIView *, id);
    dispatch_once(&once, ^{
        id (*createOption)(NSInteger) = dlsym(RTLD_DEFAULT, "MDSThemeOverrideOptionCreate");
        setOverride = dlsym(RTLD_DEFAULT, "MDSThemeSetThemeOverrideForView");
        if (createOption && setOverride) darkOverride = [createOption(1) retain];
    });
    if (darkOverride) setOverride(view, darkOverride);
}

static VoidNoArgIMP gTrayDidLoad, gTrayNavDidMoveToSuperview, gTrayNavDidMoveToWindow;

static void SRLTrayDidLoad(UIViewController *controller, SEL cmd) {
    controller.overrideUserInterfaceStyle = UIUserInterfaceStyleDark;
    gTrayDidLoad(controller, cmd);
    SRLApplyDarkTrayTheme(controller.viewIfLoaded);
}

// The floating tab bar sets its own app-theme override on both attachments.
static void SRLTrayNavDidMoveToSuperview(UIView *bar, SEL cmd) {
    gTrayNavDidMoveToSuperview(bar, cmd);
    if (bar.superview) SRLApplyDarkTrayTheme(bar);
}

static void SRLTrayNavDidMoveToWindow(UIView *bar, SEL cmd) {
    gTrayNavDidMoveToWindow(bar, cmd);
    if (bar.window) SRLApplyDarkTrayTheme(bar);
}

static void SRLInstallDarkTrayHooks(void) {
    if (gTrayDidLoad && gTrayNavDidMoveToSuperview && gTrayNavDidMoveToWindow) return;
    Class tray = objc_getClass("_TtC23MSGExpressionsMediaTray37MSGExpressionsMediaTrayViewController");
    if (!tray || !objc_getClass("LSAppDelegate")) return;
    Class bar = objc_getClass("_TtC23MSGExpressionsMediaTray29MSGExpressionsFloatingNavView");
    SRLInstallCheckedMethod(tray, "viewDidLoad", "v16@0:8",
                            (IMP)SRLTrayDidLoad, (void **)&gTrayDidLoad);
    SRLInstallCheckedMethod(bar, "didMoveToSuperview", "v16@0:8",
                            (IMP)SRLTrayNavDidMoveToSuperview, (void **)&gTrayNavDidMoveToSuperview);
    SRLInstallCheckedMethod(bar, "didMoveToWindow", "v16@0:8",
                            (IMP)SRLTrayNavDidMoveToWindow, (void **)&gTrayNavDidMoveToWindow);
}

// Messenger 591 checks this before creating MSGScrollGestureView, showing the
// swipe-up hint, and updating progress. The chat's normal pan stays installed.
static BOOL SRLCanOpenDisappearingMode(__unused id cls, __unused SEL cmd,
    __unused int64_t actor, __unused int32_t type, __unused int64_t parent,
    __unused id participants, __unused id features, __unused id mailbox) {
    return NO;
}

// Both the drag and release handlers stop when the per-thread view is absent.
// This also covers a context that was created before the hooks were installed.
static id SRLNoDisappearingGestureView(__unused id context, __unused SEL cmd) {
    return nil;
}

static VoidNoArgIMP gExpirationSheetLayout;
static id (*gExpirationSections)(id, SEL);

static NSArray *SRLExpirationChoices(id controller, Ivar options) {
    if (!options || ivar_getTypeEncoding(options)[0] != '@') return nil;
    NSArray *values = object_getIvar(controller, options);
    if (![values isKindOfClass:NSArray.class] || ![values containsObject:@0]) return nil;
    for (id value in values) {
        if (![value isKindOfClass:NSNumber.class]) return nil;
    }
    return values;
}

// The sheet's _didTapRow: indexes these same two arrays. Disable duration taps
// while leaving the current selection visible and the zero-duration row usable.
static void SRLLayoutExpirationSheet(id sheet, SEL cmd) {
    gExpirationSheetLayout(sheet, cmd);
    Class cls = object_getClass(sheet);
    Ivar gestures = class_getInstanceVariable(cls, "_gestureRecognizers");
    if (!gestures || ivar_getTypeEncoding(gestures)[0] != '@') return;
    NSArray *taps = object_getIvar(sheet, gestures);
    Ivar options = class_getInstanceVariable(cls, "_uniqueMessageExpirationDurationOptions");
    NSArray *values = SRLExpirationChoices(sheet, options);
    if (![taps isKindOfClass:NSArray.class] || taps.count != values.count) return;
    for (NSUInteger i = 0; i < values.count; i++) {
        UIGestureRecognizer *tap = taps[i];
        if ([values[i] intValue] <= 0 || ![tap isKindOfClass:UITapGestureRecognizer.class]) continue;
        tap.enabled = NO;
        tap.view.accessibilityTraits |= UIAccessibilityTraitNotEnabled;
        tap.view.alpha = 0.45;
    }
}

// The full settings page captures each duration when building the section.
// Only filter its display choices. Keep the actual timer and the initial value
// intact so opening and closing the page cannot change a conversation.
static id SRLExpirationSections(id controller, SEL cmd) {
    Class cls = object_getClass(controller);
    Ivar options = class_getInstanceVariable(cls, "_uniqueMessageExpirationDurationOptions");
    Ivar selection = class_getInstanceVariable(cls, "_messageExpirationDurationOptionInSeconds");
    NSArray *values = SRLExpirationChoices(controller, options);
    if (!values || !selection || strcmp(ivar_getTypeEncoding(selection), "i"))
        return gExpirationSections(controller, cmd);

    int32_t seconds;
    memcpy(&seconds, (const uint8_t *)controller + ivar_getOffset(selection), sizeof(seconds));
    BOOL showCurrent = seconds > 0 && [values containsObject:@(seconds)];
    NSArray *visible = showCurrent ? @[@0, @(seconds)] : @[@0];
    if ([visible isEqualToArray:values]) return gExpirationSections(controller, cmd);
    [values retain];
    @try {
        object_setIvarWithStrongDefault(controller, options, visible);
        return gExpirationSections(controller, cmd);
    } @finally {
        object_setIvarWithStrongDefault(controller, options, values);
        [values release];
    }
}

static void SRLInstallDisappearingMessageHooks(void) {
    static IMP originalCanOpen, originalGestureView;
    if (originalCanOpen && originalGestureView && gExpirationSheetLayout && gExpirationSections) return;
    if (!objc_getClass("LSAppDelegate")) return;
    SRLInstallCheckedMethod(object_getClass(objc_getClass("MSGDisappearingModePluginEntryPointsHelpers")),
        "canViewerOpenDisappearingModeWithActorID:threadType:parentThreadKey:participants:threadFeatures:mailbox:",
        "B60@0:8q16i24q28@36@44@52", (IMP)SRLCanOpenDisappearingMode, (void **)&originalCanOpen);
    SRLInstallCheckedMethod(objc_getClass("MSGDisappearingModePerThreadContext"),
        "scrollGestureView", "@16@0:8", (IMP)SRLNoDisappearingGestureView, (void **)&originalGestureView);
    SRLInstallCheckedMethod(objc_getClass("MSGMessageExpirationBottomSheetViewController"),
        "viewDidLayoutSubviews", "v16@0:8", (IMP)SRLLayoutExpirationSheet, (void **)&gExpirationSheetLayout);
    SRLInstallCheckedMethod(objc_getClass("MSGMessageExpirationViewController"),
        "_SectionsModel", "@16@0:8", (IMP)SRLExpirationSections, (void **)&gExpirationSections);
}

static void SRLInstallLiquidTabs(void);
static void SRLInstallLocalPinFallback(void);
static void SRLInstallSwitcherCapture(void);
static void SRLInstallHooksIfReady(void) {
    os_unfair_lock_lock(&gInstallLock);
    SRLInstallDarkTrayHooks();
    SRLInstallLiquidTabs();
    SRLInstallDisappearingMessageHooks();
    SRLInstallLocalPinFallback();
    SRLInstallSwitcherCapture();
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
    SRLInstallCheckedMethod(objc_getClass("LSComposerView"), "setKeyboardBottomInset:",
        "v24@0:8d16", (IMP)SRLComposerKeyboardInset, (void **)&gComposerKeyboardInset);
    if (!gComposerDidChange)
        SRLReplaceMethod(objc_getClass("LSComposerViewController"), "textViewDidChange:",
                         (IMP)SRLComposerDidChange, (void **)&gComposerDidChange);
    if (!gComposerUnmark) {
        Class input = objc_getClass("LSTextView");
        SEL unmark = @selector(unmarkText);
        Method method = class_getInstanceMethod(input, unmark);
        if (method && !strcmp(method_getTypeEncoding(method), "v16@0:8")) {
            // LSTextView inherits unmarkText on Messenger 591. Override only
            // the subclass, leaving the shared UITextView implementation alone.
            gComposerUnmark = (VoidNoArgIMP)method_getImplementation(method);
            if (!class_addMethod(input, unmark, (IMP)SRLComposerUnmark, method_getTypeEncoding(method)))
                class_replaceMethod(input, unmark, (IMP)SRLComposerUnmark, method_getTypeEncoding(method));
        }
    }
    if (!gChatInstalled) SRLInstallChatHooksLocked();
    os_unfair_lock_unlock(&gInstallLock);
}

// Registration synchronously enumerates all previously loaded images. A
// single scan after registration covers those, including lazy dependencies.
static _Atomic(BOOL) gWatchNewImages;
static void SRLImageAddedCallback(const struct mach_header *mh, intptr_t vmaddr_slide) {
    (void)mh;
    (void)vmaddr_slide;
    if (atomic_load_explicit(&gWatchNewImages, memory_order_relaxed)) SRLInstallHooksIfReady();
}

// Messenger uses semantic MDS colors. Facebook uses the window's UIKit tint.
static BOOL SRLIsFacebookApp(void) {
    return [NSBundle.mainBundle.executablePath.lastPathComponent isEqualToString:@"Facebook"];
}

#import "W00TPerformance.h"

static NSString *SRLAccentKey(void) {
    return SRLIsFacebookApp() ? W00TFacebookAccentKey : @"W00TLocalMessengerAccent_v2";
}

static NSInteger SRLSelectedAccent(void) {
    return W00TAccentRow(SRLAccentKey());
}

// LightSpeedCore 591 resolves both colorForMDSColor: and the forView: variant
// through forTraitCollection:. Render only the IDs in its accent table.
static _Atomic(NSInteger) gMessengerAccentRow = -1;
static NSInteger gMessengerBadgeAccent;
static BOOL gMessengerPresencePalette;
static Class gAppThemeClass, gThreadThemeClass, gLSThreadThemeClass;
static ptrdiff_t gDefaultChromeOffset = -1;
static UIColor *(*gOriginalMDSColor)(id, SEL, NSInteger, UITraitCollection *);
static id (*gOriginalMDSViewKey)(id, SEL, UIView *);
static id (*gOriginalMDSKey)(id, SEL);

static BOOL SRLUsesAppAccent(id theme) {
    if (object_getClass(theme) == gAppThemeClass) return YES;
    if (object_getClass(theme) != gThreadThemeClass || gDefaultChromeOffset < 0) return NO;
    id thread = ((id (*)(id, SEL))objc_msgSend)(theme, sel_registerName("threadTheme"));
    if (![thread isKindOfClass:gLSThreadThemeClass]) return NO;
    // The default thread factory sets this marker. Custom colors and wallpapers
    // belong to the conversation, even when its background is a solid color.
    BOOL usesDefault = NO;
    memcpy(&usesDefault, (const uint8_t *)thread + gDefaultChromeOffset, sizeof(usesDefault));
    return usesDefault && !((BOOL (*)(id, SEL))objc_msgSend)(thread, sel_registerName("hasCustomizedBackground"));
}

static UIColor *SRLActivityTimeColor(UIColor *accent, id theme, UITraitCollection *traits) {
    // Lift dark swatches for the small minute count while keeping their hue.
    if (SRLMDSThemeOption(theme) != 1 || SRLColorLuminance(accent, traits) >= 0.5) return accent;
    CGFloat hue, saturation;
    if (![accent getHue:&hue saturation:&saturation brightness:NULL alpha:NULL]) return accent;
    return [UIColor colorWithHue:hue saturation:MIN(saturation, 0.75) brightness:1 alpha:1];
}

static UIColor *SRLMessengerColor(id theme, SEL cmd, NSInteger token, UITraitCollection *traits) {
    NSInteger row = atomic_load(&gMessengerAccentRow);
    if (row >= 0) {
        // MSGThreadRowCell uses badge.accent for the unread timestamp and dot.
        if (gMessengerBadgeAccent > 0 && token == gMessengerBadgeAccent && SRLUsesAppAccent(theme))
            return SRLAccentColor(row);
        switch (token) {
            // MDSAvatarView draws the online dot and the recently-active
            // label directly into the avatar, each with its own color ID.
            case 10108: // online dot
            case 10113: // badge.active
            case 10037: // recent activity text, e.g. 7′
            case 10114: { // recent activity background
                if (!gMessengerPresencePalette || !SRLUsesAppAccent(theme)) break;
                UIColor *accent = SRLAccentColor(row);
                if (token == 10037) return SRLActivityTimeColor(accent, theme, traits);
                if (token == 10114) {
                    UIColor *background = gOriginalMDSColor(theme, cmd, token, traits);
                    if (!background) return nil;
                    if (traits) background = [background resolvedColorWithTraitCollection:traits];
                    return [accent colorWithAlphaComponent:CGColorGetAlpha(background.CGColor)];
                }
                return accent;
            }
            case 10032:
            case 10036: // app tint
            case 10043: // button.primary
            case 10044: // translucent primary
            case 10096: // icon.accent
            case 10097:
            case 10106: // icon.selected
            case 10128:
            case 10129:
                if (SRLUsesAppAccent(theme)) {
                    UIColor *color = SRLAccentColor(row);
                    return token == 10044 ? [color colorWithAlphaComponent:38.0 / 255.0] : color;
                }
                break;
        }
    }
    return gOriginalMDSColor(theme, cmd, token, traits);
}

// Preserve the native light/dark and accessibility distinctions when caching
// rendered icons. View keys can be opaque NSCopying values or strings.
static id SRLAccentCacheKey(id theme, id key) {
    NSInteger row = atomic_load(&gMessengerAccentRow);
    if (row < 0 || !key || !SRLUsesAppAccent(theme)) return key;
    if ([key isKindOfClass:NSString.class]) return [key stringByAppendingFormat:@"-w00t-%ld", (long)row];
    if ([key isKindOfClass:objc_getClass("MDSThemeValueCacheKey")]) return @[key, @(row)];
    return key;
}

static id SRLMessengerViewKey(id theme, SEL cmd, UIView *view) {
    return SRLAccentCacheKey(theme, gOriginalMDSViewKey(theme, cmd, view));
}

static id SRLMessengerKey(id theme, SEL cmd) {
    return SRLAccentCacheKey(theme, gOriginalMDSKey(theme, cmd));
}

// The iOS 26 SwiftUI strip sits in Messenger's existing floating bar so it
// follows navigation transitions, safe areas and the trailing accessory.
@interface W00TLiquidTabs : NSObject
+ (void)syncBar:(UIView *)bar indicator:(UIView *)indicator accent:(UIColor *)accent;
@end

static VoidNoArgIMP gModernTabLayout;
static void (*gModernTabSelected)(UIControl *, SEL, BOOL);
static Class gModernTabClass;
static Ivar gTabIndicator;

static void SRLModernTabLayout(UIView *bar, SEL cmd) {
    gModernTabLayout(bar, cmd);
    // The Swift optional is a strong UIView reference. Match it to a live
    // child before passing it to Swift, even while MDS rebuilds the buttons.
    ptrdiff_t offset = ivar_getOffset(gTabIndicator);
    if (offset < 0 || (size_t)offset + sizeof(id) > class_getInstanceSize(gModernTabClass)) return;
    const void *pointer = NULL;
    memcpy(&pointer, (const uint8_t *)bar + offset, sizeof(pointer));
    UIView *indicator = nil;
    for (UIView *child in bar.subviews) {
        if ((const void *)child == pointer) {
            indicator = child;
            break;
        }
    }
    NSInteger row = atomic_load(&gMessengerAccentRow);
    [W00TLiquidTabs syncBar:bar indicator:indicator accent:row >= 0 ? SRLAccentColor(row) : nil];
}

static void SRLModernTabSelected(UIControl *button, SEL cmd, BOOL selected) {
    BOOL changed = button.isSelected != selected;
    gModernTabSelected(button, cmd, selected);
    // Programmatic tab changes go through the same button setter as taps.
    if (changed && [button.superview isKindOfClass:gModernTabClass]) [button.superview setNeedsLayout];
}

static void SRLInstallLiquidTabs(void) {
    if (gModernTabLayout && gModernTabSelected) return;
    if (@available(iOS 26.0, *)) {
        if (!objc_getClass("LSAppDelegate")) return;
        Class bar = objc_getClass("_TtC15MDSModernTabBar15MDSModernTabBar");
        Class button = objc_getClass("_TtC15MDSModernTabBar21MDSModernTabBarButton");
        if (!bar || !button) return;
        Ivar indicator = class_getInstanceVariable(bar, "selectionIndicatorView");
        if (!indicator) return;
        gModernTabClass = bar;
        gTabIndicator = indicator;
        SRLInstallCheckedMethod(bar, "layoutSubviews", "v16@0:8",
                                (IMP)SRLModernTabLayout, (void **)&gModernTabLayout);
        SRLInstallCheckedMethod(button, "setSelected:", "v20@0:8B16",
                                (IMP)SRLModernTabSelected, (void **)&gModernTabSelected);
    }
}

static void SRLRefreshMessengerAccent(UIWindow *window) {
    if (!window.rootViewController || window.windowLevel != UIWindowLevelNormal) return;
    for (NSString *name in @[@"mds_setNeedsThemeUpdateRecursively:", @"mds_updateThemeIfNeededRecursively:"]) {
        SEL action = NSSelectorFromString(name);
        Method method = class_getInstanceMethod(object_getClass(window), action);
        if (method && !strcmp(method_getTypeEncoding(method), "v20@0:8B16"))
            ((void (*)(id, SEL, BOOL))objc_msgSend)(window, action, YES);
    }
}

// Install on the main thread once the UI is loaded. Verify the host's semantic
// color map before using the numeric IDs, including on repackaged builds.
static void SRLInstallMessengerAccent(UIWindow *window) {
    if (gOriginalMDSColor || SRLIsFacebookApp()) return;
    Class colors = objc_getClass("MDSColorBloks");
    SEL map = sel_registerName("serverStringToMDSColorDictionary");
    Method getter = class_getClassMethod(colors, map);
    if (!getter || strcmp(method_getTypeEncoding(getter), "@16@0:8")) return;
    NSDictionary *ids = ((id (*)(id, SEL))objc_msgSend)(colors, map);
    if (![ids isKindOfClass:NSDictionary.class] || ![ids[@"button.primary"] isEqual:@10043] ||
        ![ids[@"icon.accent"] isEqual:@10096] || ![ids[@"icon.selected"] isEqual:@10106]) return;

    NSNumber *badge = ids[@"badge.accent"]; // 10115 on Messenger 591
    if ([badge isKindOfClass:NSNumber.class]) gMessengerBadgeAccent = badge.integerValue;
    // Only badge.active is named in the server map for this avatar palette.
    gMessengerPresencePalette = [ids[@"badge.active"] isEqual:@10113];
    gAppThemeClass = objc_getClass("MDSTheme");
    gThreadThemeClass = objc_getClass("MSGThreadTheme");
    gLSThreadThemeClass = objc_getClass("LSThreadTheme");
    Ivar flag = class_getInstanceVariable(gLSThreadThemeClass, "_defaultChromeAccentEligible");
    Method source = class_getInstanceMethod(gThreadThemeClass, sel_registerName("threadTheme"));
    Method custom = class_getInstanceMethod(gLSThreadThemeClass, sel_registerName("hasCustomizedBackground"));
    if (flag && !strcmp(ivar_getTypeEncoding(flag), "B") &&
        source && !strcmp(method_getTypeEncoding(source), "@16@0:8") &&
        custom && !strcmp(method_getTypeEncoding(custom), "B16@0:8"))
        gDefaultChromeOffset = ivar_getOffset(flag);

    SRLInstallCheckedMethod(gAppThemeClass, "colorForMDSColor:forTraitCollection:", "@32@0:8q16@24",
                            (IMP)SRLMessengerColor, (void **)&gOriginalMDSColor);
    if (!gOriginalMDSColor) return;
    SRLInstallCheckedMethod(gAppThemeClass, "cacheKeyForView:", "@24@0:8@16",
                            (IMP)SRLMessengerViewKey, (void **)&gOriginalMDSViewKey);
    SRLInstallCheckedMethod(gAppThemeClass, "cacheKey", "@16@0:8",
                            (IMP)SRLMessengerKey, (void **)&gOriginalMDSKey);
    NSInteger row = SRLSelectedAccent();
    atomic_store(&gMessengerAccentRow, row);
    if (row >= 0) SRLRefreshMessengerAccent(window);
}

static void SRLApplyAccent(UIWindow *window) {
    if (!window) return;
    NSInteger row = SRLSelectedAccent();
    if (!SRLIsFacebookApp()) {
        if (!gOriginalMDSColor) return;
        atomic_store(&gMessengerAccentRow, row);
        // A legacy application window can be active without a UIWindowScene.
        SRLRefreshMessengerAccent(window);
        for (UIScene *scene in UIApplication.sharedApplication.connectedScenes) {
            if (![scene isKindOfClass:UIWindowScene.class]) continue;
            UIWindow *other = ((UIWindowScene *)scene).keyWindow;
            if (other && other != window) SRLRefreshMessengerAccent(other);
        }
        return;
    }
    W00TApplyFacebookTint(window, row);
}

@interface SRLAccentPicker : UITableViewController <UIGestureRecognizerDelegate>
@end

@implementation SRLAccentPicker
+ (BOOL)gestureRecognizer:(UIGestureRecognizer *)gesture shouldReceiveTouch:(UITouch *)touch {
    return W00TIsAppThemeTouch(touch);
}

+ (void)openPicker:(UIGestureRecognizer *)gesture {
    W00TPresentAccentPicker(gesture, self);
}

- (void)viewDidLoad {
    [super viewDidLoad];
    self.title = SRLIsFacebookApp() ? @"Chủ đề của ứng dụng" : @"Màu nhấn cục bộ";
    self.tableView.rowHeight = MAX(46, [UIFont preferredFontForTextStyle:UIFontTextStyleBody].lineHeight + 20);
    self.navigationItem.rightBarButtonItem = [[[UIBarButtonItem alloc]
        initWithBarButtonSystemItem:UIBarButtonSystemItemDone target:self action:@selector(closePicker)] autorelease];
    if (!SRLIsFacebookApp() && !gOriginalMDSColor) {
        UILabel *message = [[[UILabel alloc] init] autorelease];
        message.text = @"Bản Messenger này chưa hỗ trợ màu nhấn cục bộ.";
        message.textAlignment = NSTextAlignmentCenter;
        message.textColor = UIColor.secondaryLabelColor;
        message.numberOfLines = 0;
        self.tableView.backgroundView = message;
        return;
    }
    [self updateSelectionTint];
    [self.tableView registerClass:[UITableViewCell class] forCellReuseIdentifier:@"accent"];
}

- (void)updateSelectionTint {
    UIColor *color = W00TPickerTint(SRLSelectedAccent());
    self.tableView.tintColor = color;
    self.navigationController.navigationBar.tintColor = color;
}

- (void)closePicker {
    [self dismissViewControllerAnimated:YES completion:nil];
}

- (NSString *)tableView:(UITableView *)tableView titleForFooterInSection:(NSInteger)section {
    if (!gOriginalMDSColor) return nil;
    return @"Màu chỉ áp dụng trên thiết bị này. Cuộc trò chuyện có chủ đề riêng sẽ giữ màu của chủ đề đó.";
}

- (NSInteger)tableView:(UITableView *)tableView numberOfRowsInSection:(NSInteger)section {
    if (!SRLIsFacebookApp() && !gOriginalMDSColor) return 0;
    return SRLAccentCount + 1;
}

- (UITableViewCell *)tableView:(UITableView *)tableView cellForRowAtIndexPath:(NSIndexPath *)path {
    return W00TAccentCell(tableView, path, SRLSelectedAccent());
}

- (void)tableView:(UITableView *)tableView didSelectRowAtIndexPath:(NSIndexPath *)path {
    [[NSUserDefaults standardUserDefaults] setInteger:path.row forKey:SRLAccentKey()];
    SRLApplyAccent(self.view.window);
    [self updateSelectionTint];
    [tableView reloadData];
}
@end

static void SRLAttachAccentPicker(UIWindow *window) {
    if (!window || window.windowLevel != UIWindowLevelNormal || !window.rootViewController) return;
    W00TAttachFacebookGestures(window, SRLAccentPicker.class);
    SRLApplyAccent(window);
}

// Messenger-only local shortcuts, independent of the server's pinned threads.
static NSString * const SRLPinsKey = @"SRLLocalPins_v1";
static char SRLPinRequestKey, SRLInboxButtonKey;
static NSHashTable *SRLInboxHosts;
static NSUInteger SRLInboxPinCount = NSNotFound;
static void SRLUpdateInboxButton(UIViewController *host);
typedef void (*SRLRowAction)(id, SEL, id, id, id, int64_t, int64_t, double, id);
static SRLRowAction SRLNativePinRow, SRLNativeUnpinRow;
static int (*SRLNativePinnedCount)(id, SEL, id);
static void (*SRLNativePinLimit)(id, SEL, id, id);
static void (*SRLNativePinKey)(id, SEL, id, int64_t, int64_t, int, id, BOOL, id);
static void (*SRLInboxLayout)(id, SEL);

static void SRLPinsChanged(NSUInteger count) {
    SRLInboxPinCount = count;
    for (UIViewController *host in SRLInboxHosts.allObjects) SRLUpdateInboxButton(host);
}

// Pins are mirrored to Library/W00TPins.plist; a Messenger reset that drops
// the app's defaults restores them from there on the next launch.
static NSURL *SRLPinsBackupURL(void) {
    NSURL *library = [NSFileManager.defaultManager URLsForDirectory:NSLibraryDirectory
                                                          inDomains:NSUserDomainMask].firstObject;
    return [library URLByAppendingPathComponent:@"W00TPins.plist"];
}

static void SRLSavePins(NSArray *pins) {
    [NSUserDefaults.standardUserDefaults setObject:pins forKey:SRLPinsKey];
    [pins writeToURL:SRLPinsBackupURL() error:nil];
    SRLPinsChanged(pins.count);
}

static void SRLRestorePins(void) {
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        NSUserDefaults *defaults = NSUserDefaults.standardUserDefaults;
        if ([defaults objectForKey:SRLPinsKey]) return;
        NSArray *pins = [NSArray arrayWithContentsOfURL:SRLPinsBackupURL() error:nil];
        if (!pins.count) return;
        [defaults setObject:pins forKey:SRLPinsKey];
        SRLPinsChanged(pins.count);
    });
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
    SRLSavePins(pins);
}

static NSDictionary *SRLPinRowInfo(id row) {
    // MSGThreadListActionFavoriteActionHandler receives a wrapper on 591.
    // The identifier and title belong to its inboxModel.
    SEL modelSel = sel_registerName("inboxModel");
    Method modelMethod = class_getInstanceMethod(object_getClass(row), modelSel);
    if (modelMethod && !strcmp(method_getTypeEncoding(modelMethod), "@16@0:8")) {
        id model = ((id (*)(id, SEL))objc_msgSend)(row, modelSel);
        if (model && [model respondsToSelector:sel_registerName("threadKey")]) row = model;
    }
    SEL keySel = sel_registerName("threadKey"), nameSel = sel_registerName("threadName");
    Method keyMethod = class_getInstanceMethod(object_getClass(row), keySel);
    if (!keyMethod || strcmp(method_getTypeEncoding(keyMethod), "q16@0:8")) return nil;
    int64_t key = ((int64_t (*)(id, SEL))objc_msgSend)(row, keySel);
    if (!key) {
        SEL fbID = sel_registerName("threadFbId");
        Method fallback = class_getInstanceMethod(object_getClass(row), fbID);
        if (fallback && !strcmp(method_getTypeEncoding(fallback), "q16@0:8"))
            key = ((int64_t (*)(id, SEL))objc_msgSend)(row, fbID);
    }
    if (!key) return nil;
    Method nameMethod = class_getInstanceMethod(object_getClass(row), nameSel);
    id name = nameMethod && !strcmp(method_getTypeEncoding(nameMethod), "@16@0:8")
        ? ((id (*)(id, SEL))objc_msgSend)(row, nameSel) : nil;
    return @{@"id":@(key).stringValue, @"name":[name isKindOfClass:NSString.class] ? name : @""};
}

static NSString * const SRLActivePin = @"W00T.activeInboxPin";
static int SRLReadPinnedCount(id cls, SEL cmd, id mailbox) {
    int count = SRLNativePinnedCount(cls, cmd, mailbox);
    NSDictionary *request = NSThread.currentThread.threadDictionary[SRLActivePin];
    // Only record during an explicit Pin action. Do not change Messenger's
    // count or rely on its asynchronous warning to commit a local pin.
    if (count >= 3 && request) {
        dispatch_async(dispatch_get_main_queue(), ^{ SRLRecordPin(request, NO); });
    }
    return count;
}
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
    if (SRLNativePinRow && SRLNativePinLimit && SRLInboxLayout && SRLNativePinKey && SRLNativeUnpinRow && SRLNativePinnedCount) return;
    Class meta = object_getClass(objc_getClass("MSGThreadListActionFavoriteActionHandler"));
    if (!meta) return;
    const char *row = "handleWithMailbox:inboxRow:navigationCoordinator:clickTarget:unitType:delay:actionCompletion:";
    const char *limit = "presentTooManyThreadsAlertViewWithNavigationCoordinator:handler:";
    Method a = class_getInstanceMethod(meta, sel_registerName(row));
    Method b = class_getInstanceMethod(meta, sel_registerName(limit));
    if (!a || !b || strcmp(method_getTypeEncoding(a), "v72@0:8@16@24@32q40q48d56@?64") ||
        strcmp(method_getTypeEncoding(b), "v32@0:8@16@?24")) return;
    SRLInstallCheckedMethod(meta, "pinnedMuseRowCountForMailbox:", "i24@0:8@16",
        (IMP)SRLReadPinnedCount, (void **)&SRLNativePinnedCount);
    SRLInstallCheckedMethod(objc_getClass("MSGInboxViewController"), "viewDidLayoutSubviews",
        "v16@0:8", (IMP)SRLLayoutInbox, (void **)&SRLInboxLayout);
    SRLInstallCheckedMethod(meta,
        "favoriteThreadWithMailbox:threadKeyOfThreadsTable:mailboxType:threadType:navigationCoordinator:shouldFailSilently:actionCompletion:",
        "v64@0:8@16q24q32i40@44B52@?56", (IMP)SRLPinByKey, (void **)&SRLNativePinKey);
    SRLInstallCheckedMethod(object_getClass(objc_getClass("MSGThreadListActionUnfavoriteActionHandler")),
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
@interface SRLStickerBatch : NSObject {
    NSHashTable<UIImage *> *_encodedImages;
}
@property(nonatomic, retain) NSMutableOrderedSet *artwork;
@property(nonatomic, retain) NSHashTable *picker;
@property(nonatomic, assign) NSUInteger misses;
@property(nonatomic, assign) NSUInteger ticks;
@end

static UIView *SRLStickerGrid(UIView *view) {
    if (view.hidden || view.alpha < 0.01 || !view.window) return nil;
    if ([view isKindOfClass:UICollectionView.class]) {
        for (UICollectionViewCell *cell in ((UICollectionView *)view).visibleCells) {
            if (![cell isKindOfClass:NSClassFromString(@"LSStickerPickerCollectionViewCell")] &&
                ![cell isKindOfClass:NSClassFromString(@"MSGStickerListCell")]) continue;
            CGRect visible = [cell convertRect:cell.bounds toView:view.window];
            if (CGRectIntersectsRect(visible, view.window.bounds)) return view;
        }
    }
    for (UIView *child in view.subviews.reverseObjectEnumerator) {
        UIView *grid = SRLStickerGrid(child);
        if (grid) return grid;
    }
    if ([view isKindOfClass:NSClassFromString(@"LSStickerPickerPackCollectionView")] &&
        CGRectIntersectsRect([view convertRect:view.bounds toView:view.window], view.window.bounds)) return view;
    return nil;
}

@implementation SRLStickerBatch
- (void)dealloc {
    [_artwork release];
    [_picker release];
    [_encodedImages release];
    [super dealloc];
}
- (void)collect:(NSArray *)images {
    // Visible cells often keep the same UIImage for many collection ticks.
    // Remember the identity weakly so offscreen artwork can be released.
    if (!_encodedImages) {
        _encodedImages = [[NSHashTable alloc] initWithOptions:NSPointerFunctionsWeakMemory |
                            NSPointerFunctionsObjectPointerPersonality capacity:0];
    }
    for (UIImage *image in images) {
        if (self.artwork.count >= 150) break;
        if ([_encodedImages containsObject:image]) continue;
        @autoreleasepool {
            NSData *png = UIImagePNGRepresentation(image);
            if (!png.length) continue;
            [_encodedImages addObject:image];
            if (png.length <= 512 * 1024) [self.artwork addObject:png];
        }
    }
}
@end

static UICollectionViewCell *SRLStickerCellAtPoint(UIView *hit, CGPoint point) {
    for (UIView *view = hit; view; view = view.superview) {
        if ([view isKindOfClass:UIControl.class]) return nil;
        if (![view isKindOfClass:UICollectionView.class]) continue;
        UICollectionView *grid = (UICollectionView *)view;
        // The window recognizer sees every tap. Ordinary selectable lists
        // already have their own handler and need no cell hit-testing here.
        if (grid.allowsSelection || grid.dragging || grid.decelerating || grid.isEditing) return nil;
        NSIndexPath *path = [grid indexPathForItemAtPoint:[hit.window convertPoint:point toView:grid]];
        UICollectionViewCell *cell = path ? [grid cellForItemAtIndexPath:path] : nil;
        if ([cell isKindOfClass:NSClassFromString(@"LSStickerPickerCollectionViewCell")] ||
            [cell isKindOfClass:NSClassFromString(@"MSGStickerListCell")]) return cell;
    }
    return nil;
}

static UICollectionView *SRLStickerCollection(UIView *cell) {
    for (UIView *parent = cell.superview; parent; parent = parent.superview) {
        if ([parent isKindOfClass:UICollectionView.class]) return (UICollectionView *)parent;
    }
    return nil;
}

static BOOL SRLSelectSticker(UICollectionViewCell *cell) {
    if (!cell.window) return NO;
    UICollectionView *grid = SRLStickerCollection(cell);
    NSIndexPath *path = [grid indexPathForCell:cell];
    id<UICollectionViewDelegate> delegate = grid.delegate;
    if (!path || grid.dragging || grid.decelerating || grid.isEditing ||
        ![delegate respondsToSelector:@selector(collectionView:didSelectItemAtIndexPath:)]) return NO;
    if ([delegate respondsToSelector:@selector(collectionView:shouldSelectItemAtIndexPath:)] &&
        ![delegate collectionView:grid shouldSelectItemAtIndexPath:path]) return NO;
    if ([grid cellForItemAtIndexPath:path] != cell) return NO;
    [delegate collectionView:grid didSelectItemAtIndexPath:path];
    return YES;
}

static void SRLStickerLog(NSString *format, ...) NS_FORMAT_FUNCTION(1, 2);

// Imported stickers are mirrored in three containers. Messenger's reset paths
// clear some of its folders; any surviving copy restores the others.
static NSArray<NSURL *> *SRLStickerDirectories(void) {
    static NSArray *directories;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        NSMutableArray *list = [NSMutableArray array];
        const NSSearchPathDirectory kinds[] = {NSApplicationSupportDirectory, NSLibraryDirectory, NSDocumentDirectory};
        for (size_t i = 0; i < sizeof(kinds) / sizeof(kinds[0]); i++) {
            NSURL *root = [NSFileManager.defaultManager URLsForDirectory:kinds[i] inDomains:NSUserDomainMask].firstObject;
            if (root) [list addObject:[root URLByAppendingPathComponent:@"W00TStickers" isDirectory:YES]];
        }
        directories = [list copy];
    });
    return directories;
}

static NSString *SRLStickerFileName(NSData *png) {
    unsigned char digest[CC_SHA256_DIGEST_LENGTH];
    CC_SHA256(png.bytes, (CC_LONG)png.length, digest);
    NSMutableString *name = [NSMutableString stringWithCapacity:CC_SHA256_DIGEST_LENGTH * 2 + 4];
    for (NSUInteger i = 0; i < sizeof(digest); i++) [name appendFormat:@"%02x", digest[i]];
    [name appendString:@".png"];
    return name;
}

// Messenger 591 uses the first 16 hex digits of the SHA-256 as the file-friendly
// ID. Index existing imports once so repeated taps don't scan the folders.
static const NSUInteger SRLStickerKeyLength = 16;
static BOOL SRLStoreSticker(NSData *png);
static NSMutableDictionary<NSString *, NSURL *> *SRLStickerSources(void) {
    static NSMutableDictionary *sources;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        sources = [[NSMutableDictionary alloc] init];
        NSMutableDictionary *copies = [NSMutableDictionary dictionary];
        for (NSURL *directory in SRLStickerDirectories()) {
            for (NSString *name in [NSFileManager.defaultManager contentsOfDirectoryAtPath:directory.path error:nil]) {
                if (name.length != CC_SHA256_DIGEST_LENGTH * 2 + 4 || ![name hasSuffix:@".png"]) continue;
                NSURL *file = [directory URLByAppendingPathComponent:name];
                NSString *key = [name substringToIndex:SRLStickerKeyLength];
                if (!sources[key]) sources[key] = file;
                NSMutableArray *list = copies[name];
                if (!list) copies[name] = list = [NSMutableArray array];
                [list addObject:file];
            }
        }
        // Rewrite copies missing from a mirror from the first intact one.
        NSUInteger mirrors = SRLStickerDirectories().count;
        NSMutableArray *damaged = [NSMutableArray array];
        for (NSArray *list in copies.allValues) if (list.count < mirrors) [damaged addObject:list];
        if (!damaged.count) return;
        dispatch_async(dispatch_get_global_queue(QOS_CLASS_BACKGROUND, 0), ^{
            NSUInteger healed = 0;
            for (NSArray *list in damaged) {
                @autoreleasepool {
                    for (NSURL *file in list) {
                        NSData *png = [NSData dataWithContentsOfURL:file];
                        if (!png.length || ![SRLStickerFileName(png) isEqualToString:file.lastPathComponent]) continue;
                        if (SRLStoreSticker(png)) healed++;
                        break;
                    }
                }
            }
            SRLStickerLog(@"mirror: healed %lu/%lu stickers", (unsigned long)healed, (unsigned long)damaged.count);
        });
    });
    return sources;
}

static BOOL SRLStoreSticker(NSData *png) {
    if (!png.length || png.length > UINT32_MAX) return NO;
    NSString *name = SRLStickerFileName(png);
    NSFileManager *fm = NSFileManager.defaultManager;
    NSURL *stored = nil;
    for (NSURL *directory in SRLStickerDirectories()) {
        NSURL *file = [directory URLByAppendingPathComponent:name];
        BOOL ok = [[fm attributesOfItemAtPath:file.path error:nil] fileSize] == png.length;
        if (!ok) ok = [fm createDirectoryAtURL:directory withIntermediateDirectories:YES attributes:nil error:nil] &&
                      [png writeToURL:file options:NSDataWritingAtomic error:nil];
        if (ok && !stored) stored = file;
    }
    if (!stored) return NO;
    NSMutableDictionary *sources = SRLStickerSources();
    @synchronized (sources) {
        sources[[name substringToIndex:SRLStickerKeyLength]] = stored;
    }
    return YES;
}

static NSArray<NSURL *> *SRLSavedStickerFiles(void) {
    NSMutableDictionary *sources = SRLStickerSources();
    @synchronized (sources) {
        return sources.allValues;
    }
}

// Messenger 591 has no exported constructor for the local asset or the
// collection update. Use the same model initializers as its cutout editor
// only for this exact LightSpeedCore image.
static const uint8_t *SRLStickerCore(void) {
    // Cached: the saveWithMailbox hook below moves the IMP this check reads.
    static const uint8_t *cached;
    if (cached) return cached;
    Class store = NSClassFromString(@"MSGLocalAssetsStore");
    Method save = class_getClassMethod(store, sel_registerName("saveWithMailbox:input:onSaveResult:"));
    Dl_info info;
    if (!save || !dladdr((void *)method_getImplementation(save), &info)) return NULL;
    const struct mach_header_64 *header = info.dli_fbase;
    if (!header || header->magic != MH_MAGIC_64) return NULL;
    const uint8_t *base = (const uint8_t *)header;
    if ((uintptr_t)method_getImplementation(save) - (uintptr_t)base != 0x2c61e98) return NULL;
    const uint8_t uuid[] = {0x4c,0x4c,0x44,0x4a,0x55,0x55,0x31,0x44,0xa1,0x85,0xd7,0xad,0xfd,0xde,0x51,0x37};
    const struct load_command *cmd = (const struct load_command *)(header + 1);
    for (uint32_t i = 0; i < header->ncmds; i++) {
        if (cmd->cmd == LC_UUID) {
            if (memcmp(((const struct uuid_command *)cmd)->uuid, uuid, sizeof(uuid))) return NULL;
            if (memcmp(base + 0x4326068, "\xfd\x7b\xbf\xa9\x28\x9c\xf3\x96", 8) ||
                memcmp(base + 0x431f9f8, "\xf8\x5f\xbc\xa9\xf6\x57\x01\xa9", 8) ||
                memcmp(base + 0xf6ef24, "\x42\xbf\x03\xf0\x42\x00\x0b\x91", 8)) return NULL;
            return cached = base;
        }
        cmd = (const struct load_command *)((const uint8_t *)cmd + cmd->cmdsize);
    }
    return NULL;
}

// Generated MSGModel accessors and the media bundle initializer in Messenger 591.
@interface NSObject (SRLStickerModels)
+ (id)identifierForStickerData:(NSData *)png fileNameFriendly:(BOOL)friendly;
+ (NSURL *)_filePathForKey:(NSString *)key;
- (NSString *)remodelTypeName;
- (id)objectValueAtFieldIndex:(NSUInteger)index;
- (void)setObjectValue:(id)value forFieldIndex:(NSUInteger)index;
- (id)stickerSendModel;
- (id)stickerId;
- (NSURL *)mediaURL;
- (id)initWithMediaURL:(NSURL *)url fallbackURLPath:(NSString *)path urlExpirationTimestampMs:(int64_t)expiry;
@end

static id SRLStickerIdentifier(NSData *png) {
    Class identifiers = NSClassFromString(@"MSGCustomStickerIdentifier");
    if (!png.length || ![identifiers respondsToSelector:@selector(identifierForStickerData:fileNameFriendly:)]) return nil;
    return [identifiers identifierForStickerData:png fileNameFriendly:YES];
}

static NSString *SRLStickerKey(id identifier) {
    if (![identifier respondsToSelector:@selector(remodelTypeName)] ||
        ![identifier respondsToSelector:@selector(objectValueAtFieldIndex:)] ||
        ![[identifier remodelTypeName] isEqualToString:@"MSGStickerIdentifierAlphanumeric"]) return nil;
    id key = [identifier objectValueAtFieldIndex:0];
    return [key isKindOfClass:NSString.class] && [key length] ? key : nil;
}

static NSData *SRLVerifiedStickerData(NSURL *file, NSString *key) {
    if (![file isKindOfClass:NSURL.class] || !file.isFileURL) return nil;
    NSData *data = [NSData dataWithContentsOfURL:file options:NSDataReadingMappedIfSafe error:nil];
    NSString *actual = SRLStickerKey(SRLStickerIdentifier(data));
    return [actual.lowercaseString isEqualToString:key.lowercaseString] ? data : nil;
}

// Only a file-friendly cutout ID may be appended to the local_assets URL.
static BOOL SRLIsStickerKey(NSString *key) {
    static NSCharacterSet *nonHex;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        nonHex = [[[NSCharacterSet characterSetWithCharactersInString:@"0123456789abcdefABCDEF"] invertedSet] retain];
    });
    return [key isKindOfClass:NSString.class] && key.length == SRLStickerKeyLength &&
           [key rangeOfCharacterFromSet:nonHex].location == NSNotFound;
}

// Both the cutout editor and the PNG importer save through this store.
// Resolve its current container instead of trusting a cached picker path.
static NSURL *SRLNativeStickerURL(NSString *key) {
    Class store = NSClassFromString(@"MSGLocalAssetsStore");
    Method path = class_getClassMethod(store, @selector(_filePathForKey:));
    if (!path || strcmp(method_getTypeEncoding(path), "@24@0:8@16")) return nil;
    NSURL *url = [store _filePathForKey:key];
    return [url isKindOfClass:NSURL.class] && url.isFileURL ? url : nil;
}

static NSData *SRLLocalStickerData(NSString *key) {
    if (!SRLIsStickerKey(key)) return nil;
    NSURL *nativeURL = SRLNativeStickerURL(key);
    NSData *native = SRLVerifiedStickerData(nativeURL, key);
    NSDictionary *sources = SRLStickerSources();
    NSURL *file = nil;
    @synchronized (sources) {
        file = [[sources[key.lowercaseString] retain] autorelease];
    }
    if (native) {
        if (!file) dispatch_async(dispatch_get_global_queue(QOS_CLASS_UTILITY, 0), ^{
            if (SRLStoreSticker(native)) SRLStickerLog(@"backup %@: mirrored native sticker", key);
        });
        return native;
    }
    NSData *data = SRLVerifiedStickerData(file, key);
    for (NSURL *directory in SRLStickerDirectories()) {
        if (data || !file) break;
        data = SRLVerifiedStickerData([directory URLByAppendingPathComponent:file.lastPathComponent], key);
    }
    // Messenger lost its copy (reset after a failed send): put ours back so
    // its own resend and Favorites rendering find the file again.
    if (data && nativeURL) dispatch_async(dispatch_get_global_queue(QOS_CLASS_UTILITY, 0), ^{
        NSFileManager *fm = NSFileManager.defaultManager;
        if ([fm createDirectoryAtURL:nativeURL.URLByDeletingLastPathComponent withIntermediateDirectories:YES
                          attributes:nil error:nil] &&
            [data writeToURL:nativeURL options:NSDataWritingAtomic error:nil])
            SRLStickerLog(@"restore %@: rewrote missing native sticker from backup", key);
    });
    return data;
}

// Diagnostics for the custom-sticker send path: Documents/w00tsticker.log (rare events only).
static void SRLStickerLog(NSString *format, ...) NS_FORMAT_FUNCTION(1, 2);
static void SRLStickerLog(NSString *format, ...) {
    va_list args;
    va_start(args, format);
    NSString *msg = [[NSString alloc] initWithFormat:format arguments:args];
    va_end(args);
    NSDate *now = [[NSDate alloc] init];
    static dispatch_queue_t queue;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        queue = dispatch_queue_create("com.w00t.sticker.log", DISPATCH_QUEUE_SERIAL);
    });
    dispatch_async(queue, ^{
        @autoreleasepool {
            NSString *docs = NSSearchPathForDirectoriesInDomains(NSDocumentDirectory, NSUserDomainMask, YES).firstObject;
            if (!docs.length) return;
            NSString *path = [docs stringByAppendingPathComponent:@"w00tsticker.log"];
            NSFileManager *fm = NSFileManager.defaultManager;
            if ([[fm attributesOfItemAtPath:path error:nil] fileSize] > 256 * 1024) [fm removeItemAtPath:path error:nil];
            if (![fm fileExistsAtPath:path]) [fm createFileAtPath:path contents:nil attributes:nil];
            NSString *line = [NSString stringWithFormat:@"%@ %@\n", now, msg];
            @try {
                NSFileHandle *fh = [NSFileHandle fileHandleForWritingAtPath:path];
                [fh seekToEndOfFile];
                [fh writeData:[line dataUsingEncoding:NSUTF8StringEncoding]];
                [fh closeFile];
            } @catch (NSException *e) {
                (void)e;
            }
        }
    });
    [now release];
    [msg release];
}

// File names of the per-send upload copies we created. Matching by our unique file name survives the
// URL being rebuilt from the message store (a new NSURL instance loses associated objects).
static NSMutableSet<NSString *> *SRLStickerUploadNames(void) {
    static NSMutableSet *names;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        names = [[NSMutableSet alloc] init];
    });
    return names;
}

static BOOL SRLIsStickerUploadFile(NSURL *url) {
    if (![url isKindOfClass:NSURL.class] || !url.isFileURL) return NO;
    NSString *name = url.lastPathComponent;
    NSMutableSet *names = SRLStickerUploadNames();
    BOOL ours = NO;
    @synchronized (names) {
        ours = name.length && [names containsObject:name];
    }
    if (!ours) {
        // After a relaunch the in-memory list is gone but a pending retry still points at our tmp copy.
        NSString *base = name.stringByDeletingPathExtension;
        NSString *dir = url.URLByDeletingLastPathComponent.path.stringByStandardizingPath;
        ours = base.length == 36 && [[[NSUUID alloc] initWithUUIDString:base] autorelease] != nil &&
               [dir isEqualToString:NSTemporaryDirectory().stringByStandardizingPath];
    }
    return ours && [NSFileManager.defaultManager fileExistsAtPath:url.path];
}

static NSURL *SRLStickerSendURL(NSData *data, NSString **mime) {
    // Messenger's local file has no extension. Preserve the original bytes
    // and identifier, including when the editor supplied a non-PNG image.
    CGImageSourceRef source = CGImageSourceCreateWithData((CFDataRef)data, NULL);
    if (!source) return nil;
    NSString *identifier = (NSString *)CGImageSourceGetType(source);
    UTType *type = identifier && CGImageSourceGetCount(source) ? [UTType typeWithIdentifier:identifier] : nil;
    CFRelease(source);
    if (![type conformsToType:UTTypeImage] || !type.preferredFilenameExtension || !type.preferredMIMEType) return nil;
    *mime = type.preferredMIMEType;

    // Give each asynchronous upload its own file. The native store stays
    // available for subsequent taps and for sends in another conversation.
    NSString *temporary = [NSUUID.UUID.UUIDString stringByAppendingPathExtension:type.preferredFilenameExtension];
    NSURL *url = [NSURL fileURLWithPath:[NSTemporaryDirectory() stringByAppendingPathComponent:temporary]];
    if (![data writeToURL:url options:NSDataWritingWithoutOverwriting error:nil]) return nil;
    NSMutableSet *names = SRLStickerUploadNames();
    @synchronized (names) {
        [names addObject:temporary];
    }
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, 3600LL * NSEC_PER_SEC),
                   dispatch_get_global_queue(QOS_CLASS_UTILITY, 0), ^{
        [NSFileManager.defaultManager removeItemAtURL:url error:nil];
        @synchronized (names) {
            [names removeObject:temporary];
        }
    });
    return url;
}

static id SRLStickerInputForSend(id required) {
    if (![required isKindOfClass:NSClassFromString(@"MSGSendMessageStickerRequiredInput")]) return required;
    id model = [required stickerSendModel];
    if (![model isKindOfClass:NSClassFromString(@"MSGStickerSendModel")]) return required;
    NSString *key = SRLStickerKey([model stickerId]);
    if (!key) return required;
    id info = [model objectValueAtFieldIndex:3];
    if (info && ![info isKindOfClass:NSClassFromString(@"LSMediaURLInfoBundle")]) {
        SRLStickerLog(@"send %@: unexpected info bundle %@, native send", key, NSStringFromClass([info class]));
        return required;
    }
    NSURL *existing = [info mediaURL];
    if (existing.scheme.length && !existing.isFileURL) {
        SRLStickerLog(@"send %@: already has remote URL %@, native send", key, existing.scheme);
        return required;
    }
    NSData *data = SRLLocalStickerData(key);
    if (!data) {
        SRLStickerLog(@"send %@: no verified local image (store or W00TStickers), native send", key);
        return required;
    }

    id sendModel = [[model copy] autorelease];
    id sendInput = [[required copy] autorelease];
    if (!sendModel || sendModel == model || !sendInput || sendInput == required) return required;
    NSString *mime = nil;
    NSURL *url = SRLStickerSendURL(data, &mime);
    if (!url) {
        SRLStickerLog(@"send %@: could not write upload copy (%lu bytes), native send", key, (unsigned long)data.length);
        return required;
    }
    id bundle = [[[NSClassFromString(@"LSMediaURLInfoBundle") alloc] initWithMediaURL:url
        fallbackURLPath:nil urlExpirationTimestampMs:0] autorelease];
    NSURL *uploadURL = [bundle mediaURL];
    if (![uploadURL isEqual:url]) {
        SRLStickerLog(@"send %@: info bundle rewrote URL to %@, native send", key, uploadURL);
        return required;
    }
    SRLStickerLog(@"send %@: using upload copy %@ (%@, %lu bytes)", key, url.lastPathComponent, mime, (unsigned long)data.length);

    // Field indices are specific to the checked 591 image. Keep the original
    // sticker ID for Favorites and Recents, replacing only this send's asset.
    [sendModel setObjectValue:bundle forFieldIndex:3]; // staticInfoBundle
    [sendModel setObjectValue:mime forFieldIndex:4]; // staticMimeType
    [sendInput setObjectValue:sendModel forFieldIndex:0]; // stickerSendModel
    return sendInput;
}

static void (*SRLNativeSendSticker)(id, SEL, id, id, id);
static void SRLSendSticker(id cls, SEL cmd, id input, id required, id optional) {
    SRLNativeSendSticker(cls, cmd, input, SRLStickerInputForSend(required), optional);
}

// MBUIMediaSpec is passed by value on arm64. Forward the full struct for
// every request outside the local custom-sticker upload path.
typedef struct {
    CGSize size;
    int32_t contentMode;
    double scale;
    double cornerRadii[4];
    int32_t mediaType;
    struct { uint8_t mode; float radius; } blur;
} SRLStickerMediaSpec;
_Static_assert(sizeof(SRLStickerMediaSpec) == 80, "Unexpected MBUIMediaSpec layout");

typedef void (^SRLStickerMediaCompletion)(id media, NSURL *fileURL, id error);
static id (*SRLNativeStickerMediaLoad)(id, SEL, NSURL *, id, SRLStickerMediaSpec, NSString *,
                                       BOOL, SRLStickerMediaCompletion);

static id SRLLoadStickerMedia(id manager, SEL cmd, NSURL *url, id mediaID, SRLStickerMediaSpec spec,
                              NSString *source, BOOL cacheOnly, SRLStickerMediaCompletion completion) {
    // MSGTamResendCustomSticker reads the image from MSGLocalAssetsStore,
    // then requests the upload file from cache. A new per-send URL has no
    // cache entry. Supply our verified copy once to the same continuation.
    if (cacheOnly && completion && SRLIsStickerUploadFile(url)) {
        SRLStickerLog(@"upload: served %@ for cache-only load (source=%@)", url.lastPathComponent, source);
        dispatch_async(dispatch_get_main_queue(), ^{ completion(nil, url, nil); });
        return nil;
    }
    if (url.isFileURL && [url.path hasPrefix:NSTemporaryDirectory()]) {
        SRLStickerLog(@"upload: passed %@ to native (cacheOnly=%d source=%@)", url.lastPathComponent, (int)cacheOnly, source);
    }
    return SRLNativeStickerMediaLoad(manager, cmd, url, mediaID, spec, source, cacheOnly, completion);
}

// Every native custom-sticker save (cutout editor, PNG import, favorites) is
// mirrored into W00TStickers once Messenger confirms the write.
typedef void (^SRLSaveResult)(BOOL);
static void (*SRLNativeSaveLocalAsset)(id, SEL, id, id, SRLSaveResult);
static void SRLSaveLocalAsset(id store, SEL cmd, id mailbox, id input, SRLSaveResult done) {
    const uint8_t *base = SRLStickerCore();
    Class inputClass = base ? *(Class const *)(base + 0x9a64fb0) : Nil;
    id key = inputClass && [input isKindOfClass:inputClass] ? [input objectValueAtFieldIndex:0] : nil;
    if (!SRLIsStickerKey(key)) {
        SRLNativeSaveLocalAsset(store, cmd, mailbox, input, done);
        return;
    }
    NSString *saved = [[key copy] autorelease];
    SRLSaveResult original = [[done copy] autorelease];
    SRLNativeSaveLocalAsset(store, cmd, mailbox, input, ^(BOOL ok) {
        if (ok) dispatch_async(dispatch_get_global_queue(QOS_CLASS_UTILITY, 0), ^{
            @autoreleasepool {
                NSData *data = SRLVerifiedStickerData(SRLNativeStickerURL(saved), saved);
                if (data && SRLStoreSticker(data)) SRLStickerLog(@"backup %@: mirrored saved sticker", saved);
            }
        });
        if (original) original(ok);
    });
}

static void SRLInstallStickerSend(void) {
    if ((SRLNativeSendSticker && SRLNativeStickerMediaLoad && SRLNativeSaveLocalAsset) || !SRLStickerCore()) return;
    SRLInstallCheckedMethod(object_getClass(objc_getClass("MSGLocalAssetsStore")),
        "saveWithMailbox:input:onSaveResult:", "v40@0:8@16@24@?32",
        (IMP)SRLSaveLocalAsset, (void **)&SRLNativeSaveLocalAsset);
    Class bundle = NSClassFromString(@"LSMediaURLInfoBundle");
    if (![bundle instancesRespondToSelector:@selector(initWithMediaURL:fallbackURLPath:urlExpirationTimestampMs:)] ||
        ![bundle instancesRespondToSelector:@selector(mediaURL)]) return;
    SRLInstallCheckedMethod(objc_getClass("LSMediaManager"),
        "loadMediaAsyncWithMediaURL:mediaID:mediaSpec:mediaLoadSource:loadFromCacheOnly:completion:",
        "@132@0:8@16@24{MBUIMediaSpec={MediaSize=dd}id{CornerRadii=dddd}i{BlurConfig=Cf}}32@112B120@?124",
        (IMP)SRLLoadStickerMedia, (void **)&SRLNativeStickerMediaLoad);
    if (SRLNativeSendSticker) return;
    SRLInstallCheckedMethod(object_getClass(objc_getClass("MSGThreadMessageSendStickerHelper")),
        "sendMessageWithSticker:stickerRequiredInput:stickerOptionalInput:", "v40@0:8@16@24@32",
        (IMP)SRLSendSticker, (void **)&SRLNativeSendSticker);
    if (SRLNativeSendSticker) {
        dispatch_async(dispatch_get_global_queue(QOS_CLASS_UTILITY, 0), ^{ SRLStickerSources(); });
    }
}

static NSString *SRLStickerCellKey(UICollectionViewCell *cell) {
    Class pickerCell = NSClassFromString(@"LSStickerPickerCollectionViewCell");
    if (![cell isKindOfClass:pickerCell]) return nil;
    Ivar context = class_getInstanceVariable(pickerCell, "_stickerPickerCellContext");
    const char *type = context ? ivar_getTypeEncoding(context) : NULL;
    const char prefix[] = "{MSGStickerPickerCellContext=\"stickerId\"@\"MSGStickerIdentifier\"";
    if (!type || strncmp(type, prefix, sizeof(prefix) - 1)) return nil;
    id identifier = nil;
    memcpy(&identifier, (const uint8_t *)cell + ivar_getOffset(context), sizeof(identifier));
    return SRLStickerKey(identifier);
}

static UICollectionViewCell *SRLMatchingSticker(UICollectionView *grid, NSData *png, NSString *key) {
    if (![grid isKindOfClass:UICollectionView.class] || !grid.window || grid.hidden || !png.length) return nil;
    // A second copy in Recents and resized thumbnails still identify the same import.
    NSArray *cells = grid.visibleCells;
    if (key) {
        for (UICollectionViewCell *cell in cells) {
            if ([key isEqualToString:SRLStickerCellKey(cell)]) return cell;
        }
    }
    // Artwork without a native ID must have one unambiguous match.
    UICollectionViewCell *match = nil;
    for (UICollectionViewCell *cell in cells) {
        @autoreleasepool {
            NSMutableArray *images = [NSMutableArray array];
            SRLCollectStickerArtwork(cell, images);
            if (images.count != 1 || ![png isEqualToData:UIImagePNGRepresentation(images.firstObject)]) continue;
            if (key && SRLStickerCellKey(cell)) continue; // A different native ID takes precedence over matching pixels.
            if (match) return nil;
            match = cell;
        }
    }
    return match;
}

static id SRLStickerMailbox(UICollectionView *grid, int32_t *type) {
    // The document picker may temporarily detach the chat from its window.
    if (![grid isKindOfClass:UICollectionView.class]) return nil;
    id owner = grid.delegate;
    if (![owner isKindOfClass:NSClassFromString(@"LSStickerPickerPackCollectionController")]) {
        UIResponder *responder = grid;
        while (responder && ![responder isKindOfClass:NSClassFromString(@"LSStickerPickerViewController")])
            responder = responder.nextResponder;
        owner = responder;
    }
    if (!owner) return nil;
    Ivar mailbox = class_getInstanceVariable([owner class], "_mailbox");
    Ivar kind = class_getInstanceVariable([owner class], "_mailboxType");
    if (!mailbox || !kind || ivar_getTypeEncoding(mailbox)[0] != '@' ||
        strcmp(ivar_getTypeEncoding(kind), "i")) return nil;
    memcpy(type, (const uint8_t *)owner + ivar_getOffset(kind), sizeof(*type));
    id value = object_getIvar(owner, mailbox);
    return [value isKindOfClass:NSClassFromString(@"MBAMailbox")] ? value : nil;
}

// Each generated model uses its own dispatch_once block to register the
// field selectors before calling the MSGModel factory.
static id SRLStickerSaveInput(const uint8_t *base, NSString *key, NSData *png) {
    dispatch_once((dispatch_once_t *)(base + 0x99e2fd0), (dispatch_block_t)(base + 0x806b838));
    dispatch_once((dispatch_once_t *)(base + 0x9a64fb8), (dispatch_block_t)(base + 0x83780e0));
    Class assetClass = *(Class const *)(base + 0x99e2fc8);
    Class inputClass = *(Class const *)(base + 0x9a64fb0);
    SEL newAsset = sel_registerName("newADTModelWithInfo:adtInfo:");
    SEL newInput = sel_registerName("newWithModelInfo:");
    SEL put = sel_registerName("setObjectValue:forFieldIndex:");
    if (![assetClass respondsToSelector:newAsset] || ![inputClass respondsToSelector:newInput] ||
        ![assetClass instancesRespondToSelector:put] || ![inputClass instancesRespondToSelector:put]) return nil;
    id asset = ((id (*)(id, SEL, const void *, const void *))objc_msgSend)(
        assetClass, newAsset, base + 0x806b7d8, base + 0x806b828);
    if (!asset) return nil;
    id input = ((id (*)(id, SEL, const void *))objc_msgSend)(inputClass, newInput, base + 0x8378090);
    [asset setObjectValue:png forFieldIndex:0];
    [input setObjectValue:key forFieldIndex:0];
    [input setObjectValue:asset forFieldIndex:1];
    [asset release];
    return [input autorelease];
}

typedef void (^SRLStickerCompletion)(BOOL);

static void SRLFavoriteSticker(const uint8_t *base, id mailbox, int32_t mailboxType,
                               NSData *png, CGFloat scale, SRLStickerCompletion finish) {
    SEL context = sel_registerName("authDataContext");
    id identifier = SRLStickerIdentifier(png);
    NSString *key = SRLStickerKey(identifier);
    if (!key || ![mailbox respondsToSelector:context]) {
        finish(NO);
        return;
    }
    id input = SRLStickerSaveInput(base, key, png);
    if (!input) {
        finish(NO);
        return;
    }
    SRLStickerCompletion saved = ^(BOOL ok) {
        dispatch_async(dispatch_get_main_queue(), ^{
            id dataContext = ok ? ((id (*)(id, SEL))objc_msgSend)(mailbox, context) : nil;
            if (!dataContext) {
                finish(NO);
                return;
            }
            // Same favorite operation and display sizes as the native long-press menu.
            id (*favorite)(int32_t, int32_t, double) = (void *)(base + 0x4326068);
            id (*makeUpdate)(int32_t, id, id, SRLStickerCompletion) = (void *)(base + 0x431f9f8);
            void (*submit)(id, id) = (void *)(base + 0xf6ef24);
            id operation = favorite(192, 64, scale);
            id update = operation ? makeUpdate(mailboxType, identifier, operation, finish) : nil;
            if (update) submit(dataContext, update);
            else finish(NO);
        });
    };
    SEL save = sel_registerName("saveWithMailbox:input:onSaveResult:");
    ((void (*)(id, SEL, id, id, SRLStickerCompletion))objc_msgSend)(
        NSClassFromString(@"MSGLocalAssetsStore"), save, mailbox, input, saved);
}

@interface SRLLocalPins : UITableViewController <UIDocumentPickerDelegate, UIGestureRecognizerDelegate>
@property(nonatomic, retain) NSObject *favoriteRequest;
// Written by the main queue, read between thumbnail decodes on the worker.
@property(atomic, assign) NSUInteger stickerRevision;
@property(nonatomic, retain) UIView *savedStickerRow;
@property(nonatomic, retain) NSHashTable *stickerGrid;
@property(nonatomic, assign) BOOL collectedBatch;
@property(nonatomic, copy) NSArray *stickerImages;
@property(nonatomic, retain) NSURL *stickerExportRoot;
@property(nonatomic, copy) NSString *threadKey;
@property(nonatomic, copy) NSString *threadName;
@property(nonatomic, retain) NSMutableArray *pins;
@end

@implementation SRLLocalPins
+ (BOOL)gestureRecognizer:(UIGestureRecognizer *)gesture shouldReceiveTouch:(UITouch *)touch {
    UIWindow *window = touch.window;
    UICollectionViewCell *cell = SRLStickerCellAtPoint(touch.view, [touch locationInView:window]);
    if (!cell) return NO;
    NSHashTable *target = [NSHashTable weakObjectsHashTable];
    [target addObject:cell];
    objc_setAssociatedObject(gesture, @selector(sendStickerTap:), target, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    return YES;
}

+ (void)sendStickerTap:(UITapGestureRecognizer *)tap {
    UIWindow *window = (UIWindow *)tap.view;
    CGPoint point = [tap locationInView:window];
    UICollectionViewCell *cell = SRLStickerCellAtPoint([window hitTest:point withEvent:nil], point);
    NSHashTable *target = objc_getAssociatedObject(tap, _cmd);
    if (!cell || cell != target.anyObject) return;
    SRLSelectSticker(cell);
}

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
    [_savedStickerRow release];
    [_favoriteRequest release];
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
    UIView *grid = SRLStickerGrid(window);
    UIViewController *thread = SRLFindThreadVCForView(grid) ?: SRLFindThreadVCForView(hit);
    SRLLocalPins *list = [[[self alloc] initWithStyle:UITableViewStyleInsetGrouped] autorelease];
    NSMutableArray *images = [NSMutableArray array];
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
    // Follow the native app theme.
    self.navigationController.navigationBar.tintColor = nil;
    UIBarButtonItem *done = [[[UIBarButtonItem alloc]
        initWithBarButtonSystemItem:UIBarButtonSystemItemDone target:self action:@selector(closePins)] autorelease];
    UIBarButtonItem *palette = [[[UIBarButtonItem alloc]
        initWithImage:[UIImage systemImageNamed:@"paintpalette"] style:UIBarButtonItemStylePlain
        target:self action:@selector(showMessengerColors)] autorelease];
    palette.accessibilityLabel = @"Màu nhấn cục bộ";
    UIBarButtonItem *performance = W00TPerformanceButton();
    self.navigationItem.rightBarButtonItems = performance ? @[done, palette, performance] : @[done, palette];
    if (self.threadKey && ![[self.pins valueForKey:@"id"] containsObject:self.threadKey])
        self.navigationItem.leftBarButtonItem = [[[UIBarButtonItem alloc]
            initWithBarButtonSystemItem:UIBarButtonSystemItemAdd target:self action:@selector(addPin)] autorelease];
    [self.tableView registerClass:UITableViewCell.class forCellReuseIdentifier:@"pin"];
    UIStackView *actions = [[[UIStackView alloc] init] autorelease];
    actions.axis = UILayoutConstraintAxisVertical;
    actions.distribution = UIStackViewDistributionFillEqually;
    if (self.stickerGrid.anyObject && self.stickerImages.count && !self.collectedBatch) {
        UIScrollView *strip = [[[UIScrollView alloc] init] autorelease];
        CGFloat x = 12;
        for (UIImage *image in self.stickerImages) {
            UIButton *item = [UIButton buttonWithType:UIButtonTypeCustom];
            item.frame = CGRectMake(x, 2, 48, 48);
            item.imageView.contentMode = UIViewContentModeScaleAspectFit;
            item.accessibilityLabel = @"Gửi sticker";
            [item setImage:image forState:UIControlStateNormal];
            [item addTarget:self action:@selector(chooseVisibleSticker:) forControlEvents:UIControlEventTouchUpInside];
            [strip addSubview:item];
            x += 56;
        }
        strip.contentSize = CGSizeMake(x, 52);
        [actions addArrangedSubview:strip];
    }
    if (self.stickerImages.count) {
        UIButton *backup = [UIButton buttonWithType:UIButtonTypeSystem];
        [backup setTitle:[NSString stringWithFormat:@"Lưu sticker (%lu)", (unsigned long)self.stickerImages.count]
                forState:UIControlStateNormal];
        [backup addTarget:self action:@selector(chooseStickerGroup) forControlEvents:UIControlEventTouchUpInside];
        [actions addArrangedSubview:backup];
    }
    UIButton *send = [UIButton buttonWithType:UIButtonTypeSystem];
    [send setTitle:self.stickerGrid.anyObject ? @"Thêm PNG vào Yêu thích…" : @"Thêm PNG trên thiết bị…"
          forState:UIControlStateNormal];
    [send addTarget:self action:@selector(openStickerFile) forControlEvents:UIControlEventTouchUpInside];
    [actions addArrangedSubview:send];
    NSUInteger saved = self.stickerGrid.anyObject ? SRLSavedStickerFiles().count : 0;
    if (saved) {
        UIButton *restore = [UIButton buttonWithType:UIButtonTypeSystem];
        [restore setTitle:[NSString stringWithFormat:@"Khôi phục tất cả vào Yêu thích (%lu)", (unsigned long)saved]
                 forState:UIControlStateNormal];
        [restore addTarget:self action:@selector(restoreAllFavorites) forControlEvents:UIControlEventTouchUpInside];
        [actions addArrangedSubview:restore];
    }
    actions.frame = CGRectMake(0, 0, self.tableView.bounds.size.width, 52 * actions.arrangedSubviews.count);
    self.tableView.tableHeaderView = actions;
    [self reloadSavedStickers];
}

- (void)viewDidDisappear:(BOOL)animated {
    [super viewDidDisappear:animated];
    if (self.isBeingDismissed || self.navigationController.isBeingDismissed) self.stickerRevision++;
}

- (void)reloadSavedStickers {
    NSUInteger revision = ++self.stickerRevision;
    dispatch_async(dispatch_get_global_queue(QOS_CLASS_UTILITY, 0), ^{
        NSArray *files = SRLSavedStickerFiles();
        if (self.stickerRevision != revision) files = nil;
        files = [files sortedArrayUsingComparator:^NSComparisonResult(NSURL *a, NSURL *b) {
            NSDate *first = nil, *second = nil;
            [a getResourceValue:&first forKey:NSURLContentModificationDateKey error:nil];
            [b getResourceValue:&second forKey:NSURLContentModificationDateKey error:nil];
            return first && second ? [second compare:first] : NSOrderedSame;
        }];
        NSMutableArray *items = [NSMutableArray array];
        for (NSURL *file in files) {
            // Finish through the main queue even when the sheet was dismissed.
            if (self.stickerRevision != revision) break;
            @autoreleasepool {
                if (![file.pathExtension isEqualToString:@"png"]) continue;
                UIImage *image = [UIImage imageWithContentsOfFile:file.path];
                UIImage *thumb = [image imageByPreparingThumbnailOfSize:CGSizeMake(144, 144)];
                if (thumb) [items addObject:@[file, thumb]];
            }
        }
        dispatch_async(dispatch_get_main_queue(), ^{
            if (self.stickerRevision != revision) return;
            UIStackView *actions = (UIStackView *)self.tableView.tableHeaderView;
            [self.savedStickerRow removeFromSuperview];
            self.savedStickerRow = nil;
            if (items.count) {
                UIScrollView *strip = [[[UIScrollView alloc] init] autorelease];
                UILabel *label = [[[UILabel alloc] initWithFrame:CGRectMake(8, 0, 90, 52)] autorelease];
                label.text = @"Sticker trên thiết bị";
                label.numberOfLines = 2;
                label.font = [UIFont preferredFontForTextStyle:UIFontTextStyleCaption1];
                [strip addSubview:label];
                CGFloat x = 100;
                for (NSArray *entry in items) {
                    NSURL *file = entry.firstObject;
                    UIButton *item = [UIButton buttonWithType:UIButtonTypeCustom];
                    item.frame = CGRectMake(x, 2, 48, 48);
                    item.imageView.contentMode = UIViewContentModeScaleAspectFit;
                    item.accessibilityLabel = @"Gửi hoặc thêm sticker vào Yêu thích";
                    [item setImage:entry.lastObject forState:UIControlStateNormal];
                    objc_setAssociatedObject(item, @selector(sendSavedSticker:), file, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
                    [item addTarget:self action:@selector(sendSavedSticker:) forControlEvents:UIControlEventTouchUpInside];
                    [strip addSubview:item];
                    x += 56;
                }
                strip.contentSize = CGSizeMake(x, 52);
                self.savedStickerRow = strip;
                [actions insertArrangedSubview:strip atIndex:0];
            }
            actions.frame = CGRectMake(0, 0, self.tableView.bounds.size.width, 52 * actions.arrangedSubviews.count);
            self.tableView.tableHeaderView = actions;
        });
    });
}

- (id)favoriteMailbox:(int32_t *)mailboxType {
    if (!SRLStickerCore()) {
        self.navigationItem.prompt = @"Bản Messenger này chưa hỗ trợ nhập vào Yêu thích.";
        return nil;
    }
    id mailbox = SRLStickerMailbox(self.stickerGrid.anyObject, mailboxType);
    if (!mailbox) {
        self.navigationItem.prompt = @"Mở bảng sticker trong chat rồi nhấn giữ hai ngón tay.";
        return nil;
    }
    Class gating = NSClassFromString(@"MSGGeneratedStickersGating");
    SEL canCreate = sel_registerName("canCreateCustomStickersWithMailbox:");
    if (![gating respondsToSelector:canCreate] || !((BOOL (*)(id, SEL, id))objc_msgSend)(gating, canCreate, mailbox)) {
        self.navigationItem.prompt = @"Messenger chưa cho phép tạo sticker ở đây.";
        return nil;
    }
    return mailbox;
}

// Re-favorites every saved sticker after Messenger reset its Favorites list.
- (void)restoreAllFavorites {
    if (self.favoriteRequest) return;
    int32_t mailboxType = 0;
    id mailbox = [self favoriteMailbox:&mailboxType];
    if (!mailbox) return;
    // Oldest first so the newest import ends up at the front of Favorites.
    NSArray *files = [SRLSavedStickerFiles() sortedArrayUsingComparator:^NSComparisonResult(NSURL *a, NSURL *b) {
        NSDate *first = nil, *second = nil;
        [a getResourceValue:&first forKey:NSURLContentModificationDateKey error:nil];
        [b getResourceValue:&second forKey:NSURLContentModificationDateKey error:nil];
        return first && second ? [first compare:second] : NSOrderedSame;
    }];
    if (!files.count) return;
    NSObject *request = [[[NSObject alloc] init] autorelease];
    self.favoriteRequest = request;
    [self restoreFavorites:files index:0 saved:0 request:request mailbox:mailbox type:mailboxType];
}

- (void)restoreFavorites:(NSArray *)files index:(NSUInteger)index saved:(NSUInteger)saved
                 request:(NSObject *)request mailbox:(id)mailbox type:(int32_t)mailboxType {
    if (self.favoriteRequest != request) return;
    if (index >= files.count) {
        self.favoriteRequest = nil;
        self.navigationItem.prompt = [NSString stringWithFormat:@"Đã khôi phục %lu/%lu sticker vào Yêu thích.",
                                      (unsigned long)saved, (unsigned long)files.count];
        SRLStickerLog(@"restore: re-favorited %lu/%lu", (unsigned long)saved, (unsigned long)files.count);
        return;
    }
    self.navigationItem.prompt = [NSString stringWithFormat:@"Đang khôi phục %lu/%lu…",
                                  (unsigned long)index + 1, (unsigned long)files.count];
    const uint8_t *base = SRLStickerCore();
    CGFloat scale = self.traitCollection.displayScale;
    NSURL *file = files[index];
    NSHashTable *observers = [NSHashTable weakObjectsHashTable];
    [observers addObject:self];
    __block BOOL finished = NO;
    SRLStickerCompletion next = ^(BOOL ok) {
        dispatch_async(dispatch_get_main_queue(), ^{
            if (finished) return;
            finished = YES;
            [observers.anyObject restoreFavorites:files index:index + 1 saved:saved + (ok ? 1 : 0)
                                          request:request mailbox:mailbox type:mailboxType];
        });
    };
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, 30 * NSEC_PER_SEC), dispatch_get_main_queue(), ^{ next(NO); });
    dispatch_async(dispatch_get_global_queue(QOS_CLASS_USER_INITIATED, 0), ^{
        @autoreleasepool {
            NSData *png = [NSData dataWithContentsOfURL:file];
            if (png.length) SRLFavoriteSticker(base, mailbox, mailboxType, png, scale, next);
            else next(NO);
        }
    });
}

- (void)addPNGToFavorites:(NSData *)png {
    if (self.favoriteRequest) return;
    const uint8_t *base = SRLStickerCore();
    int32_t mailboxType = 0;
    id mailbox = [self favoriteMailbox:&mailboxType];
    if (!mailbox) return;
    NSObject *request = [[[NSObject alloc] init] autorelease];
    self.favoriteRequest = request;
    self.navigationItem.prompt = @"Đang thêm vào Yêu thích…";
    CGFloat scale = self.traitCollection.displayScale;
    NSHashTable *observers = [NSHashTable weakObjectsHashTable];
    [observers addObject:self];
    SRLStickerCompletion finish = ^(BOOL ok) {
        dispatch_async(dispatch_get_main_queue(), ^{
            SRLLocalPins *list = observers.anyObject;
            if (list.favoriteRequest != request) return;
            list.favoriteRequest = nil;
            list.navigationItem.prompt = ok ? @"Đã thêm vào Yêu thích. Chạm sticker trong chat để gửi."
                                            : @"Messenger chưa xác nhận thêm vào Yêu thích.";
        });
    };
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, 30 * NSEC_PER_SEC), dispatch_get_main_queue(), ^{
        if (((SRLLocalPins *)observers.anyObject).favoriteRequest == request) finish(NO);
    });
    dispatch_async(dispatch_get_global_queue(QOS_CLASS_USER_INITIATED, 0), ^{
        @autoreleasepool {
            SRLFavoriteSticker(base, mailbox, mailboxType, png, scale, finish);
        }
    });
}

- (void)sendSavedSticker:(UIButton *)sender {
    if (self.favoriteRequest) return;
    NSURL *file = objc_getAssociatedObject(sender, _cmd);
    dispatch_async(dispatch_get_global_queue(QOS_CLASS_USER_INITIATED, 0), ^{
        NSData *png = [NSData dataWithContentsOfURL:file];
        UIImage *image = png.length ? [UIImage imageWithData:png] : nil;
        NSString *key = image && SRLStickerCore() ? SRLStickerKey(SRLStickerIdentifier(png)) : nil;
        dispatch_async(dispatch_get_main_queue(), ^{
            if (!self.viewIfLoaded.window || self.presentedViewController) return;
            if (!image) {
                [self reloadSavedStickers];
                return;
            }
            UICollectionView *grid = self.stickerGrid.anyObject;
            UICollectionViewCell *cell = SRLMatchingSticker(grid, png, key);
            if (grid && !cell) [self addPNGToFavorites:png];
            else [self offerSticker:image png:png key:key cell:cell];
        });
    });
}

- (void)openStickerFile {
    if (self.favoriteRequest) return;
    UIDocumentPickerViewController *picker = [[[UIDocumentPickerViewController alloc]
        initWithDocumentTypes:@[@"public.png"] inMode:UIDocumentPickerModeImport] autorelease];
    picker.delegate = self;
    [self presentViewController:picker animated:YES completion:nil];
}

- (void)chooseVisibleSticker:(UIButton *)sender {
    UIImage *image = sender.currentImage;
    NSData *png = UIImagePNGRepresentation(image);
    UICollectionViewCell *cell = SRLMatchingSticker(self.stickerGrid.anyObject, png, nil);
    NSString *key = cell && SRLStickerCore() ? SRLStickerCellKey(cell) : nil;
    [self offerSticker:image png:png key:key cell:cell];
}

static void SRLShareSticker(UIViewController *host, UIImage *image) {
    if (!host.viewIfLoaded.window || host.presentedViewController) return;
    UIActivityViewController *share = [[[UIActivityViewController alloc]
        initWithActivityItems:@[image] applicationActivities:nil] autorelease];
    share.popoverPresentationController.sourceView = host.view;
    share.popoverPresentationController.sourceRect = host.view.bounds;
    [host presentViewController:share animated:YES completion:nil];
}

- (void)offerSticker:(UIImage *)image png:(NSData *)png key:(NSString *)key cell:(UICollectionViewCell *)cell {
    UICollectionView *grid = self.stickerGrid.anyObject;
    UIViewController *host = self.navigationController.presentingViewController;
    if (!cell || !host || ![grid.delegate respondsToSelector:@selector(collectionView:didSelectItemAtIndexPath:)]) {
        SRLShareSticker(self, image);
        return;
    }
    UIAlertController *menu = [UIAlertController alertControllerWithTitle:@"Gửi sticker vào cuộc trò chuyện đang mở?"
        message:self.threadName preferredStyle:UIAlertControllerStyleAlert];
    [menu addAction:[UIAlertAction actionWithTitle:@"Gửi" style:UIAlertActionStyleDefault handler:^(UIAlertAction *action) {
        [host dismissViewControllerAnimated:YES completion:^{
            NSString *currentKey = SRLThreadKeyStringForVC(SRLFindThreadVCForView(grid));
            if ((!self.threadKey || [self.threadKey isEqualToString:currentKey]) &&
                host.viewIfLoaded.window && !host.presentedViewController) {
                UICollectionViewCell *current = SRLMatchingSticker(grid, png, key);
                BOOL sameSticker = current == cell || (key && [key isEqualToString:SRLStickerCellKey(current)]);
                if (sameSticker && SRLSelectSticker(current)) return;
            }
            SRLShareSticker(host, image);
        }];
    }]];
    [menu addAction:[UIAlertAction actionWithTitle:@"Hủy" style:UIAlertActionStyleCancel handler:nil]];
    [self presentViewController:menu animated:YES completion:nil];
}

- (void)showMessengerColors {
    UIWindow *window = self.viewIfLoaded.window;
    UINavigationController *sheet = self.navigationController;
    if (!window || sheet.topViewController != self || sheet.isBeingDismissed) return;
    SRLInstallMessengerAccent(window);
    SRLAccentPicker *picker = [[[SRLAccentPicker alloc] initWithStyle:UITableViewStyleInsetGrouped] autorelease];
    [sheet pushViewController:picker animated:YES];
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
                NSTimer *collector = [NSTimer scheduledTimerWithTimeInterval:0.8 repeats:YES block:^(NSTimer *timer) {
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
                collector.tolerance = 0.12;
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
    if (self.stickerExportRoot) {
        [self clearStickerExport];
        return;
    }
    NSURL *file = urls.firstObject;
    if (!file) return;
    BOOL importFavorite = self.stickerGrid.anyObject != nil;
    dispatch_async(dispatch_get_global_queue(QOS_CLASS_USER_INITIATED, 0), ^{
        NSData *png = [NSData dataWithContentsOfURL:file];
        UIImage *image = png.length ? [UIImage imageWithData:png] : nil;
        BOOL stored = image && SRLStoreSticker(png);
        dispatch_async(dispatch_get_main_queue(), ^{
            if (stored) [self reloadSavedStickers];
            if (!image) self.navigationItem.prompt = @"Không đọc được ảnh PNG đã chọn.";
            else if (importFavorite) [self addPNGToFavorites:png];
            else self.navigationItem.prompt = stored ? @"Đã lưu trên thiết bị." : @"Không lưu được ảnh.";
        });
    });
}

- (void)closePins {
    [self dismissViewControllerAnimated:YES completion:nil];
}

- (void)savePins {
    SRLSavePins(self.pins);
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
    // Both local writers publish the count. Layout only needs the cached number.
    if (SRLInboxPinCount == NSNotFound)
        SRLInboxPinCount = [NSUserDefaults.standardUserDefaults arrayForKey:SRLPinsKey].count;
    NSUInteger count = SRLInboxPinCount;
    UIButton *button = objc_getAssociatedObject(host, &SRLInboxButtonKey);
    if (!count) {
        if (button.superview) [button removeFromSuperview];
        return;
    }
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
    if (button.tag != (NSInteger)count) {
        button.tag = (NSInteger)count;
        NSString *title = [NSString stringWithFormat:@" %lu", (unsigned long)count];
        [button setTitle:title forState:UIControlStateNormal];
    }
    CGRect safe = view.safeAreaLayoutGuide.layoutFrame;
    CGFloat width = MAX(64, button.intrinsicContentSize.width + 24);
    CGRect frame = CGRectMake(CGRectGetMaxX(safe) - width - 14, CGRectGetMaxY(safe) - 60, width, 44);
    if (!CGRectEqualToRect(button.frame, frame)) button.frame = frame;
}

// Long-press the Chats tab: opens Messenger's full switch-account sheet via
// MSGMoreMenuBadgingHelper / MSGMoreMenuViewController (so appDependencies and
// applicationUtil are wired up; LSAppDelegate's halfsheet leaves them nil).
static VoidNoArgIMP gOrigStartBadgeUpdates;
static id (*gOrigInitBadgingHelper)(id, SEL, id, id, id, id, BOOL);
static NSHashTable *gWeakBadgingHelpers;

static void SRLRememberBadgingHelper(id helper) {
    if (!helper) return;
    if (!gWeakBadgingHelpers) gWeakBadgingHelpers = [[NSHashTable weakObjectsHashTable] retain];
    [gWeakBadgingHelpers addObject:helper];
}

static void SRLCaptureBadgingHelper(id self, SEL cmd) {
    SRLRememberBadgingHelper(self);
    gOrigStartBadgeUpdates(self, cmd);
}

static id SRLCaptureInitBadgingHelper(id self, SEL cmd, id activeVC, id folderKey,
                                      id appDeps, id tabBarCtrl, BOOL overlay) {
    id inst = gOrigInitBadgingHelper(self, cmd, activeVC, folderKey, appDeps, tabBarCtrl, overlay);
    SRLRememberBadgingHelper(inst);
    return inst;
}

static void SRLInstallSwitcherCapture(void) {
    Class helperCls = objc_getClass("MSGMoreMenuBadgingHelper");
    if (!helperCls) return;
    SRLInstallCheckedMethod(helperCls,
                            "startBadgeUpdates", "v16@0:8",
                            (IMP)SRLCaptureBadgingHelper, (void **)&gOrigStartBadgeUpdates);
    SRLInstallCheckedMethod(helperCls,
                            "_initWithActiveViewController:folderKey:appDependencies:tabBarController:isForOverlayDrawer:",
                            "@52@0:8@16@24@32@40B48",
                            (IMP)SRLCaptureInitBadgingHelper, (void **)&gOrigInitBadgingHelper);
}

static BOOL SRLBadgingHelperHasActiveVC(id helper) {
    if (!helper) return NO;
    Ivar iv = class_getInstanceVariable(object_getClass(helper), "_activeInboxViewController");
    if (!iv || ivar_getTypeEncoding(iv)[0] != '@') return YES; // unknown layout, allow try
    return object_getIvar(helper, iv) != nil;
}

static UIViewController *SRLFindMoreMenuVC(UIViewController *root, Class menuCls, int depth) {
    if (!root || !menuCls || depth > 8) return nil;
    if ([root isKindOfClass:menuCls]) return root;
    // MDSModernTabBarController is a UIViewController subclass (not UITabBarController)
    // that exposes -viewControllers.
    if ([root respondsToSelector:@selector(viewControllers)]) {
        NSArray *vcs = ((id (*)(id, SEL))objc_msgSend)(root, @selector(viewControllers));
        if ([vcs isKindOfClass:NSArray.class]) {
            for (UIViewController *vc in vcs) {
                if (![vc isKindOfClass:UIViewController.class]) continue;
                UIViewController *hit = SRLFindMoreMenuVC(vc, menuCls, depth + 1);
                if (hit) return hit;
            }
        }
    }
    for (UIViewController *vc in root.childViewControllers) {
        UIViewController *hit = SRLFindMoreMenuVC(vc, menuCls, depth + 1);
        if (hit) return hit;
    }
    return nil;
}

@interface SRLAccountSwitcher : NSObject
@end

@implementation SRLAccountSwitcher
+ (BOOL)gestureRecognizer:(UIGestureRecognizer *)gesture shouldReceiveTouch:(UITouch *)touch {
    (void)gesture;
    static Class barClass, buttonClass;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        barClass = objc_getClass("_TtC15MDSModernTabBar15MDSModernTabBar");
        buttonClass = objc_getClass("_TtC15MDSModernTabBar21MDSModernTabBarButton");
    });
    if (!barClass || !buttonClass) return NO;
    UIView *bar = touch.view;
    while (bar && ![bar isKindOfClass:barClass]) bar = bar.superview;
    if (!bar || bar.bounds.size.width <= 0) return NO;
    NSUInteger count = 0;
    for (UIView *child in bar.subviews)
        if ([child isKindOfClass:buttonClass] && !child.hidden && child.alpha > 0.01) count++;
    if (count < 2) return NO;
    // Chats is the first slot (the last one in right-to-left layouts).
    CGFloat x = [touch locationInView:bar].x;
    if (bar.effectiveUserInterfaceLayoutDirection == UIUserInterfaceLayoutDirectionRightToLeft)
        x = bar.bounds.size.width - x;
    return x >= 0 && x < bar.bounds.size.width / count;
}

+ (BOOL)gestureRecognizer:(UIGestureRecognizer *)gesture
    shouldRecognizeSimultaneouslyWithGestureRecognizer:(UIGestureRecognizer *)other {
    (void)gesture;
    (void)other;
    return YES;
}

+ (BOOL)invokeZeroArg:(id)target selectorName:(const char *)name {
    if (!target) return NO;
    SEL sel = sel_registerName(name);
    Method method = class_getInstanceMethod(object_getClass(target), sel);
    if (!method || strcmp(method_getTypeEncoding(method), "v16@0:8")) return NO;
    ((void (*)(id, SEL))objc_msgSend)(target, sel);
    return YES;
}

+ (void)openSwitcher:(UILongPressGestureRecognizer *)press {
    if (press.state != UIGestureRecognizerStateBegan) return;
    UIImpactFeedbackGenerator *haptic = [[UIImpactFeedbackGenerator alloc]
        initWithStyle:UIImpactFeedbackStyleMedium];
    [haptic impactOccurred];
    [haptic release];

    // 1) Preferred: live MSGMoreMenuBadgingHelper with an active inbox VC
    //    (same path as Menu -> Switch Account; carries full LSAppDependencies).
    for (id helper in gWeakBadgingHelpers.allObjects) {
        if (SRLBadgingHelperHasActiveVC(helper) &&
            [self invokeZeroArg:helper selectorName:"presentAccountSwitcherFromHamburger"]) return;
    }
    // 2) Fallback: live MSGMoreMenuViewController in the tab/navigation hierarchy.
    UIWindow *win = [press.view isKindOfClass:UIWindow.class] ? (UIWindow *)press.view : press.view.window;
    UIViewController *menuVC = SRLFindMoreMenuVC(win.rootViewController, objc_getClass("MSGMoreMenuViewController"), 0);
    if (menuVC) {
        Ivar bhIv = class_getInstanceVariable(object_getClass(menuVC), "_badgingHelper");
        id bh = (bhIv && ivar_getTypeEncoding(bhIv)[0] == '@') ? object_getIvar(menuVC, bhIv) : nil;
        if (SRLBadgingHelperHasActiveVC(bh) &&
            [self invokeZeroArg:bh selectorName:"presentAccountSwitcherFromHamburger"]) return;
        if ([self invokeZeroArg:menuVC selectorName:"showAccountSwitcher"]) return;
    }
    // 3) Last resort: LSAppDelegate halfsheet.
    [self invokeZeroArg:UIApplication.sharedApplication.delegate selectorName:"handleShowSwitchAccountHalfsheet"];
}
@end

static void SRLAttachLocalPicker(UIWindow *window) {
    if (SRLIsFacebookApp()) {
        SRLAttachAccentPicker(window);
        return;
    }
    if (!window || window.windowLevel != UIWindowLevelNormal || !window.rootViewController) return;
    SRLRestorePins();
    W00TInstallMessengerPerformance();
    SRLInstallStickerSend();
    SRLInstallSwitcherCapture();
    SRLInstallMessengerAccent(window);
    if (objc_getAssociatedObject(window, &SRLPinGestureKey)) return;
    UITapGestureRecognizer *stickerTap = [[UITapGestureRecognizer alloc]
        initWithTarget:SRLLocalPins.class action:@selector(sendStickerTap:)];
    stickerTap.delegate = (id<UIGestureRecognizerDelegate>)SRLLocalPins.class;
    stickerTap.cancelsTouchesInView = NO;
    [window addGestureRecognizer:stickerTap];
    [stickerTap release];
    UILongPressGestureRecognizer *press = [[UILongPressGestureRecognizer alloc]
        initWithTarget:SRLLocalPins.class action:@selector(show:)];
    press.numberOfTouchesRequired = 2;
    press.minimumPressDuration = 0.8;
    press.cancelsTouchesInView = NO;
    [window addGestureRecognizer:press];
    objc_setAssociatedObject(window, &SRLPinGestureKey, press, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    [press release];
    UILongPressGestureRecognizer *accounts = [[UILongPressGestureRecognizer alloc]
        initWithTarget:SRLAccountSwitcher.class action:@selector(openSwitcher:)];
    accounts.delegate = (id<UIGestureRecognizerDelegate>)SRLAccountSwitcher.class;
    accounts.minimumPressDuration = 0.4;
    accounts.cancelsTouchesInView = NO;
    [window addGestureRecognizer:accounts];
    [accounts release];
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

static char SRLCaretRectKey, SRLCaretViewKey, SRLComposerBoundsKey, SRLLineLiftKey;

static CGRect SRLCaretFrame(UITextView *input) {
    UITextRange *selection = input.selectedTextRange;
    if (!input.window || !input.isFirstResponder || !input.editable || input.secureTextEntry ||
        !selection || !selection.empty || UIAccessibilityIsReduceMotionEnabled())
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

@interface SRLComposerGlyph : UIView {
@public
    NSUInteger textOffset;
    NSUInteger activeAnimations;
}
@end
@implementation SRLComposerGlyph
@end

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
        if (mask && canvas.layer.mask == mask) {
            [CATransaction begin];
            [CATransaction setDisableActions:YES];
            canvas.layer.mask = nil;
            [CATransaction commit];
        }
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
    if (!views.count && !objc_getAssociatedObject(input, &SRLGlyphMaskKey)) return;
    // Invalidate the completion blocks before detaching any in-flight letters.
    [views retain];
    objc_setAssociatedObject(input, &SRLGlyphViewsKey, nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    for (UIView *v in views) [v removeFromSuperview];
    [views release];
    SRLUpdateGlyphMask(input);
}

static void SRLFinishLineLift(UITextView *input) {
    CALayer *canvas = objc_getAssociatedObject(input, &SRLLineLiftKey);
    if (!canvas) return;
    [canvas removeAnimationForKey:@"srl.lineLift"];
    objc_setAssociatedObject(input, &SRLLineLiftKey, nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
}

static void SRLStopComposerAnimations(UITextView *input) {
    SRLFinishLineLift(input);
    SRLClearGlyphs(input);
    SRLFinishCaret(input);
}

static void SRLResetComposerEdit(UITextView *input) {
    SRLStopComposerAnimations(input);
    objc_setAssociatedObject(input, &SRLTypedTextKey, nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    objc_setAssociatedObject(input, &SRLCaretRectKey, nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    objc_setAssociatedObject(input, &SRLComposerBoundsKey, nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
}

// Telex may rewrite an earlier vowel, change only its combining marks, or
// replace several code units with one. Work in UITextInput's UTF-16 offsets
// but only draw complete composed characters from the current string.
static NSRange SRLComposerEditRange(NSString *before, NSString *text, NSUInteger caret, NSRange *replaced) {
    NSRange invalid = NSMakeRange(NSNotFound, 0);
    if (!before || caret > text.length) return invalid;
    NSUInteger tail = text.length - caret;
    if (tail > before.length) return invalid;
    NSUInteger oldEnd = before.length - tail;
    if (tail && ![[before substringFromIndex:oldEnd] isEqualToString:[text substringFromIndex:caret]])
        return invalid;

    NSUInteger start = [before commonPrefixWithString:text options:NSLiteralSearch].length;
    start = MIN(start, MIN(oldEnd, caret));
    if (start < before.length) start = [before rangeOfComposedCharacterSequenceAtIndex:start].location;
    if (start < text.length) start = [text rangeOfComposedCharacterSequenceAtIndex:start].location;
    if (caret - start > 32 || oldEnd - start > 32) return invalid;

    // A tone can move behind the caret. Leave the unchanged end of the word alone.
    NSUInteger end = caret;
    while (end > start && oldEnd > start) {
        NSRange oldPart = [before rangeOfComposedCharacterSequenceAtIndex:oldEnd - 1];
        NSRange newPart = [text rangeOfComposedCharacterSequenceAtIndex:end - 1];
        if (NSMaxRange(oldPart) != oldEnd || NSMaxRange(newPart) != end ||
            oldPart.location < start || newPart.location < start) return invalid;
        if (![[before substringWithRange:oldPart] isEqualToString:[text substringWithRange:newPart]]) break;
        oldEnd = oldPart.location;
        end = newPart.location;
    }
    NSRange edit = NSMakeRange(start, end - start);
    if (edit.length > 16 || oldEnd - start > 16) return invalid;
    if (edit.length && !NSEqualRanges(edit, [text rangeOfComposedCharacterSequencesForRange:edit])) return invalid;
    *replaced = NSMakeRange(start, oldEnd - start);
    return edit;
}

static NSString *SRLBaseLetter(NSString *grapheme) {
    NSString *folded = [grapheme stringByFoldingWithOptions:NSDiacriticInsensitiveSearch locale:nil];
    if ([folded isEqualToString:@"đ"]) return @"d";
    if ([folded isEqualToString:@"Đ"]) return @"D";
    return folded;
}

// Returns the UTF-16 length at the start of edit that rewrites replaced
// with the same base letters (e.g. a->â->ầ, d->đ, uo->ươ, òa->oàn), or 0.
static NSUInteger SRLDiacriticRewriteLength(NSString *before, NSRange replaced, NSString *text, NSRange edit) {
    if (!edit.length) return 0;
    if (!replaced.length) {
        // Some IMEs keep the initial ô, ư, ă or đ marked until the tone is entered.
        NSRange part = [text rangeOfComposedCharacterSequenceAtIndex:edit.location];
        if (!NSEqualRanges(edit, part)) return 0;
        NSString *ch = [text substringWithRange:part];
        NSString *base = SRLBaseLetter(ch);
        if (base.length != 1 || [ch isEqualToString:base]) return 0;
        return [@"aeiouydAEIOUYD" containsString:base] ? edit.length : 0;
    }
    NSUInteger oldPos = replaced.location, oldEnd = NSMaxRange(replaced);
    NSUInteger newPos = edit.location, newEnd = NSMaxRange(edit);
    BOOL changedDiacritic = NO;
    while (oldPos < oldEnd) {
        if (newPos >= newEnd) return 0;
        NSRange oldPart = [before rangeOfComposedCharacterSequenceAtIndex:oldPos];
        NSRange newPart = [text rangeOfComposedCharacterSequenceAtIndex:newPos];
        if (NSMaxRange(oldPart) > oldEnd || NSMaxRange(newPart) > newEnd) return 0;
        NSString *oldStr = [before substringWithRange:oldPart];
        NSString *newStr = [text substringWithRange:newPart];
        if (![oldStr isEqualToString:newStr]) {
            NSString *oldBase = SRLBaseLetter(oldStr);
            NSString *newBase = SRLBaseLetter(newStr);
            if (oldBase.length != 1 || ![oldBase isEqualToString:newBase] ||
                ![@"aeiouydAEIOUYD" containsString:oldBase]) return 0;
            changedDiacritic = YES;
        }
        oldPos = NSMaxRange(oldPart);
        newPos = NSMaxRange(newPart);
    }
    return changedDiacritic ? (newPos - edit.location) : 0;
}

static CGRect SRLGlyphFrame(UITextView *input, NSRange range) {
    UITextPosition *a = [input positionFromPosition:input.beginningOfDocument offset:range.location];
    UITextPosition *b = [input positionFromPosition:input.beginningOfDocument offset:NSMaxRange(range)];
    if (!a || !b) return CGRectNull;
    UITextRange *span = [input textRangeFromPosition:a toPosition:b];
    if (!span) return CGRectNull;
    CGRect rect = [input firstRectForRange:span];
    if (CGRectIsEmpty(rect) || CGRectIsInfinite(rect)) {
        CGRect left = [input caretRectForPosition:a], right = [input caretRectForPosition:b];
        if (CGRectIsNull(left) || CGRectIsNull(right) || CGRectIsInfinite(left) ||
            CGRectIsInfinite(right) || fabs(left.origin.y - right.origin.y) > 1) return CGRectNull;
        rect = CGRectMake(MIN(left.origin.x, right.origin.x), left.origin.y,
                          fabs(right.origin.x - left.origin.x), left.size.height);
    }
    if (CGRectIsEmpty(rect) || CGRectIsInfinite(rect) || !CGRectIntersectsRect(input.bounds, rect))
        return CGRectNull;
    return rect;
}

static BOOL SRLGlyphOnCaretLine(CGRect rect, CGRect caret) {
    return !CGRectIsNull(rect) && CGRectGetMidY(caret) >= CGRectGetMinY(rect) &&
        CGRectGetMidY(caret) <= CGRectGetMaxY(rect);
}

// A combining tone can shift the UTF-16 offsets of the unchanged suffix.
// Only move the fixed mask cutouts, never the animated labels inside them.
static void SRLRealignGlyphs(UITextView *input, NSString *text, NSRange replaced, NSRange edit,
                             NSUInteger rewriteLen, CGRect caret) {
    NSMutableArray *views = objc_getAssociatedObject(input, &SRLGlyphViewsKey);
    if (!views.count) return;
    for (NSUInteger i = views.count; i > 0; --i) {
        SRLComposerGlyph *cover = views[i - 1];
        if (replaced.length && cover->textOffset >= NSMaxRange(replaced))
            cover->textOffset = NSMaxRange(edit) + (cover->textOffset - NSMaxRange(replaced));
        else if (replaced.length && cover->textOffset > replaced.location &&
                 cover->textOffset < NSMaxRange(replaced) && replaced.length != rewriteLen) {
            [cover removeFromSuperview];
            [views removeObjectIdenticalTo:cover];
            continue;
        }
        CGRect rect = CGRectNull;
        if (cover->textOffset < text.length) {
            NSRange range = [text rangeOfComposedCharacterSequenceAtIndex:cover->textOffset];
            if (range.location == cover->textOffset) rect = SRLGlyphFrame(input, range);
        }
        if (!SRLGlyphOnCaretLine(rect, caret)) {
            [cover removeFromSuperview];
            [views removeObjectIdenticalTo:cover];
            continue;
        }
        CGRect frame = [input convertRect:rect toView:cover.superview];
        if (!CGRectEqualToRect(cover.frame, frame)) cover.frame = frame;
    }
    if (!SRLUpdateGlyphMask(input)) SRLClearGlyphs(input);
}

// When a word wraps, its earlier letters move too. Return in the middle of
// a line instead moves the suffix after the caret. Bound both scans to one row.
static NSRange SRLMovedLineRange(UITextView *input, NSString *text, CGRect caret, BOOL hardBreak) {
    NSUInteger start = input.selectedRange.location, end = start;
    for (NSUInteger i = 0; i < 32; ++i) {
        if (hardBreak ? end >= text.length : start == 0) break;
        NSRange part = [text rangeOfComposedCharacterSequenceAtIndex:hardBreak ? end : start - 1];
        if ([text rangeOfCharacterFromSet:NSCharacterSet.newlineCharacterSet options:0 range:part].location != NSNotFound ||
            !SRLGlyphOnCaretLine(SRLGlyphFrame(input, part), caret)) break;
        if (hardBreak) end = NSMaxRange(part);
        else start = part.location;
    }
    return NSMakeRange(start, end - start);
}

static void SRLFinishGlyphAnimations(UITextView *input, NSArray *covers) {
    NSMutableArray *views = objc_getAssociatedObject(input, &SRLGlyphViewsKey);
    BOOL removed = NO;
    for (SRLComposerGlyph *cover in covers) {
        if (![views containsObject:cover]) continue;
        --cover->activeAnimations;
        if (cover->activeAnimations) continue;
        [cover removeFromSuperview];
        [views removeObjectIdenticalTo:cover];
        removed = YES;
    }
    if (removed) SRLUpdateGlyphMask(input);
}

static void SRLSetGlyphText(UILabel *letter, NSAttributedString *glyph) {
    letter.attributedText = glyph;
    letter.textAlignment = NSTextAlignmentCenter;
    letter.lineBreakMode = NSLineBreakByClipping;
}

// Fade just the new ink. The label's original rise and opacity animations
// continue, and neither completion can unmask the letter before the other.
static void SRLBlendVowel(UITextView *input, SRLComposerGlyph *cover, NSAttributedString *glyph) {
    UILabel *letter = cover.subviews.firstObject;
    CATransition *tone = [CATransition animation];
    tone.type = kCATransitionFade;
    tone.duration = 0.13;
    tone.timingFunction = [CAMediaTimingFunction functionWithName:kCAMediaTimingFunctionEaseOut];
    ++cover->activeAnimations;
    [CATransaction begin];
    [CATransaction setCompletionBlock:^{ SRLFinishGlyphAnimations(input, @[cover]); }];
    [letter.layer addAnimation:tone forKey:@"srl.vowel"];
    SRLSetGlyphText(letter, glyph);
    [CATransaction commit];
}

static void SRLRevealTypedGlyphs(UITextView *input, NSString *text, NSRange added, CGRect caret,
                                 BOOL replacement, NSUInteger rewriteLen, BOOL newLine) {
    NSMutableArray *covers = [NSMutableArray array];
    NSMutableArray *views = objc_getAssociatedObject(input, &SRLGlyphViewsKey);
    [text enumerateSubstringsInRange:added options:NSStringEnumerationByComposedCharacterSequences
        usingBlock:^(NSString *part, NSRange range, __unused NSRange enclosing, __unused BOOL *stop) {
            if (![part stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceAndNewlineCharacterSet].length ||
                NSMaxRange(range) > input.textStorage.length ||
                [input.textStorage attribute:NSAttachmentAttributeName atIndex:range.location effectiveRange:NULL]) return;
            CGRect rect = SRLGlyphFrame(input, range);
            if (!SRLGlyphOnCaretLine(rect, caret)) return;
            NSMutableAttributedString *glyph = [[[input.textStorage attributedSubstringFromRange:range] mutableCopy] autorelease];
            [glyph removeAttribute:NSBackgroundColorAttributeName range:NSMakeRange(0, glyph.length)];
            BOOL rewritten = rewriteLen > 0 && range.location < added.location + rewriteLen;
            if (rewritten) {
                for (SRLComposerGlyph *active in views) {
                    if (active->textOffset != range.location) continue;
                    SRLBlendVowel(input, active, glyph);
                    return;
                }
                // Settled letters only changed their diacritic; update in place without rising.
                return;
            }
            SRLComposerGlyph *cover = [[[SRLComposerGlyph alloc] initWithFrame:rect] autorelease];
            cover->textOffset = range.location;
            cover->activeAnimations = 1;
            cover.backgroundColor = UIColor.clearColor;
            cover.opaque = NO;
            cover.userInteractionEnabled = NO;
            cover.accessibilityElementsHidden = YES;
            // Leave room for stacked marks without widening the hole in the text mask.
            CGFloat padding = ceil(rect.size.height * 0.25);
            UILabel *letter = [[[UILabel alloc] initWithFrame:CGRectInset(cover.bounds, -padding, -padding)] autorelease];
            letter.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
            letter.font = input.font;
            letter.textColor = input.textColor ?: UIColor.labelColor;
            SRLSetGlyphText(letter, glyph);
            letter.backgroundColor = UIColor.clearColor;
            letter.opaque = NO;
            // Letters appended after a diacritic rewrite (e.g. hò+a+n -> hoàn) get a full entrance.
            BOOL replacingLetter = !rewriteLen && replacement;
            letter.alpha = newLine ? 0.65 : (replacingLetter ? 0.84 : 0);
            CGFloat offset = newLine ? -MIN(10.0, rect.size.height * 0.48) : (replacingLetter ? 1.5 : 5.0);
            letter.transform = CGAffineTransformMakeTranslation(0, offset);
            [cover addSubview:letter];
            [input addSubview:cover];
            [covers addObject:cover];
        }];
    if (!covers.count) return;
    if (!views) {
        views = [NSMutableArray array];
        objc_setAssociatedObject(input, &SRLGlyphViewsKey, views, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    }
    [views addObjectsFromArray:covers];
    if (!SRLUpdateGlyphMask(input)) {
        SRLClearGlyphs(input);
        return;
    }
    NSTimeInterval duration = (!rewriteLen && replacement) ? 0.115 : 0.20;
    if (newLine) duration = 0.18;
    [UIView animateWithDuration:duration delay:0 options:UIViewAnimationOptionCurveEaseOut |
        UIViewAnimationOptionAllowUserInteraction animations:^{
            for (UIView *cover in covers) {
                UIView *letter = cover.subviews.firstObject;
                letter.alpha = 1;
                letter.transform = CGAffineTransformIdentity;
            }
        } completion:^(__unused BOOL finished) {
            SRLFinishGlyphAnimations(input, covers);
        }];
}

static void SRLAnimateComposerCaret(UITextView *input, CGRect old, CGRect target, BOOL lineChange) {
    if (lineChange) {
        // Enter at the destination column so the caret never sweeps across a word.
        SRLFinishCaret(input);
        CGFloat travel = MIN(16.0, target.size.height * 0.75);
        old = CGRectOffset(target, 0, target.origin.y < old.origin.y ? travel : -travel);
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
        cursor.alpha = lineChange ? 0.35 : 1.0;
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
    [UIView animateWithDuration:(lineChange ? 0.16 : 0.085) delay:0 options:UIViewAnimationOptionBeginFromCurrentState |
        UIViewAnimationOptionAllowUserInteraction | UIViewAnimationOptionCurveEaseOut animations:^{
            cursor.alpha = 1;
            cursor.frame = destination;
        } completion:^(__unused BOOL finished) {
            if (cursor.tag == generation && objc_getAssociatedObject(input, &SRLCaretViewKey) == cursor)
                SRLFinishCaret(input);
        }];
}

static void SRLAnimateComposerEdit(UITextView *input, BOOL allowLayoutRetry) {
    if (!input.isFirstResponder || input.secureTextEntry) {
        SRLResetComposerEdit(input);
        return;
    }
    NSString *before = objc_getAssociatedObject(input, &SRLTypedTextKey);
    NSString *text = input.text ?: @"";
    BOOL changed = before && ![before isEqualToString:text];
    NSValue *box = objc_getAssociatedObject(input, &SRLCaretRectKey);
    CGRect old = box ? box.CGRectValue : CGRectNull;
    NSUInteger caret = changed ? input.selectedRange.location : NSNotFound;
    NSRange edit = NSMakeRange(NSNotFound, 0);
    NSRange replaced = NSMakeRange(NSNotFound, 0);
    if (changed && !CGRectIsNull(old)) edit = SRLComposerEditRange(before, text, caret, &replaced);
    BOOL marked = input.markedTextRange != nil;
    NSUInteger rewriteLen = (marked || replaced.length)
        ? SRLDiacriticRewriteLength(before, replaced, text, edit) : 0;
    BOOL diacriticRewrite = rewriteLen > 0 && replaced.length > 0;
    // Telex can mark a vowel before committing the same spelling. Let an
    // in-flight diacritic edit follow; leave other IME candidates to UIKit.
    if (marked && (!rewriteLen || !input.selectedTextRange.empty)) {
        if (changed) {
            SRLFinishCaret(input);
            if (replaced.length || NSMaxRange(edit) != text.length) SRLClearGlyphs(input);
        }
        return;
    }
    CGRect target = SRLCaretFrame(input);
    // Messenger can resize the input one pass after Return. Keep the original
    // baseline until the new row is on screen, even if another key arrives.
    if (allowLayoutRetry && CGRectIsNull(target) && input.window &&
        input.selectedTextRange.empty && !UIAccessibilityIsReduceMotionEnabled()) {
        dispatch_async(dispatch_get_main_queue(), ^{
            [input.superview layoutIfNeeded];
            SRLAnimateComposerEdit(input, NO);
        });
        return;
    }
    NSValue *bounds = objc_getAssociatedObject(input, &SRLComposerBoundsKey);
    BOOL layoutChanged = !bounds || !CGRectEqualToRect(bounds.CGRectValue, input.bounds);
    BOOL caretChanged = !CGRectEqualToRect(old, target);
    if (before && !changed && !layoutChanged && !caretChanged) return;
    if (!before || changed)
        objc_setAssociatedObject(input, &SRLTypedTextKey, text, OBJC_ASSOCIATION_COPY_NONATOMIC);
    if (layoutChanged)
        objc_setAssociatedObject(input, &SRLComposerBoundsKey, [NSValue valueWithCGRect:input.bounds],
                                 OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    if (caretChanged)
        objc_setAssociatedObject(input, &SRLCaretRectKey, CGRectIsNull(target) ? nil : [NSValue valueWithCGRect:target],
                                 OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    // Unmarking can change caret metrics without changing the letter again.
    if (!changed && !CGRectIsNull(target)) {
        SRLRealignGlyphs(input, text, replaced, edit, 0, target);
        if (caretChanged) SRLFinishCaret(input);
        return;
    }
    if (edit.location == NSNotFound || !text.length || CGRectIsNull(target)) {
        SRLStopComposerAnimations(input);
        return;
    }

    BOOL insertedBreak = [text rangeOfCharacterFromSet:NSCharacterSet.newlineCharacterSet
                                                options:0 range:edit].location != NSNotFound;
    BOOL lineChange = insertedBreak || fabs(old.origin.y - target.origin.y) > target.size.height * 0.5;
    SRLFinishLineLift(input);
    BOOL append = !replaced.length && NSMaxRange(edit) == text.length;
    if (lineChange || (!append && !diacriticRewrite))
        SRLClearGlyphs(input);
    else if (diacriticRewrite || layoutChanged)
        SRLRealignGlyphs(input, text, replaced, edit, rewriteLen, target);

    if (lineChange && edit.length) {
        BOOL emptyLine = caret > 0 && [NSCharacterSet.newlineCharacterSet characterIsMember:[text characterAtIndex:caret - 1]];
        edit = SRLMovedLineRange(input, text, target, emptyLine);
        if (!edit.length && emptyLine) {
            // At the end of a message Return has no new glyph. Ease the previous
            // lines upward with the growing field, leaving the capsule in place.
            UIView *canvas = SRLFindGlyphCanvas(input, 5);
            CABasicAnimation *lift = [CABasicAnimation animationWithKeyPath:@"transform.translation.y"];
            lift.additive = YES;
            lift.fromValue = @(MIN(12.0, target.size.height * 0.55));
            lift.toValue = @0;
            lift.duration = 0.16;
            lift.timingFunction = [CAMediaTimingFunction functionWithName:kCAMediaTimingFunctionEaseOut];
            [canvas.layer addAnimation:lift forKey:@"srl.lineLift"];
            objc_setAssociatedObject(input, &SRLLineLiftKey, canvas.layer, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        }
    }
    if (edit.length) SRLRevealTypedGlyphs(input, text, edit, target, replaced.length > 0,
                                          lineChange ? 0 : (diacriticRewrite ? rewriteLen : 0), lineChange);
    SRLAnimateComposerCaret(input, old, target, lineChange);
}

static char SRLComposerPendingKey;
static void SRLQueueComposerEdit(UITextView *input) {
    if (![input isKindOfClass:UITextView.class] || input.secureTextEntry || !input.isFirstResponder) return;
    // A keyboard can mark, replace and commit within one run-loop pass.
    // Decide which covers to retire only after the final text and layout agree.
    if (objc_getAssociatedObject(input, &SRLComposerPendingKey)) return;
    objc_setAssociatedObject(input, &SRLComposerPendingKey, @YES, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    dispatch_async(dispatch_get_main_queue(), ^{
        [input.superview layoutIfNeeded];
        [input layoutIfNeeded];
        objc_setAssociatedObject(input, &SRLComposerPendingKey, nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        SRLAnimateComposerEdit(input, YES);
    });
}

// Some keyboards clear marked text without issuing a second textDidChange:.
static void SRLComposerUnmark(UITextView *input, SEL cmd) {
    BOOL composing = input.markedTextRange != nil;
    gComposerUnmark(input, cmd);
    if (composing && SRLIsComposerInput(input)) SRLQueueComposerEdit(input);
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
                    W00TInstallMessengerPerformance();
                    for (NSNotificationName name in @[UIKeyboardWillShowNotification, UIKeyboardWillHideNotification,
                                                      UIKeyboardWillChangeFrameNotification]) {
                        [[NSNotificationCenter defaultCenter] addObserverForName:name object:nil
                            queue:[NSOperationQueue mainQueue] usingBlock:^(NSNotification *note) {
                                SRLKeyboardFrameWillChange(note);
                            }];
                    }
                    [[NSNotificationCenter defaultCenter] addObserverForName:UITextViewTextDidBeginEditingNotification
                        object:nil queue:[NSOperationQueue mainQueue] usingBlock:^(NSNotification *note) {
                            UITextView *input = note.object;
                            if (!SRLIsComposerInput(input)) return;
                            SRLAnimateComposerEdit(input, NO);
                            SRLQueueComposerEdit(input);
                        }];
                    [[NSNotificationCenter defaultCenter] addObserverForName:UITextViewTextDidEndEditingNotification
                        object:nil queue:[NSOperationQueue mainQueue] usingBlock:^(NSNotification *note) {
                            SRLResetComposerEdit(note.object);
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
            _dyld_register_func_for_add_image(SRLImageAddedCallback);
            atomic_store(&gWatchNewImages, YES);
            SRLInstallHooksIfReady();
        }
    }
}
