#pragma once

// Included by Tweak.m after SRLInstallCheckedMethod. Messenger 591 exposes
// these optional jobs in LightSpeedCore. Workers only read the in-memory mask.
typedef NS_OPTIONS(uint32_t, W00TPerformanceOption) {
    W00TLimitPreviews   = 1u << 0,
    W00TLimitVideo      = 1u << 1,
    W00TLimitSearch     = 1u << 2,
    W00TLimitAI         = 1u << 3,
    W00TNoStoryAutoplay = 1u << 4,
    W00TLimitWarmResume = 1u << 5,
};

static NSString *const W00TPerformanceKey = @"W00TMessengerPerformance_v1";
static _Atomic(uint32_t) W00TPerformanceMask;
static uint32_t W00TAvailableOptions;

static BOOL W00TLimitEnabled(W00TPerformanceOption option) {
    return (atomic_load_explicit(&W00TPerformanceMask, memory_order_relaxed) & option) != 0;
}

static void W00TInstallPerformanceHook(Class cls, const char *name, const char *encoding,
                                       IMP replacement, void **original, W00TPerformanceOption option) {
    if (!replacement) return;
    SRLInstallCheckedMethod(cls, name, encoding, replacement, original);
    if (*original) W00TAvailableOptions |= option;
    else imp_removeBlock(replacement);
}

// Each block holds the previous implementation for just this class and
// selector. Turning off an option forwards subsequent calls immediately.
static void W00TLimitJob(Class cls, const char *name, W00TPerformanceOption option) {
    if (!cls) return;
    SEL selector = sel_registerName(name);
    __block VoidNoArgIMP original = NULL;
    IMP replacement = imp_implementationWithBlock(^(id owner) {
        if (!W00TLimitEnabled(option)) original(owner, selector);
    });
    W00TInstallPerformanceHook(cls, name, "v16@0:8", replacement, (void **)&original, option);
}

// Reject speculative work at the eligibility check, before a player or
// Quicksnap request enters a queue whose owner expects a completion.
static void W00TLimitPlayerPrewarm(void) {
    Class cls = objc_getClass("LSVideoPlayerMonitor");
    if (!cls) return;
    const char *name = "canPrewarmPlayerWithLimit:";
    SEL selector = sel_registerName(name);
    __block BOOL (*original)(id, SEL, int32_t) = NULL;
    IMP replacement = imp_implementationWithBlock(^BOOL(id owner, int32_t limit) {
        return !W00TLimitEnabled(W00TLimitVideo) && original(owner, selector, limit);
    });
    W00TInstallPerformanceHook(cls, name, "B20@0:8i16", replacement, (void **)&original, W00TLimitVideo);
}

static void W00TLimitQuicksnap(Class cls) {
    if (!cls) return;
    const char *name = "_shouldPrefetchViewerInventoryForTrigger:";
    SEL selector = sel_registerName(name);
    __block BOOL (*original)(id, SEL, int64_t) = NULL;
    IMP replacement = imp_implementationWithBlock(^BOOL(id owner, int64_t trigger) {
        return !W00TLimitEnabled(W00TLimitPreviews) && original(owner, selector, trigger);
    });
    W00TInstallPerformanceHook(cls, name, "B24@0:8q16", replacement, (void **)&original, W00TLimitPreviews);
}

static void W00TLimitSmartReplyPrewarm(Class manager) {
    if (!manager) return;
    W00TLimitJob(manager, "prewarm", W00TLimitAI);
    const char *name = "prewarmWithNumberOfReplies:";
    SEL selector = sel_registerName(name);
    __block void (*original)(id, SEL, int64_t) = NULL;
    IMP replacement = imp_implementationWithBlock(^(id owner, int64_t count) {
        if (!W00TLimitEnabled(W00TLimitAI)) original(owner, selector, count);
    });
    W00TInstallPerformanceHook(object_getClass(manager), name, "v24@0:8q16", replacement,
                               (void **)&original, W00TLimitAI);
}

static void W00TLimitTrayAutoplay(Class cls, const char *name) {
    if (!cls) return;
    SEL selector = sel_registerName(name);
    __block BOOL (*original)(id, SEL) = NULL;
    IMP replacement = imp_implementationWithBlock(^BOOL(id owner) {
        return !W00TLimitEnabled(W00TNoStoryAutoplay) && original(owner, selector);
    });
    W00TInstallPerformanceHook(cls, name, "B16@0:8", replacement, (void **)&original, W00TNoStoryAutoplay);
}

