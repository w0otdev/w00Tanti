// W00TW34K.dylib — Standalone anonymous read, focus-newest-message, local themes and pins
// Compatible with both Messenger (591.0.0 + LEM 2.1.3) and Facebook (588.1.0 + MaxFB / FacebookPlus / FBSideloadfix).
// Compile with: -fno-objc-arc -arch arm64 -miphoneos-version-min=15.1 -dynamiclib

#import <CoreFoundation/CoreFoundation.h>
#import <Foundation/Foundation.h>
#import <QuartzCore/QuartzCore.h>
#import <Security/Security.h>
#import <UIKit/UIKit.h>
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
typedef void (*VoidObjBoolIMP)(id, SEL, id, BOOL);
typedef void (*VoidObjObjIMP)(id, SEL, id, id);
typedef void (*VoidObjObjObjIMP)(id, SEL, id, id, id);
typedef void (*ListDidUpdateIMP)(id, SEL, id, id, id);

typedef void (*HandleLogOutIMP)(id, SEL, id, NSUInteger, BOOL, BOOL, id);
typedef void (*HandleSwitchCAAIMP)(id, SEL, id, NSUInteger, BOOL, id, id, id);
typedef void (*HandleLogoutMSplitIMP)(id, SEL, id, NSUInteger, id);
typedef void (*DidInvalidateTokenIMP)(id, SEL, id, id, NSInteger);
typedef BOOL (*BoolBoolIMP)(id, SEL, BOOL);
typedef BOOL (*BoolObjIMP)(id, SEL, id);
typedef NSInteger (*IntNoArgIMP)(id, SEL);
typedef id (*InitPersisterIMP)(id, SEL, id, NSUInteger);
typedef id (*LoadItemSyncIMP)(id, SEL, NSError **);
typedef BOOL (*BoolObjErrIMP)(id, SEL, id, NSError **);
typedef BOOL (*BoolErrIMP)(id, SEL, NSError **);
typedef void (*KeychainQueueCallbacksIMP)(id, SEL, id, id, id);
typedef void (*KeychainItemQueueCallbacksIMP)(id, SEL, id, id, id, id);
typedef id (*ObjObjObjIMP)(id, SEL, id, id);

typedef id (*InitFBLogoutVC5IMP)(id, SEL, id, id, NSUInteger, id, id);
typedef id (*InitFBLogoutVC7IMP)(id, SEL, id, id, NSUInteger, id, id, id, id);
typedef void (*FBCompletedLoginIMP)(id, SEL, id, id, id, id, id, id, id);
typedef void (*FBCompletedSwitchIMP)(id, SEL, id, id, id, id, id, id, id, BOOL);
typedef void (*FBLoginMetaAccountIMP)(id, SEL, id, id, id, id, id, BOOL);
typedef void (*ApplyThemeUpdateIMP)(id, SEL, id, id, id, id, id);

// Callback block typedefs verified against Messenger + Facebook Mach-O binaries.
typedef void (^SRLFXFetchCompletion)(NSArray *items, NSArray *errors);
typedef void (^SRLFXRemoveCompletion)(NSArray *errors);
typedef void (^SRLClearCredsCompletion)(BOOL success, NSError *error);
typedef void (^SRLKeychainLoadSuccess)(id item);
typedef void (^SRLKeychainErrorBlock)(NSError *error);
typedef void (^SRLKeychainVoidBlock)(void);
typedef id (^SRLKeychainUpdateBlock)(id existingItem);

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

// Part 2: Anti-session-kick originals (Foundation).
static VoidObjIMP gOrigNCPostNote = NULL;
static VoidObjObjObjIMP gOrigNCPostNameObjInfo = NULL;

// Part 2: Anti-session-kick originals (Messenger LSAppDelegate).
static HandleLogOutIMP gOrigHandleLogOut = NULL;
static HandleSwitchCAAIMP gOrigHandleSwitchCAA = NULL;
static HandleLogoutMSplitIMP gOrigHandleLogoutMSplit = NULL;
static VoidObjObjIMP gOrigLogOutDiffActiveUser = NULL;
static VoidObjObjIMP gOrigWillInvalidateToken = NULL;
static DidInvalidateTokenIMP gOrigDidInvalidateToken = NULL;
static VoidObjIMP gOrigPresentLoginWindow = NULL;

// Part 2: Anti-session-kick originals (Shared LightSpeed / FX).
static BoolBoolIMP gOrigIsMissingUUID = NULL;
static VoidObjObjIMP gOrigFXFetch = NULL;
static VoidObjObjIMP gOrigFXRemove = NULL;
static InitPersisterIMP gOrigLSInitPersister = NULL;
static VoidObjIMP gOrigLSClearCachedCreds = NULL;
static LoadItemSyncIMP gOrigLSLoadItemSync = NULL;
static KeychainQueueCallbacksIMP gOrigLSLoadItemAsync = NULL;
static BoolObjErrIMP gOrigLSSaveItemSync = NULL;
static KeychainItemQueueCallbacksIMP gOrigLSSaveItemAsync = NULL;
static BoolObjErrIMP gOrigLSUpdateItemSync = NULL;
static KeychainItemQueueCallbacksIMP gOrigLSUpdateItemAsync = NULL;
static BoolErrIMP gOrigLSRemoveItemSync = NULL;
static KeychainQueueCallbacksIMP gOrigLSRemoveItemAsync = NULL;
static ObjObjObjIMP gOrigLSAuthSettingsRead = NULL;
static VoidObjObjIMP gOrigLSAuthSettingsWrite = NULL;

// Part 2: Anti-session-kick originals (Shared FBKeychainItemController).
static LoadItemSyncIMP gOrigFBLoadItemSync = NULL;
static KeychainQueueCallbacksIMP gOrigFBLoadItemAsync = NULL;
static BoolObjErrIMP gOrigFBSaveItemSync = NULL;
static KeychainItemQueueCallbacksIMP gOrigFBSaveItemAsync = NULL;
static BoolObjErrIMP gOrigFBUpdateItemSync = NULL;
static KeychainItemQueueCallbacksIMP gOrigFBUpdateItemAsync = NULL;
static BoolErrIMP gOrigFBRemoveItemSync = NULL;
static KeychainQueueCallbacksIMP gOrigFBRemoveItemAsync = NULL;

// Part 2: Anti-session-kick originals (Facebook Session / Logout / UUID).
static VoidObjIMP gOrigFBHandleInvalidToken = NULL;
static InitPersisterIMP gOrigFBInitPersister = NULL;
static VoidNoArgIMP gOrigFBResetSessionStore = NULL;
static FBCompletedLoginIMP gOrigFBCompletedLogin = NULL;
static FBCompletedSwitchIMP gOrigFBCompletedSwitch = NULL;
static BoolObjIMP gOrigFBDoesUUIDMatch = NULL;
static VoidObjIMP gOrigFBPersistUUID = NULL;
static VoidNoArgIMP gOrigFBClearUUID = NULL;
static InitFBLogoutVC5IMP gOrigFBLogoutVC5 = NULL;
static InitFBLogoutVC7IMP gOrigFBLogoutVC7 = NULL;
static VoidObjIMP gOrigFBPerformSwitchUser = NULL;
static ListDidUpdateIMP gOrigFBQueryUserSwitch = NULL;
static VoidObjBoolIMP gOrigFBLoginProfileSwitch = NULL;
static FBLoginMetaAccountIMP gOrigFBLoginMetaAccount = NULL;
static ListDidUpdateIMP gOrigFBLoginNewRegUser = NULL;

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

#if 0 // Exclude session overrides from this build.
#pragma mark - Part 2: Anti-Session-Kick Vault & Logout Gate

static NSString * const kSRLServiceMessenger   = @"com.facebook.messenger";
static NSString * const kSRLServicePersistent  = @"com.facebook.persistent";
static NSString * const kSRLServicePage        = @"com.facebook.lightspeed.page";
static NSString * const kSRLServiceDualboot    = @"com.facebook.lightspeed.dualboot";
static NSString * const kSRLServiceFBGraph     = @"com.facebook.graph";
static NSString * const kSRLServiceFBGraphDev  = @"com.facebook.graph-dev";
static NSString * const kSRLServiceSecureToken = @"com.meta.secure-token-store";

static NSString * const kSRLKeyLoginUUID       = @"FBLoginUUID";
static NSString * const kSRLKeyFBProfileToken  = @"FBActiveProfileAccessToken";
static NSString * const kSRLKeyFBProfileFBID   = @"FBActiveProfileFBID";
static NSString * const kSRLDefaultsUUIDKey    = @"MSGLoginUUIDKey";
static NSString * const kSRLFXAuthCallerCtx    = @"msgr_growth_access_FX_access_msgr_fb_sso";
static NSString * const kSRLNotifInvalidToken  = @"MCINetworkAccessTokenInvalidNotification";
static NSString * const kSRLNotifInvalidMQTT   = @"MCINetworkMQTTInvalidSessionNotification";
static NSString * const kSRLNotifFBInvalidTok  = @"FBInvalidAccessTokenErrorNotification";

static os_unfair_lock gLogoutLock = OS_UNFAIR_LOCK_INIT;
// shortcut: explicit logout uses a 20s suppression window and local sandbox plist vault, upgrade to hooking exact logout completion if slow networks exceed 20s.
static CFAbsoluteTime gExplicitLogoutUntil = 0.0;

static dispatch_queue_t SRLVaultQueue(void) {
    static dispatch_queue_t q = NULL;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{
        q = dispatch_queue_create("com.srl.sessionvault", DISPATCH_QUEUE_SERIAL);
    });
    return q;
}

static NSMutableDictionary *gVaultCache = nil;

static BOOL SRLIsExplicitLogoutActive(void) {
    os_unfair_lock_lock(&gLogoutLock);
    BOOL active = (gExplicitLogoutUntil > 0.0) && (CFAbsoluteTimeGetCurrent() < gExplicitLogoutUntil);
    os_unfair_lock_unlock(&gLogoutLock);
    return active;
}

static void SRLCancelExplicitLogout(void) {
    os_unfair_lock_lock(&gLogoutLock);
    gExplicitLogoutUntil = 0.0;
    os_unfair_lock_unlock(&gLogoutLock);
}

static NSString *SRLVaultFilePath(void) {
    static NSString *path = nil;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{
        NSArray *dirs = NSSearchPathForDirectoriesInDomains(NSApplicationSupportDirectory, NSUserDomainMask, YES);
        NSString *dir = [dirs firstObject];
        if ([dir length] > 0) {
            [[NSFileManager defaultManager] createDirectoryAtPath:dir withIntermediateDirectories:YES attributes:nil error:NULL];
            path = [[dir stringByAppendingPathComponent:@".srl_session_vault.plist"] retain];
        }
    });
    return path;
}

// Must be called on SRLVaultQueue().
static NSMutableDictionary *SRLLoadVaultLocked(void) {
    if (gVaultCache) return gVaultCache;
    NSMutableDictionary *loaded = nil;
    NSString *path = SRLVaultFilePath();
    if (path) {
        NSData *data = [NSData dataWithContentsOfFile:path];
        if ([data length] > 0) {
            id obj = [NSPropertyListSerialization propertyListWithData:data
                                                               options:NSPropertyListMutableContainersAndLeaves
                                                                format:NULL
                                                                 error:NULL];
            if ([obj isKindOfClass:[NSMutableDictionary class]]) {
                loaded = [obj retain];
            } else if ([obj isKindOfClass:[NSDictionary class]]) {
                loaded = [obj mutableCopy];
            }
        }
    }
    if (!loaded) {
        loaded = [[NSMutableDictionary alloc] init];
    }
    gVaultCache = loaded;
    return gVaultCache;
}

// Must be called on SRLVaultQueue().
static void SRLPersistVaultLocked(NSDictionary *vault) {
    NSString *path = SRLVaultFilePath();
    if (!path || !vault) return;
    NSData *data = [NSPropertyListSerialization dataWithPropertyList:vault
                                                              format:NSPropertyListBinaryFormat_v1_0
                                                             options:0
                                                               error:NULL];
    if ([data length] == 0) return;
    [data writeToFile:path
              options:(NSDataWritingAtomic | NSDataWritingFileProtectionCompleteUntilFirstUserAuthentication)
                error:NULL];
    NSURL *url = [NSURL fileURLWithPath:path];
    [url setResourceValue:@YES forKey:NSURLIsExcludedFromBackupKey error:NULL];
}

static void SRLClearVault(void) {
    dispatch_sync(SRLVaultQueue(), ^{
        @autoreleasepool {
            [gVaultCache release];
            gVaultCache = [[NSMutableDictionary alloc] init];
            NSString *path = SRLVaultFilePath();
            if (path) {
                [[NSFileManager defaultManager] removeItemAtPath:path error:NULL];
            }
        }
    });
}