// Run on the main queue, outside the image loader and its installation lock.
static void W00TInstallMessengerPerformance(void) {
    if (SRLIsFacebookApp() || !objc_getClass("LSAppDelegate") || !objc_getClass("MSGInboxViewController")) return;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        NSNumber *saved = [NSUserDefaults.standardUserDefaults objectForKey:W00TPerformanceKey];
        uint32_t defaults = W00TLimitPreviews | W00TLimitVideo | W00TLimitSearch | W00TLimitAI;
        atomic_store(&W00TPerformanceMask, [saved isKindOfClass:NSNumber.class] ? saved.unsignedIntValue : defaults);

        // Skip speculative media and tutorial artwork. The list of stories
        // and the user's explicit request to open one have separate paths.
        Class stories = objc_getClass("MSGStoryBucketsDataManager");
        W00TLimitJob(stories, "_warmBucketPreviewMediaIfEnabled", W00TLimitPreviews);
        W00TLimitJob(stories, "prefetchBucketPreviewMedia", W00TLimitPreviews);
        for (NSString *name in @[@"MSGQuicksnapDataManager", @"MSGQuicksnapDataManagerV2"]) {
            Class manager = NSClassFromString(name);
            W00TLimitQuicksnap(manager);
            W00TLimitJob(manager, "_prefetchConsumptionNUXArt", W00TLimitPreviews);
        }

        W00TLimitPlayerPrewarm();
        W00TLimitJob(objc_getClass("FNFPlayerLayerPrewarmPool"), "_scheduleScrollIdlePrewarm", W00TLimitVideo);
        W00TLimitJob(objc_getClass("MSGUniversalSearchController"), "_issueRankingWarmupRequest", W00TLimitSearch);

        Class voice = object_getClass(objc_getClass("_TtC22MAIVoiceEmbodimentView22MAIVoiceEmbodimentView"));
        W00TLimitJob(voice, "prewarm", W00TLimitAI);
        W00TLimitJob(voice, "prewarmAudioBars", W00TLimitAI);
        W00TLimitSmartReplyPrewarm(objc_getClass("_TtC23MSGRAISmartReplyManager23MSGRAISmartReplyManager"));

        // Skipping a refresh on resume can leave older tray entries visible.
        // Keep this independent of thumbnail prefetch and off by default.
        W00TLimitJob(objc_getClass("MSGStoryDataManagerUserScopedPlugin"),
                     "MSGWarmStartStoryDataPrefetch_MSGRunWarmStartJob", W00TLimitWarmResume);
        W00TLimitJob(objc_getClass("MSGQuicksnapDataManagerUserScopedPlugin"),
                     "MSGWarmStartQuicksnapDataPrefetch_MSGRunWarmStartJob", W00TLimitWarmResume);

        // Visible behavior is opt-in and scoped to preview cards in the tray.
        Class tray = objc_getClass("MSGPeopleTabFeedStoriesTrayView");
        W00TLimitTrayAutoplay(tray, "storiesTrayVideoAutoplayEnabled");
        W00TLimitTrayAutoplay(tray, "videoAutoplayEnabled");
        W00TLimitTrayAutoplay(objc_getClass("MSGPeopleTabFeedStoriesTrayController"), "videoAutoplayEnabled");
        W00TLimitJob(objc_getClass("MSGStoryCardVideoAutoPlayDelegate"), "scheduleAutoplayTimer", W00TNoStoryAutoplay);
    });
}

static void W00TAddPerformanceAction(NSMutableArray *items, W00TPerformanceOption option, NSString *title) {
    if (!(W00TAvailableOptions & option)) return;
    UIAction *action = [UIAction actionWithTitle:title image:nil identifier:nil handler:^(UIAction *sender) {
        uint32_t next = atomic_fetch_xor(&W00TPerformanceMask, option) ^ option;
        [NSUserDefaults.standardUserDefaults setObject:@(next) forKey:W00TPerformanceKey];
        sender.state = (next & option) ? UIMenuElementStateOn : UIMenuElementStateOff;
    }];
    if (@available(iOS 16.0, *)) action.attributes |= UIMenuElementAttributesKeepsMenuPresented;
    if (option == W00TLimitWarmResume) action.subtitle = @"Tin và Quicksnap có thể cập nhật chậm hơn.";
    action.state = W00TLimitEnabled(option) ? UIMenuElementStateOn : UIMenuElementStateOff;
    [items addObject:action];
}

static UIBarButtonItem *W00TPerformanceButton(void) {
    if (!W00TAvailableOptions) return nil;
    UIDeferredMenuElement *options = [UIDeferredMenuElement elementWithUncachedProvider:
        ^(void (^completion)(NSArray<UIMenuElement *> *)) {
            NSMutableArray *items = [NSMutableArray array];
            W00TAddPerformanceAction(items, W00TLimitPreviews, @"Hạn chế tải trước Tin và Quicksnap");
            W00TAddPerformanceAction(items, W00TLimitVideo, @"Tắt khởi động sẵn trình phát video");
            W00TAddPerformanceAction(items, W00TLimitSearch, @"Hạn chế tải trước gợi ý tìm kiếm");
            W00TAddPerformanceAction(items, W00TLimitAI, @"Hạn chế tải sẵn tính năng AI");
            W00TAddPerformanceAction(items, W00TLimitWarmResume, @"Bỏ qua tải trước khi mở lại ứng dụng");
            W00TAddPerformanceAction(items, W00TNoStoryAutoplay, @"Tắt tự phát video ở khay Tin");
            completion(items);
        }];
    UIMenu *menu = [UIMenu menuWithTitle:@"Tối ưu Messenger" children:@[options]];
    UIBarButtonItem *button = [[[UIBarButtonItem alloc] initWithImage:[UIImage systemImageNamed:@"leaf"]
                                                               menu:menu] autorelease];
    button.accessibilityLabel = menu.title;
    return button;
}