static void SRLBeginExplicitLogout(void) {
    os_unfair_lock_lock(&gLogoutLock);
    gExplicitLogoutUntil = CFAbsoluteTimeGetCurrent() + 20.0;
    os_unfair_lock_unlock(&gLogoutLock);
    SRLClearVault();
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

static BOOL SRLIsPrimarySessionServiceID(NSString *svc) {
    if (![svc isKindOfClass:[NSString class]]) return NO;
    return [svc isEqualToString:kSRLServiceMessenger] ||
           [svc isEqualToString:kSRLServiceFBGraph] ||
           [svc isEqualToString:kSRLServiceFBGraphDev] ||
           [svc hasSuffix:@".graph"];
}

static BOOL SRLIsAuthServiceID(NSString *svc) {
    if (![svc isKindOfClass:[NSString class]]) return NO;
    return SRLIsPrimarySessionServiceID(svc) ||
           [svc isEqualToString:kSRLServicePersistent] ||
           [svc isEqualToString:kSRLServicePage] ||
           [svc isEqualToString:kSRLServiceDualboot] ||
           [svc isEqualToString:kSRLServiceSecureToken] ||
           [svc hasSuffix:@".com.meta.secure-token-store"];
}

static BOOL SRLIsAuxAuthServiceID(NSString *svc) {
    if (![svc isKindOfClass:[NSString class]]) return NO;
    return [svc isEqualToString:kSRLServicePersistent] ||
           [svc isEqualToString:kSRLServiceSecureToken] ||
           [svc hasSuffix:@".com.meta.secure-token-store"];
}

static NSString *SRLKeychainServiceID(id controller) {
    if (!controller) return nil;
    SEL sel = sel_registerName("serviceID");
    if (![controller respondsToSelector:sel]) return nil;
    id val = ((id (*)(id, SEL))objc_msgSend)(controller, sel);
    return [val isKindOfClass:[NSString class]] ? (NSString *)val : nil;
}

static BOOL SRLIsValidKeychainItem(NSString *svc, id item, BOOL isFB) {
    if (!item || !svc) return NO;
    SEL uidSel = sel_registerName("userID");
    SEL secSel = sel_registerName("secretValue");
    SEL genSel = sel_registerName("genericData");
    if (![item respondsToSelector:uidSel] || ![item respondsToSelector:secSel] || ![item respondsToSelector:genSel]) {
        return NO;
    }
    id uid = ((id (*)(id, SEL))objc_msgSend)(item, uidSel);
    id sec = ((id (*)(id, SEL))objc_msgSend)(item, secSel);
    id gen = ((id (*)(id, SEL))objc_msgSend)(item, genSel);
    BOOL hasUid = [uid isKindOfClass:[NSString class]] && [(NSString *)uid length] > 0;
    BOOL hasSec = [sec isKindOfClass:[NSString class]] && [(NSString *)sec length] > 0;
    if (isFB && [gen isKindOfClass:[NSDictionary class]]) {
        NSDictionary *gd = (NSDictionary *)gen;
        if (!hasUid) {
            id pUid = [gd objectForKey:kSRLKeyFBProfileFBID];
            hasUid = [pUid isKindOfClass:[NSString class]] && [(NSString *)pUid length] > 0;
        }
        if (!hasSec) {
            id pTok = [gd objectForKey:kSRLKeyFBProfileToken];
            hasSec = [pTok isKindOfClass:[NSString class]] && [(NSString *)pTok length] > 0;
        }
    }
    if (SRLIsAuxAuthServiceID(svc)) {
        BOOL hasGen = [gen isKindOfClass:[NSDictionary class]] && [(NSDictionary *)gen count] > 0;
        return hasSec || hasGen;
    }
    return hasUid && hasSec;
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

static BOOL SRLVaultHasActiveSession(void) {
    __block BOOL has = NO;
    dispatch_sync(SRLVaultQueue(), ^{
        @autoreleasepool {
            NSMutableDictionary *vault = SRLLoadVaultLocked();
            NSDictionary *lsItems = [vault objectForKey:@"lsItems"];
            if ([lsItems isKindOfClass:[NSDictionary class]] && [lsItems objectForKey:kSRLServiceMessenger]) {
                has = YES;
                return;
            }
            NSDictionary *fbItems = [vault objectForKey:@"fbItems"];
            if ([fbItems isKindOfClass:[NSDictionary class]]) {
                for (id k in fbItems) {
                    if ([k isKindOfClass:[NSString class]] && SRLIsPrimarySessionServiceID((NSString *)k)) {
                        has = YES;
                        return;
                    }
                }
            }
            NSArray *fxItems = [vault objectForKey:@"fxItems"];
            if ([fxItems isKindOfClass:[NSArray class]] && [fxItems count] > 0) {
                has = YES;
            }
        }
    });
    return has;
}

static void SRLVaultSaveKeychainItem(NSString *svc, id item, BOOL isFB) {
    if (!SRLIsValidKeychainItem(svc, item, isFB)) return;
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

    NSString *discoveredUUID = nil;
    if (SRLIsPrimarySessionServiceID(svc) && [cleanGen isKindOfClass:[NSDictionary class]]) {
        id u = [(NSDictionary *)cleanGen objectForKey:kSRLKeyLoginUUID];
        if ([u isKindOfClass:[NSString class]] && [(NSString *)u length] > 0) {
            discoveredUUID = [(NSString *)u copy];
        }
    }

    NSString *bucket = isFB ? @"fbItems" : @"lsItems";
    NSString *uuidVaultKey = isFB ? @"fbLoginUUID" : @"loginUUID";
    NSString *svcCopy = [svc copy];
    dispatch_sync(SRLVaultQueue(), ^{
        @autoreleasepool {
            NSMutableDictionary *vault = SRLLoadVaultLocked();
            NSMutableDictionary *itemsDict = [vault objectForKey:bucket];
            if (![itemsDict isKindOfClass:[NSMutableDictionary class]]) {
                itemsDict = [itemsDict isKindOfClass:[NSDictionary class]]
                    ? [[itemsDict mutableCopy] autorelease]
                    : [NSMutableDictionary dictionary];
                [vault setObject:itemsDict forKey:bucket];
            }
            BOOL changed = NO;
            NSDictionary *existing = [itemsDict objectForKey:svcCopy];
            if (![existing isKindOfClass:[NSDictionary class]] || ![existing isEqualToDictionary:entry]) {
                [itemsDict setObject:entry forKey:svcCopy];
                changed = YES;
            }
            if (discoveredUUID) {
                id curUUID = [vault objectForKey:uuidVaultKey];
                if (![curUUID isKindOfClass:[NSString class]] || ![(NSString *)curUUID isEqualToString:discoveredUUID]) {
                    [vault setObject:discoveredUUID forKey:uuidVaultKey];
                    changed = YES;
                }
            }
            if (changed) {
                SRLPersistVaultLocked(vault);
            }
        }
    });

    [svcCopy release];
    [discoveredUUID release];
    [entry release];
}

// Returns +0 autoreleased LSKeychainItem or FBKeychainItem, or nil.
static id SRLVaultRestoreKeychainItem(NSString *svc, BOOL isFB) {
    if (!SRLIsAuthServiceID(svc)) return nil;
    __block NSDictionary *entry = nil;
    NSString *bucket = isFB ? @"fbItems" : @"lsItems";
    NSString *svcCopy = [svc copy];
    dispatch_sync(SRLVaultQueue(), ^{
        @autoreleasepool {
            NSMutableDictionary *vault = SRLLoadVaultLocked();
            NSDictionary *itemsDict = [vault objectForKey:bucket];
            id found = [itemsDict isKindOfClass:[NSDictionary class]] ? [itemsDict objectForKey:svcCopy] : nil;
            if ([found isKindOfClass:[NSDictionary class]]) {
                entry = [found copy];
            }
        }
    });
    [svcCopy release];
    if (!entry) return nil;

    Class itemCls = objc_getClass(isFB ? "FBKeychainItem" : "LSKeychainItem");
    if (!itemCls) {
        [entry release];
        return nil;
    }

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
    [entry release];
    return [inst autorelease];
}

static void SRLVaultSaveFXItems(NSArray *items) {
    if (![items isKindOfClass:[NSArray class]] || [items count] == 0) return;
    NSMutableArray *serialized = [[NSMutableArray alloc] initWithCapacity:[items count]];
    NSString *discoveredUUID = nil;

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
            if (appSrc == 5 && !discoveredUUID) {
                id u = [(NSDictionary *)cleanGen objectForKey:kSRLKeyLoginUUID];
                if ([u isKindOfClass:[NSString class]] && [(NSString *)u length] > 0) {
                    discoveredUUID = [(NSString *)u copy];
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
                if (discoveredUUID) {
                    id curUUID = [vault objectForKey:@"loginUUID"];
                    if (![curUUID isKindOfClass:[NSString class]] || ![(NSString *)curUUID isEqualToString:discoveredUUID]) {
                        [vault setObject:discoveredUUID forKey:@"loginUUID"];
                        changed = YES;
                    }
                }
                if (changed) {
                    SRLPersistVaultLocked(vault);
                }
            }
        });
    }

    [discoveredUUID release];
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

#pragma mark - Part 2: Shared Keychain Controller Helpers (LSKeychainItemController & FBKeychainItemController)

static id SRLHandleLoadItemSync(id self, SEL _cmd, NSError **outError, LoadItemSyncIMP orig, BOOL isFB) {
    NSString *svc = SRLKeychainServiceID(self);
    if (!SRLIsAuthServiceID(svc)) {
        return orig(self, _cmd, outError);
    }
    id item = orig(self, _cmd, outError);
    if (SRLIsValidKeychainItem(svc, item, isFB)) {
        SRLVaultSaveKeychainItem(svc, item, isFB);
        return item;
    }
    if (!SRLIsExplicitLogoutActive()) {
        id restored = SRLVaultRestoreKeychainItem(svc, isFB);
        if (restored) {
            if (outError) *outError = nil;
            return restored;
        }
    }
    return item;
}

static void SRLHandleLoadItemAsync(id self, SEL _cmd, id targetQueue, id onSuccess, id onError, KeychainQueueCallbacksIMP orig, BOOL isFB) {
    NSString *svc = SRLKeychainServiceID(self);
    if (!SRLIsAuthServiceID(svc)) {
        orig(self, _cmd, targetQueue, onSuccess, onError);
        return;
    }
    SRLKeychainLoadSuccess origSuccess = onSuccess ? [(SRLKeychainLoadSuccess)onSuccess copy] : nil;
    SRLKeychainErrorBlock origError = onError ? [(SRLKeychainErrorBlock)onError copy] : nil;
    NSString *svcCopy = [svc copy];

    SRLKeychainLoadSuccess wrappedSuccess = [^(id item) {
        if (SRLIsValidKeychainItem(svcCopy, item, isFB)) {
            SRLVaultSaveKeychainItem(svcCopy, item, isFB);
            if (origSuccess) origSuccess(item);
            return;
        }
        if (!SRLIsExplicitLogoutActive()) {
            id restored = SRLVaultRestoreKeychainItem(svcCopy, isFB);
            if (restored) {
                if (origSuccess) origSuccess(restored);
                return;
            }
        }
        if (origSuccess) origSuccess(item);
    } copy];

    SRLKeychainErrorBlock wrappedError = [^(NSError *err) {
        if (!SRLIsExplicitLogoutActive()) {
            id restored = SRLVaultRestoreKeychainItem(svcCopy, isFB);
            if (restored) {
                if (origSuccess) origSuccess(restored);
                return;
            }
        }
        if (origError) origError(err);
    } copy];

    [origSuccess release];
    [origError release];
    [svcCopy release];

    orig(self, _cmd, targetQueue, wrappedSuccess, wrappedError);
    [wrappedSuccess release];
    [wrappedError release];
}

static BOOL SRLHandleSaveItemSync(id self, SEL _cmd, id item, NSError **outError, BoolObjErrIMP orig, BOOL isFB) {
    NSString *svc = SRLKeychainServiceID(self);
    if (!SRLIsAuthServiceID(svc) || !SRLIsValidKeychainItem(svc, item, isFB)) {
        return orig(self, _cmd, item, outError);
    }
    if (SRLIsPrimarySessionServiceID(svc)) {
        SRLCancelExplicitLogout();
    }
    id upgraded = SRLCopyItemWithAfterFirstUnlock(item, isFB);
    id targetItem = upgraded ? upgraded : item;
    SRLVaultSaveKeychainItem(svc, targetItem, isFB);
    BOOL ok = orig(self, _cmd, targetItem, outError);
    [upgraded release];
    return ok;
}

static void SRLHandleSaveItemAsync(id self, SEL _cmd, id item, id targetQueue, id onSuccess, id onError, KeychainItemQueueCallbacksIMP orig, BOOL isFB) {
    NSString *svc = SRLKeychainServiceID(self);
    if (!SRLIsAuthServiceID(svc) || !SRLIsValidKeychainItem(svc, item, isFB)) {
        orig(self, _cmd, item, targetQueue, onSuccess, onError);
        return;
    }
    if (SRLIsPrimarySessionServiceID(svc)) {
        SRLCancelExplicitLogout();
    }
    id upgraded = SRLCopyItemWithAfterFirstUnlock(item, isFB);
    id targetItem = upgraded ? upgraded : item;
    SRLVaultSaveKeychainItem(svc, targetItem, isFB);
    orig(self, _cmd, targetItem, targetQueue, onSuccess, onError);
    [upgraded release];
}

static SRLKeychainUpdateBlock SRLWrapUpdateBlock(NSString *svc, id updateBlock, BOOL isFB) {
    SRLKeychainUpdateBlock origUpdate = [(SRLKeychainUpdateBlock)updateBlock copy];
    NSString *svcCopy = [svc copy];
    SRLKeychainUpdateBlock wrapped = [^id(id existingItem) {
        id updated = origUpdate(existingItem);
        if (SRLIsValidKeychainItem(svcCopy, updated, isFB)) {
            if (SRLIsPrimarySessionServiceID(svcCopy)) {
                SRLCancelExplicitLogout();
            }
            id upgraded = SRLCopyItemWithAfterFirstUnlock(updated, isFB);
            id finalItem = upgraded ? [upgraded autorelease] : updated;
            SRLVaultSaveKeychainItem(svcCopy, finalItem, isFB);
            return finalItem;
        }
        return updated;
    } copy];
    [origUpdate release];
    [svcCopy release];
    return wrapped; // +1 retained; caller releases.
}

static BOOL SRLHandleUpdateItemSync(id self, SEL _cmd, id updateBlock, NSError **outError, BoolObjErrIMP orig, BOOL isFB) {
    NSString *svc = SRLKeychainServiceID(self);
    if (!SRLIsAuthServiceID(svc) || !updateBlock) {
        return orig(self, _cmd, updateBlock, outError);
    }
    SRLKeychainUpdateBlock wrapped = SRLWrapUpdateBlock(svc, updateBlock, isFB);
    BOOL ok = orig(self, _cmd, wrapped, outError);
    [wrapped release];
    return ok;
}

static void SRLHandleUpdateItemAsync(id self, SEL _cmd, id updateBlock, id targetQueue, id onSuccess, id onError, KeychainItemQueueCallbacksIMP orig, BOOL isFB) {
    NSString *svc = SRLKeychainServiceID(self);
    if (!SRLIsAuthServiceID(svc) || !updateBlock) {
        orig(self, _cmd, updateBlock, targetQueue, onSuccess, onError);
        return;
    }
    SRLKeychainUpdateBlock wrapped = SRLWrapUpdateBlock(svc, updateBlock, isFB);
    orig(self, _cmd, wrapped, targetQueue, onSuccess, onError);
    [wrapped release];
}

static BOOL SRLHandleRemoveItemSync(id self, SEL _cmd, NSError **outError, BoolErrIMP orig) {
    if (!SRLIsExplicitLogoutActive() && SRLIsAuthServiceID(SRLKeychainServiceID(self))) {
        if (outError) *outError = nil;
        return YES;
    }
    return orig(self, _cmd, outError);
}

static void SRLHandleRemoveItemAsync(id self, SEL _cmd, id targetQueue, id onSuccess, id onError, KeychainQueueCallbacksIMP orig) {
    if (!SRLIsExplicitLogoutActive() && SRLIsAuthServiceID(SRLKeychainServiceID(self))) {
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
    orig(self, _cmd, targetQueue, onSuccess, onError);
}

#pragma mark - Part 2: Foundation Notification Shield (Messenger + Facebook)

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
        !SRLIsExplicitLogoutActive()) {
        return;
    }
    gOrigNCPostNote(self, _cmd, note);
}

static void hook_ncPostNameObjInfo(id self, SEL _cmd, id name, id obj, id userInfo) {
    if (SRLIsBlockedSessionKickNotif(name) && !SRLIsExplicitLogoutActive()) {
        return;
    }
    gOrigNCPostNameObjInfo(self, _cmd, name, obj, userInfo);
}

#pragma mark - Part 2: Messenger LSAppDelegate & Shared FX / LightSpeed Hooks

static void hook_handleLogOut(
    id self, SEL _cmd,
    id mailbox, NSUInteger entryPoint, BOOL shouldRetainSession,
    BOOL passwordlessLoginEnrolled, id completion
) {
    // entryPoint == 0 is reserved for automatic/forced session kicks (invalid access token,
    // invalid mqtt session, nil mailbox); user-initiated logout uses entryPoint >= 2.
    if (entryPoint == 0 && !SRLIsExplicitLogoutActive()) {
        return;
    }
    SRLBeginExplicitLogout();
    gOrigHandleLogOut(self, _cmd, mailbox, entryPoint, shouldRetainSession, passwordlessLoginEnrolled, completion);
}

static void hook_handleSwitchCAA(
    id self, SEL _cmd,
    id mailbox, NSUInteger entryPoint, BOOL shouldRetainSession,
    id parentVC, id response, id loginSource
) {
    SRLBeginExplicitLogout();
    gOrigHandleSwitchCAA(self, _cmd, mailbox, entryPoint, shouldRetainSession, parentVC, response, loginSource);
}

static void hook_handleLogoutMSplit(id self, SEL _cmd, id mailbox, NSUInteger entryPoint, id nonce) {
    SRLBeginExplicitLogout();
    gOrigHandleLogoutMSplit(self, _cmd, mailbox, entryPoint, nonce);
}

static void hook_logOutDiffActiveUser(id self, SEL _cmd, id authData, id completion) {
    SRLBeginExplicitLogout();
    gOrigLogOutDiffActiveUser(self, _cmd, authData, completion);
}

static void hook_willInvalidateToken(id self, SEL _cmd, id authStorage, id token) {
    if (!SRLIsExplicitLogoutActive()) return;
    gOrigWillInvalidateToken(self, _cmd, authStorage, token);
}

static void hook_didInvalidateToken(id self, SEL _cmd, id authStorage, id token, NSInteger accountType) {
    // accountType == 2 is guest user; all other account types trigger forced logout to Account Picker.
    if (accountType != 2 && !SRLIsExplicitLogoutActive()) return;
    gOrigDidInvalidateToken(self, _cmd, authStorage, token, accountType);
}

static void hook_presentLoginWindow(id self, SEL _cmd, id reason) {
    if (!SRLIsExplicitLogoutActive() && SRLVaultHasActiveSession() && [reason isKindOfClass:[NSString class]]) {
        NSString *r = (NSString *)reason;
        if ([r isEqualToString:@"invalid access token"] ||
            [r isEqualToString:@"invalid mqtt session"] ||
            [r isEqualToString:@"Mailbox nil after Language Pack Download"]) {
            return;
        }
    }
    gOrigPresentLoginWindow(self, _cmd, reason);
}

static BOOL hook_isMissingUUID(id self, SEL _cmd, BOOL arg) {
    BOOL missing = gOrigIsMissingUUID(self, _cmd, arg);
    if (missing && !SRLIsExplicitLogoutActive() && SRLVaultHasActiveSession()) {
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
            SRLVaultSaveFXItems(items);
            origComp(items, errors);
            return;
        }
        if (!SRLIsExplicitLogoutActive()) {
            NSArray *restored = SRLVaultRestoreFXItems();
            if ([restored count] > 0) {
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
    if (!SRLIsExplicitLogoutActive() && request) {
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

static id hook_lsInitPersister(id self, SEL _cmd, id keychainController, NSUInteger availability) {
    // Force availability = 1 (kSecAttrAccessibleAfterFirstUnlock) so background wake/respring stays readable.
    (void)availability;
    return gOrigLSInitPersister(self, _cmd, keychainController, 1);
}

static void hook_lsClearCachedCreds(id self, SEL _cmd, id completion) {
    if (!SRLIsExplicitLogoutActive()) {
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

static id hook_lsLoadItemSync(id self, SEL _cmd, NSError **outError) {
    return SRLHandleLoadItemSync(self, _cmd, outError, gOrigLSLoadItemSync, NO);
}
static void hook_lsLoadItemAsync(id self, SEL _cmd, id q, id ok, id err) {
    SRLHandleLoadItemAsync(self, _cmd, q, ok, err, gOrigLSLoadItemAsync, NO);
}
static BOOL hook_lsSaveItemSync(id self, SEL _cmd, id item, NSError **outError) {
    return SRLHandleSaveItemSync(self, _cmd, item, outError, gOrigLSSaveItemSync, NO);
}
static void hook_lsSaveItemAsync(id self, SEL _cmd, id item, id q, id ok, id err) {
    SRLHandleSaveItemAsync(self, _cmd, item, q, ok, err, gOrigLSSaveItemAsync, NO);
}
static BOOL hook_lsUpdateItemSync(id self, SEL _cmd, id blk, NSError **outError) {
    return SRLHandleUpdateItemSync(self, _cmd, blk, outError, gOrigLSUpdateItemSync, NO);
}
static void hook_lsUpdateItemAsync(id self, SEL _cmd, id blk, id q, id ok, id err) {
    SRLHandleUpdateItemAsync(self, _cmd, blk, q, ok, err, gOrigLSUpdateItemAsync, NO);
}
static BOOL hook_lsRemoveItemSync(id self, SEL _cmd, NSError **outError) {
    return SRLHandleRemoveItemSync(self, _cmd, outError, gOrigLSRemoveItemSync);
}
static void hook_lsRemoveItemAsync(id self, SEL _cmd, id q, id ok, id err) {
    SRLHandleRemoveItemAsync(self, _cmd, q, ok, err, gOrigLSRemoveItemAsync);
}

static id hook_lsAuthSettingsRead(id self, SEL _cmd, id key, id defaultValue) {
    id val = gOrigLSAuthSettingsRead(self, _cmd, key, defaultValue);
    if ([key isKindOfClass:[NSString class]] && [(NSString *)key isEqualToString:kSRLDefaultsUUIDKey]) {
        if ([val isKindOfClass:[NSString class]] && [(NSString *)val length] > 0) {
            SRLVaultSaveUUIDForKey(@"loginUUID", (NSString *)val);
            return val;
        }
        if (!SRLIsExplicitLogoutActive()) {
            NSString *restored = SRLVaultGetUUIDForKey(@"loginUUID", @"lsItems", kSRLServiceMessenger);
            if ([restored length] > 0) {
                return restored;
            }
        }
    }
    return val;
}

static void hook_lsAuthSettingsWrite(id self, SEL _cmd, id value, id key) {
    if ([key isKindOfClass:[NSString class]] && [(NSString *)key isEqualToString:kSRLDefaultsUUIDKey]) {
        if ([value isKindOfClass:[NSString class]] && [(NSString *)value length] > 0) {
            SRLVaultSaveUUIDForKey(@"loginUUID", (NSString *)value);
        } else if (!SRLIsExplicitLogoutActive()) {
            // Prevent non-user flows from wiping MSGLoginUUIDKey while a session is active.
            return;
        }
    }
    gOrigLSAuthSettingsWrite(self, _cmd, value, key);
}

#pragma mark - Part 2: Facebook Keychain, Session, Logout & UUID Hooks

static id hook_fbLoadItemSync(id self, SEL _cmd, NSError **outError) {
    return SRLHandleLoadItemSync(self, _cmd, outError, gOrigFBLoadItemSync, YES);
}
static void hook_fbLoadItemAsync(id self, SEL _cmd, id q, id ok, id err) {
    SRLHandleLoadItemAsync(self, _cmd, q, ok, err, gOrigFBLoadItemAsync, YES);
}
static BOOL hook_fbSaveItemSync(id self, SEL _cmd, id item, NSError **outError) {
    return SRLHandleSaveItemSync(self, _cmd, item, outError, gOrigFBSaveItemSync, YES);
}
static void hook_fbSaveItemAsync(id self, SEL _cmd, id item, id q, id ok, id err) {
    SRLHandleSaveItemAsync(self, _cmd, item, q, ok, err, gOrigFBSaveItemAsync, YES);
}
static BOOL hook_fbUpdateItemSync(id self, SEL _cmd, id blk, NSError **outError) {
    return SRLHandleUpdateItemSync(self, _cmd, blk, outError, gOrigFBUpdateItemSync, YES);
}
static void hook_fbUpdateItemAsync(id self, SEL _cmd, id blk, id q, id ok, id err) {
    SRLHandleUpdateItemAsync(self, _cmd, blk, q, ok, err, gOrigFBUpdateItemAsync, YES);
}
static BOOL hook_fbRemoveItemSync(id self, SEL _cmd, NSError **outError) {
    return SRLHandleRemoveItemSync(self, _cmd, outError, gOrigFBRemoveItemSync);
}
static void hook_fbRemoveItemAsync(id self, SEL _cmd, id q, id ok, id err) {
    SRLHandleRemoveItemAsync(self, _cmd, q, ok, err, gOrigFBRemoveItemAsync);
}

static void hook_fbHandleInvalidToken(id self, SEL _cmd, id note) {
    if (!SRLIsExplicitLogoutActive()) return;
    gOrigFBHandleInvalidToken(self, _cmd, note);
}

static id hook_fbInitPersister(id self, SEL _cmd, id keychainController, NSUInteger availability) {
    (void)availability;
    return gOrigFBInitPersister(self, _cmd, keychainController, 1);
}

static void hook_fbResetSessionStore(id self, SEL _cmd) {
    if (!SRLIsExplicitLogoutActive()) return;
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
    BOOL matches = gOrigFBDoesUUIDMatch(self, _cmd, loginUUID);
    if (matches) {
        if ([loginUUID isKindOfClass:[NSString class]] && [(NSString *)loginUUID length] > 0) {
            SRLVaultSaveUUIDForKey(@"fbLoginUUID", (NSString *)loginUUID);
        }
        return YES;
    }
    if (!SRLIsExplicitLogoutActive() && [loginUUID isKindOfClass:[NSString class]] && [(NSString *)loginUUID length] > 0) {
        NSString *saved = SRLVaultGetUUIDForKey(@"fbLoginUUID", @"fbItems", kSRLServiceFBGraph);
        if ((saved && [saved isEqualToString:(NSString *)loginUUID]) || SRLVaultHasActiveSession()) {
            return YES;
        }
    }
    return NO;
}

static void hook_fbPersistUUID(id self, SEL _cmd, id loginUUID) {
    if ([loginUUID isKindOfClass:[NSString class]] && [(NSString *)loginUUID length] > 0) {
        SRLVaultSaveUUIDForKey(@"fbLoginUUID", (NSString *)loginUUID);
    }
    gOrigFBPersistUUID(self, _cmd, loginUUID);
}

static void hook_fbClearUUID(id self, SEL _cmd) {
    if (!SRLIsExplicitLogoutActive()) return;
    gOrigFBClearUUID(self, _cmd);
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
        SRLBeginExplicitLogout();
    }
    return gOrigFBLogoutVC5(self, _cmd, accessToken, logoutReason, logoutSource, session, successBlock);
}

static id hook_fbLogoutVC7(
    id self, SEL _cmd,
    id accessToken, id logoutReason, NSUInteger logoutSource, id session, id successBlock,
    id targetProfileName, id targetProfilePicUrl
) {
    if (SRLIsExplicitFBLogoutSource(logoutSource)) {
        SRLBeginExplicitLogout();
    }
    return gOrigFBLogoutVC7(self, _cmd, accessToken, logoutReason, logoutSource, session, successBlock, targetProfileName, targetProfilePicUrl);
}

static void hook_fbPerformSwitchUser(id self, SEL _cmd, id context) {
    SRLBeginExplicitLogout();
    gOrigFBPerformSwitchUser(self, _cmd, context);
}

static void hook_fbQueryUserSwitch(id self, SEL _cmd, id context, id loggingData, id userSession) {
    SRLBeginExplicitLogout();
    gOrigFBQueryUserSwitch(self, _cmd, context, loggingData, userSession);
}

static void hook_fbLoginProfileSwitch(id self, SEL _cmd, id params, BOOL didReactivate) {
    SRLBeginExplicitLogout();
    gOrigFBLoginProfileSwitch(self, _cmd, params, didReactivate);
}

static void hook_fbLoginMetaAccount(
    id self, SEL _cmd,
    id metaAccount, id metaToken, id profileID, id profileToken, id claim, BOOL didReactivate
) {
    SRLBeginExplicitLogout();
    gOrigFBLoginMetaAccount(self, _cmd, metaAccount, metaToken, profileID, profileToken, claim, didReactivate);
}

static void hook_fbLoginNewRegUser(id self, SEL _cmd, id user, id nonce, id requestId) {
    SRLBeginExplicitLogout();
    gOrigFBLoginNewRegUser(self, _cmd, user, nonce, requestId);
}

#endif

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

static os_unfair_lock gInstallLock = OS_UNFAIR_LOCK_INIT;
static BOOL gFoundationInstalled   = NO;
static BOOL gChatInstalled         = NO;
static BOOL gMessengerAppInstalled = NO;
static BOOL gLSAuthUtilsInstalled  = NO;
static BOOL gFXInstalled           = NO;
static BOOL gLSEngineInstalled     = NO;
static BOOL gFBKeychainInstalled   = NO;
static BOOL gFBSessionInstalled    = NO;
static BOOL gFBMainInstalled       = NO;

#if 0
static void SRLInstallFoundationHooksLocked(void) {
    Class ncCls = object_getClass([NSNotificationCenter defaultCenter]);
    if (!ncCls) ncCls = [NSNotificationCenter class];
    gFoundationInstalled = YES;
    SRLReplaceMethod(ncCls, "postNotification:", (IMP)hook_ncPostNote, (void **)&gOrigNCPostNote);
    SRLReplaceMethod(ncCls, "postNotificationName:object:userInfo:", (IMP)hook_ncPostNameObjInfo, (void **)&gOrigNCPostNameObjInfo);
}

#endif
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

#if 0
static void SRLInstallMessengerAppHooksLocked(void) {
    Class appDelCls = objc_getClass("LSAppDelegate");
    if (!appDelCls) return;
    gMessengerAppInstalled = YES;

    SRLReplaceMethod(appDelCls, "handleLogOutWithMailbox:entryPoint:shouldRetainSession:passwordlessLoginEnrolled:completion:", (IMP)hook_handleLogOut, (void **)&gOrigHandleLogOut);
    SRLReplaceMethod(appDelCls, "handleSwitchAccountForCAAWithMailbox:entryPoint:shouldRetainSession:parentVC:response:loginSource:", (IMP)hook_handleSwitchCAA, (void **)&gOrigHandleSwitchCAA);
    SRLReplaceMethod(appDelCls, "handleLogoutAndLaunchMSplitRegistrationWithMailbox:entryPoint:msplitCreatorNonce:", (IMP)hook_handleLogoutMSplit, (void **)&gOrigHandleLogoutMSplit);
    SRLReplaceMethod(appDelCls, "_logOutDifferentActiveUserBeforeCAAPostLoginWithAuthData:completion:", (IMP)hook_logOutDiffActiveUser, (void **)&gOrigLogOutDiffActiveUser);
    SRLReplaceMethod(appDelCls, "authStorage:willInvalidateAccessToken:", (IMP)hook_willInvalidateToken, (void **)&gOrigWillInvalidateToken);
    SRLReplaceMethod(appDelCls, "authStorage:didInvalidateAccessToken:authStorageAccountType:", (IMP)hook_didInvalidateToken, (void **)&gOrigDidInvalidateToken);
    SRLReplaceMethod(appDelCls, "presentLoginWindowWithReason:", (IMP)hook_presentLoginWindow, (void **)&gOrigPresentLoginWindow);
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

    SRLReplaceMethod(kcCtrlCls, "loadItem:", (IMP)hook_lsLoadItemSync, (void **)&gOrigLSLoadItemSync);
    SRLReplaceMethod(kcCtrlCls, "loadItemWithTargetQueue:onSuccess:onError:", (IMP)hook_lsLoadItemAsync, (void **)&gOrigLSLoadItemAsync);
    SRLReplaceMethod(kcCtrlCls, "saveItem:error:", (IMP)hook_lsSaveItemSync, (void **)&gOrigLSSaveItemSync);
    SRLReplaceMethod(kcCtrlCls, "saveItem:withTargetQueue:onSuccess:onError:", (IMP)hook_lsSaveItemAsync, (void **)&gOrigLSSaveItemAsync);
    SRLReplaceMethod(kcCtrlCls, "updateItem:error:", (IMP)hook_lsUpdateItemSync, (void **)&gOrigLSUpdateItemSync);
    SRLReplaceMethod(kcCtrlCls, "updateItem:withTargetQueue:onSuccess:onError:", (IMP)hook_lsUpdateItemAsync, (void **)&gOrigLSUpdateItemAsync);
    SRLReplaceMethod(kcCtrlCls, "removeItem:", (IMP)hook_lsRemoveItemSync, (void **)&gOrigLSRemoveItemSync);
    SRLReplaceMethod(kcCtrlCls, "removeItemWithTargetQueue:onSuccess:onError:", (IMP)hook_lsRemoveItemAsync, (void **)&gOrigLSRemoveItemAsync);

    Class authSettingsCls = objc_getClass("_TtC14LightSpeedAuth14LSAuthSettings");
    SRLReplaceClassMethod(authSettingsCls, "readStringForKey:defaultValue:", (IMP)hook_lsAuthSettingsRead, (void **)&gOrigLSAuthSettingsRead);
    SRLReplaceClassMethod(authSettingsCls, "writeString:forKey:", (IMP)hook_lsAuthSettingsWrite, (void **)&gOrigLSAuthSettingsWrite);
}

static void SRLInstallFBKeychainHooksLocked(void) {
    Class fbKcCls = objc_getClass("FBKeychainItemController");
    if (!fbKcCls) return;
    gFBKeychainInstalled = YES;

    SRLReplaceMethod(fbKcCls, "loadItem:", (IMP)hook_fbLoadItemSync, (void **)&gOrigFBLoadItemSync);
    SRLReplaceMethod(fbKcCls, "loadItemWithTargetQueue:onSuccess:onError:", (IMP)hook_fbLoadItemAsync, (void **)&gOrigFBLoadItemAsync);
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

    SRLReplaceMethod(storeCls, "resetSessionStore", (IMP)hook_fbResetSessionStore, (void **)&gOrigFBResetSessionStore);
    SRLReplaceMethod(storeCls, "completedLoginWithProfile:userStorageServerKey:httpCookies:actingViewerInfo:delegatePageViewerInfo:underlyingAccountUser:analyticsClaim:", (IMP)hook_fbCompletedLogin, (void **)&gOrigFBCompletedLogin);
    SRLReplaceMethod(storeCls, "completedSwitchProfileWithProfile:userStorageServerKey:httpCookies:actingViewerInfo:delegatePageViewerInfo:underlyingAccountUser:analyticsClaim:didLogin:", (IMP)hook_fbCompletedSwitch, (void **)&gOrigFBCompletedSwitch);

    Class uuidMgrCls = objc_getClass("FBAPISessionLoginUUIDManager");
    SRLReplaceMethod(uuidMgrCls, "doesLoginUUIDMatchUserDefaults:", (IMP)hook_fbDoesUUIDMatch, (void **)&gOrigFBDoesUUIDMatch);
    SRLReplaceMethod(uuidMgrCls, "persistLoginUUIDToUserDefaults:", (IMP)hook_fbPersistUUID, (void **)&gOrigFBPersistUUID);
    SRLReplaceMethod(uuidMgrCls, "clearLoginUUIDFromUserDefaults", (IMP)hook_fbClearUUID, (void **)&gOrigFBClearUUID);

    Class logoutVCCls = objc_getClass("FBLogoutViewController");
    SRLReplaceMethod(logoutVCCls, "initWithAccessToken:logoutReason:logoutSource:session:logoutSuccessfulBlock:", (IMP)hook_fbLogoutVC5, (void **)&gOrigFBLogoutVC5);
    SRLReplaceMethod(logoutVCCls, "initWithAccessToken:logoutReason:logoutSource:session:logoutSuccessfulBlock:targetProfileName:targetProfilePicUrl:", (IMP)hook_fbLogoutVC7, (void **)&gOrigFBLogoutVC7);

    Class loginHelperCls = objc_getClass("FBAppSessionLoginHelper");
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

#endif
static void SRLInstallHooksIfReady(void) {
    os_unfair_lock_lock(&gInstallLock);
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

static void SRLApplyAccent(UIWindow *window) {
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
    // The reference keeps the selection checkmark blue even for Cherry Red.
    self.tableView.tintColor = SRLAccentColor(0);
    self.navigationController.navigationBar.tintColor = SRLAccentColor(0);
    self.tableView.rowHeight = MAX(46, [UIFont preferredFontForTextStyle:UIFontTextStyleBody].lineHeight + 20);
    self.navigationItem.rightBarButtonItem = [[[UIBarButtonItem alloc]
        initWithBarButtonSystemItem:UIBarButtonSystemItemDone target:self action:@selector(closePicker)] autorelease];
    [self.tableView registerClass:[UITableViewCell class] forCellReuseIdentifier:@"accent"];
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
    SRLApplyAccent(self.view.window);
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
static char SRLPinGestureKey;

@interface SRLLocalPins : UITableViewController
@property(nonatomic, copy) NSString *threadKey;
@property(nonatomic, copy) NSString *threadName;
@property(nonatomic, retain) NSMutableArray *pins;
@end

@implementation SRLLocalPins
- (void)dealloc {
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
    self.navigationItem.rightBarButtonItem = [[[UIBarButtonItem alloc]
        initWithBarButtonSystemItem:UIBarButtonSystemItemDone target:self action:@selector(closePins)] autorelease];
    if (self.threadKey && ![[self.pins valueForKey:@"id"] containsObject:self.threadKey])
        self.navigationItem.leftBarButtonItem = [[[UIBarButtonItem alloc]
            initWithBarButtonSystemItem:UIBarButtonSystemItemAdd target:self action:@selector(addPin)] autorelease];
    [self.tableView registerClass:UITableViewCell.class forCellReuseIdentifier:@"pin"];
}

- (void)closePins {
    [self dismissViewControllerAnimated:YES completion:nil];
}

- (void)savePins {
    [[NSUserDefaults standardUserDefaults] setObject:self.pins forKey:SRLPinsKey];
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

static void SRLAttachLocalPicker(UIWindow *window) {
    if ([NSBundle.mainBundle.executablePath.lastPathComponent isEqualToString:@"Facebook"]) {
        SRLAttachAccentPicker(window);
        return;
    }
    if (!window || window.windowLevel != UIWindowLevelNormal || !window.rootViewController ||
        objc_getAssociatedObject(window, &SRLPinGestureKey)) return;
    UILongPressGestureRecognizer *press = [[UILongPressGestureRecognizer alloc]
        initWithTarget:SRLLocalPins.class action:@selector(show:)];
    press.numberOfTouchesRequired = 2;
    press.minimumPressDuration = 0.8;
    press.cancelsTouchesInView = NO;
    [window addGestureRecognizer:press];
    objc_setAssociatedObject(window, &SRLPinGestureKey, press, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    [press release];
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
