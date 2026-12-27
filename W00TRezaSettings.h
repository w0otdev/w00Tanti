#pragma once

#import <UIKit/UIKit.h>
#import "W00TRezaConfig.h"

// Native-style Reza Settings panel (InsetGrouped) modeled on RGSettingsController.
// Lets the user toggle every Telegram/Reza UI layer independently and inspect hook health.

typedef NS_ENUM(NSInteger, W00TRezaRowKind) {
    W00TRezaRowToggle = 0,
    W00TRezaRowPreset,
    W00TRezaRowAction,
};

@interface W00TRezaSettingsRow : NSObject
@property (nonatomic, copy) NSString *title;
@property (nonatomic, copy) NSString *subtitle;
@property (nonatomic, copy) NSString *symbol;
@property (nonatomic, strong) UIColor *badgeColor;
@property (nonatomic, assign) W00TRezaRowKind kind;
@property (nonatomic, assign) W00TRezaFeatureFlags flag;
@property (nonatomic, assign) NSInteger actionTag;
@end

@implementation W00TRezaSettingsRow
+ (instancetype)toggle:(NSString *)title sub:(NSString *)sub sym:(NSString *)sym
                 color:(UIColor *)color flag:(W00TRezaFeatureFlags)flag {
    W00TRezaSettingsRow *r = [self new];
    r.title = title;
    r.subtitle = sub;
    r.symbol = sym;
    r.badgeColor = color;
    r.kind = W00TRezaRowToggle;
    r.flag = flag;
    return r;
}

+ (instancetype)action:(NSString *)title sub:(NSString *)sub sym:(NSString *)sym
                 color:(UIColor *)color kind:(W00TRezaRowKind)kind tag:(NSInteger)tag {
    W00TRezaSettingsRow *r = [self new];
    r.title = title;
    r.subtitle = sub;
    r.symbol = sym;
    r.badgeColor = color;
    r.kind = kind;
    r.actionTag = tag;
    return r;
}
@end

@interface W00TRezaSettingsController : UITableViewController
@property (nonatomic, strong) NSArray<NSDictionary *> *sections;
@end

@implementation W00TRezaSettingsController

+ (UIImage *)badgeIcon:(NSString *)symbolName color:(UIColor *)bg {
    CGSize size = CGSizeMake(29, 29);
    UIGraphicsImageRenderer *renderer = [[UIGraphicsImageRenderer alloc] initWithSize:size];
    return [renderer imageWithActions:^(UIGraphicsImageRendererContext *ctx) {
        (void)ctx;
        UIBezierPath *path = [UIBezierPath bezierPathWithRoundedRect:CGRectMake(0, 0, 29, 29) cornerRadius:7];
        [(bg ?: W00TRezaHex(0x0088FF, 1.0)) setFill];
        [path fill];
        UIImageSymbolConfiguration *cfg = [UIImageSymbolConfiguration configurationWithPointSize:15
                                                                                          weight:UIImageSymbolWeightSemibold];
        UIImage *sym = [[UIImage systemImageNamed:symbolName withConfiguration:cfg]
                        imageWithTintColor:UIColor.whiteColor renderingMode:UIImageRenderingModeAlwaysOriginal];
        if (sym) {
            CGSize s = sym.size;
            [sym drawInRect:CGRectMake((29 - s.width) * 0.5, (29 - s.height) * 0.5, s.width, s.height)];
        }
    }];
}

+ (NSString *)presetDisplayName:(W00TRezaThemePreset)preset {
    switch (preset) {
        case W00TRezaThemeDayClassic: return @"Day Classic (Xanh lá)";
        case W00TRezaThemeDayBlue:    return @"Day (Xanh dương)";
        case W00TRezaThemeBubbleless: return @"Tối giản (Bubbleless)";
    }
    return @"Day Classic";
}

- (void)buildSections {
    UIColor *blue   = W00TRezaHex(0x0088FF, 1.0);
    UIColor *green  = W00TRezaHex(0x34C759, 1.0);
    UIColor *indigo = W00TRezaHex(0x5856D6, 1.0);
    UIColor *orange = W00TRezaHex(0xFF9500, 1.0);
    UIColor *teal   = W00TRezaHex(0x30B0C7, 1.0);
    UIColor *pink   = W00TRezaHex(0xFF2D55, 1.0);
    UIColor *gray   = W00TRezaHex(0x8E8E93, 1.0);

    self.sections = @[
        @{
            @"title": @"Tổng quan Reza",
            @"footer": @"Bật hoặc tắt nhanh toàn bộ giao diện Reza. Chế độ tối tự động theo iOS (Night: nền đen, bong bóng gradient xanh dương).",
            @"rows": @[
                [W00TRezaSettingsRow toggle:@"Bật giao diện Reza" sub:nil sym:@"sparkles" color:blue flag:W00TRezaEnabled],
                [W00TRezaSettingsRow action:@"Chủ đề sáng" sub:[self.class presetDisplayName:W00TRezaPreset()] sym:@"paintpalette.fill" color:indigo kind:W00TRezaRowPreset tag:1],
                [W00TRezaSettingsRow toggle:@"Bảng màu Reza toàn ứng dụng" sub:@"Accent #0088FF, nền & chữ kiểu Telegram" sym:@"drop.fill" color:teal flag:W00TRezaPalette],
                [W00TRezaSettingsRow toggle:@"Font chữ SF Pro" sub:@"Thay Optimistic / Facebook Sans bằng SF Pro" sym:@"textformat" color:orange flag:W00TRezaFontSFPro],
            ]
        },
        @{
            @"title": @"Bong bóng & Nền đoạn chat",
            @"footer": @"Bo góc 16/8 pt + đuôi cong 5,5 pt ở tin cuối nhóm. Nếu giờ/tích trong bong bóng chạm chữ ở tin rất ngắn, có thể tắt riêng mục đó.",
            @"rows": @[
                [W00TRezaSettingsRow toggle:@"Bong bóng chat Telegram" sub:@"Bo góc 16/8 pt, màu xanh lá / gradient xanh" sym:@"bubble.left.and.bubble.right.fill" color:green flag:W00TRezaBubbles],
                [W00TRezaSettingsRow toggle:@"Đuôi bong bóng" sub:@"Đuôi cong ở tin nhắn cuối cùng mỗi nhóm" sym:@"message.fill" color:green flag:W00TRezaBubbleTail],
                [W00TRezaSettingsRow toggle:@"Giờ & dấu tích trong bong bóng" sub:@"Hiển thị giờ + 1/2 dấu tích ở góc dưới phải" sym:@"checkmark.circle.fill" color:teal flag:W00TRezaInBubbleStatus],
                [W00TRezaSettingsRow toggle:@"Nền chat gradient Reza" sub:@"Gradient 4 màu ngày/đêm cho đoạn chat mặc định" sym:@"photo.fill" color:blue flag:W00TRezaWallpaper],
                [W00TRezaSettingsRow toggle:@"Họa tiết mờ trên nền chat" sub:@"Phủ hoa văn nhẹ lên lớp gradient" sym:@"square.grid.3x3.fill" color:indigo flag:W00TRezaWallpaperPattern],
                [W00TRezaSettingsRow toggle:@"Áp dụng cả chat có theme riêng" sub:@"Ghi đè cả những cuộc trò chuyện đã đổi chủ đề" sym:@"wand.and.stars" color:pink flag:W00TRezaForceThemeOverride],
            ]
        },
        @{
            @"title": @"Danh sách đoạn chat & Header",
            @"footer": @"Đường kẻ 1 px thụt lề 86 pt, avatar tròn, tiêu đề đoạn chat căn giữa và avatar 38 pt ở góc phải.",
            @"rows": @[
                [W00TRezaSettingsRow toggle:@"Danh sách chat kiểu Telegram" sub:@"Chiều cao 76 pt, chữ, chấm online & badge" sym:@"list.bullet.rectangle.fill" color:blue flag:W00TRezaInboxStyle],
                [W00TRezaSettingsRow toggle:@"Đường kẻ ngăn cách mảnh" sub:@"1 px thụt lề trái 86 pt giống Telegram" sym:@"minus" color:gray flag:W00TRezaInboxSeparators],
                [W00TRezaSettingsRow toggle:@"Danh sách gọn (Compact)" sub:@"Thu gọn chiều cao hàng xuống 58 pt giống Reza" sym:@"rectangle.compress.vertical" color:orange flag:W00TRezaInboxCompact],
                [W00TRezaSettingsRow toggle:@"Ẩn khay Tin (Stories / Notes)" sub:@"Danh sách chat sạch hơn giống Telegram" sym:@"eye.slash.fill" color:pink flag:W00TRezaInboxHideTray],
                [W00TRezaSettingsRow toggle:@"Tiêu đề \"Chats\" căn giữa" sub:@"Ẩn chữ logo messenger ở thanh trên Inbox" sym:@"text.aligncenter" color:indigo flag:W00TRezaInboxChatsTitle],
                [W00TRezaSettingsRow toggle:@"Header chat kiểu Telegram" sub:@"Căn giữa tên + trạng thái, đưa avatar sang phải" sym:@"person.crop.circle.fill" color:teal flag:W00TRezaThreadHeader],
            ]
        },
        @{
            @"title": @"Thanh nhập tin & Thanh tab dưới",
            @"footer": @"Thanh tab tự phối hợp với W00TW34K Liquid Glass trên iOS 26 nếu cài song song.",
            @"rows": @[
                [W00TRezaSettingsRow toggle:@"Thanh nhập tin kính tròn" sub:@"Viên thuốc bo tròn 20 pt + nút gửi Telegram" sym:@"paperplane.fill" color:blue flag:W00TRezaComposer],
                [W00TRezaSettingsRow toggle:@"Thanh tab kính nổi" sub:@"Viên thuốc nổi bo tròn kiểu Reza Liquid Glass" sym:@"dock.rectangle" color:indigo flag:W00TRezaTabBar],
                [W00TRezaSettingsRow toggle:@"Thanh tab gọn (52 pt)" sub:@"Giảm chiều cao thanh tab từ 64 pt xuống 52 pt" sym:@"arrow.down.right.and.arrow.up.left" color:orange flag:W00TRezaTabBarCompact],
                [W00TRezaSettingsRow toggle:@"Ẩn chữ dưới icon tab" sub:@"Chỉ hiện biểu tượng trên thanh tab" sym:@"textformat.abc.dottedunderline" color:gray flag:W00TRezaTabBarHideLabels],
            ]
        },
        @{
            @"title": @"Tiện ích & Chẩn đoán",
            @"footer": @"Một số thay đổi về font và chiều cao danh sách chat sẽ áp dụng trọn vẹn hơn khi mở lại cuộc trò chuyện hoặc khởi động lại Messenger.",
            @"rows": @[
                [W00TRezaSettingsRow action:@"Làm mới giao diện ngay" sub:@"Áp dụng lại màu sắc & bố cục hiện tại" sym:@"arrow.clockwise" color:blue kind:W00TRezaRowAction tag:10],
                [W00TRezaSettingsRow action:@"Trạng thái Hook (Chẩn đoán)" sub:[NSString stringWithFormat:@"%d hoạt động · %d bỏ qua", atomic_load(&gRezaHooksOK), atomic_load(&gRezaHooksSkipped)] sym:@"stethoscope" color:green kind:W00TRezaRowAction tag:11],
                [W00TRezaSettingsRow action:@"Khôi phục cài đặt mặc định" sub:nil sym:@"arrow.counterclockwise" color:pink kind:W00TRezaRowAction tag:12],
            ]
        },
    ];
}

- (void)viewDidLoad {
    [super viewDidLoad];
    self.title = @"Reza UI";
    self.navigationItem.rightBarButtonItem =
        [[UIBarButtonItem alloc] initWithBarButtonSystemItem:UIBarButtonSystemItemDone
                                                      target:self action:@selector(closeSelf)];
    [self buildSections];
    [self setupHeader];
}

- (void)setupHeader {
    UIView *header = [[UIView alloc] initWithFrame:CGRectMake(0, 0, MAX(320.0, self.view.bounds.size.width), 104)];
    UIImageView *badge = [[UIImageView alloc] initWithImage:[self.class badgeIcon:@"paperplane.fill"
                                                                            color:W00TRezaHex(0x0088FF, 1.0)]];
    badge.layer.cornerRadius = 14;
    badge.clipsToBounds = YES;
    badge.translatesAutoresizingMaskIntoConstraints = NO;

    UILabel *title = [UILabel new];
    title.text = @"Reza for Messenger";
    title.font = [UIFont systemFontOfSize:20 weight:UIFontWeightBold];
    title.translatesAutoresizingMaskIntoConstraints = NO;

    UILabel *sub = [UILabel new];
    sub.text = [NSString stringWithFormat:@"Telegram iOS Skin · %d/%d hooks OK · Giữ 3 ngón để mở",
                atomic_load(&gRezaHooksOK), atomic_load(&gRezaHooksOK) + atomic_load(&gRezaHooksSkipped)];
    sub.font = [UIFont systemFontOfSize:13 weight:UIFontWeightRegular];
    sub.textColor = UIColor.secondaryLabelColor;
    sub.translatesAutoresizingMaskIntoConstraints = NO;

    [header addSubview:badge];
    [header addSubview:title];
    [header addSubview:sub];
    [NSLayoutConstraint activateConstraints:@[
        [badge.centerXAnchor constraintEqualToAnchor:header.centerXAnchor],
        [badge.topAnchor constraintEqualToAnchor:header.topAnchor constant:8],
        [badge.widthAnchor constraintEqualToConstant:44],
        [badge.heightAnchor constraintEqualToConstant:44],
        [title.centerXAnchor constraintEqualToAnchor:header.centerXAnchor],
        [title.topAnchor constraintEqualToAnchor:badge.bottomAnchor constant:6],
        [sub.centerXAnchor constraintEqualToAnchor:header.centerXAnchor],
        [sub.topAnchor constraintEqualToAnchor:title.bottomAnchor constant:2],
    ]];
    self.tableView.tableHeaderView = header;
}

- (void)closeSelf {
    [self dismissViewControllerAnimated:YES completion:nil];
}

- (NSInteger)numberOfSectionsInTableView:(UITableView *)tableView {
    (void)tableView;
    return (NSInteger)self.sections.count;
}

- (NSInteger)tableView:(UITableView *)tableView numberOfRowsInSection:(NSInteger)section {
    (void)tableView;
    return ((NSArray *)self.sections[(NSUInteger)section][@"rows"]).count;
}

- (NSString *)tableView:(UITableView *)tableView titleForHeaderInSection:(NSInteger)section {
    (void)tableView;
    return self.sections[(NSUInteger)section][@"title"];
}

- (NSString *)tableView:(UITableView *)tableView titleForFooterInSection:(NSInteger)section {
    (void)tableView;
    return self.sections[(NSUInteger)section][@"footer"];
}

- (UITableViewCell *)tableView:(UITableView *)tableView cellForRowAtIndexPath:(NSIndexPath *)indexPath {
    UITableViewCell *cell = [tableView dequeueReusableCellWithIdentifier:@"reza"];
    if (!cell) cell = [[UITableViewCell alloc] initWithStyle:UITableViewCellStyleSubtitle reuseIdentifier:@"reza"];

    W00TRezaSettingsRow *row = self.sections[(NSUInteger)indexPath.section][@"rows"][(NSUInteger)indexPath.row];
    UIListContentConfiguration *cfg = [cell defaultContentConfiguration];
    cfg.text = row.title;
    cfg.secondaryText = row.subtitle;
    cfg.secondaryTextProperties.color = UIColor.secondaryLabelColor;
    cfg.secondaryTextProperties.font = [UIFont systemFontOfSize:12];
    cfg.image = [self.class badgeIcon:row.symbol color:row.badgeColor];
    cell.contentConfiguration = cfg;

    if (row.kind == W00TRezaRowToggle) {
        cell.selectionStyle = UITableViewCellSelectionStyleNone;
        cell.accessoryType = UITableViewCellAccessoryNone;
        UISwitch *sw = [UISwitch new];
        uint32_t f = W00TRezaFlags();
        sw.on = (f & row.flag) != 0;
        sw.enabled = (row.flag == W00TRezaEnabled) || ((f & W00TRezaEnabled) != 0);
        sw.onTintColor = W00TRezaHex(0x34C759, 1.0);
        sw.tag = (NSInteger)row.flag;
        [sw addTarget:self action:@selector(toggleChanged:) forControlEvents:UIControlEventValueChanged];
        cell.accessoryView = sw;
    } else {
        cell.selectionStyle = UITableViewCellSelectionStyleDefault;
        cell.accessoryView = nil;
        cell.accessoryType = UITableViewCellAccessoryDisclosureIndicator;
    }
    return cell;
}

- (void)toggleChanged:(UISwitch *)sender {
    uint32_t flag = (uint32_t)sender.tag;
    uint32_t f = W00TRezaFlags();
    if (sender.isOn) f |= flag;
    else f &= ~flag;
    W00TRezaSaveConfig(f, W00TRezaPreset());
    W00TRezaRefreshAllWindows();
    if (flag == W00TRezaEnabled) [self.tableView reloadData];
}

- (void)tableView:(UITableView *)tableView didSelectRowAtIndexPath:(NSIndexPath *)indexPath {
    [tableView deselectRowAtIndexPath:indexPath animated:YES];
    W00TRezaSettingsRow *row = self.sections[(NSUInteger)indexPath.section][@"rows"][(NSUInteger)indexPath.row];
    if (row.kind == W00TRezaRowPreset) {
        UIAlertController *sheet = [UIAlertController alertControllerWithTitle:@"Chọn chủ đề sáng Reza"
                                                                       message:@"Chế độ tối (Night) tự kích hoạt khi iOS ở Dark Mode."
                                                                preferredStyle:UIAlertControllerStyleActionSheet];
        NSArray<NSNumber *> *presets = @[@(W00TRezaThemeDayClassic), @(W00TRezaThemeDayBlue), @(W00TRezaThemeBubbleless)];
        for (NSNumber *p in presets) {
            W00TRezaThemePreset val = p.integerValue;
            NSString *label = [self.class presetDisplayName:val];
            if (val == W00TRezaPreset()) label = [@"✓ " stringByAppendingString:label];
            [sheet addAction:[UIAlertAction actionWithTitle:label style:UIAlertActionStyleDefault handler:^(UIAlertAction *a) {
                (void)a;
                W00TRezaSaveConfig(W00TRezaFlags(), val);
                W00TRezaRefreshAllWindows();
                [self buildSections];
                [self.tableView reloadData];
            }]];
        }
        [sheet addAction:[UIAlertAction actionWithTitle:@"Hủy" style:UIAlertActionStyleCancel handler:nil]];
        sheet.popoverPresentationController.sourceView = self.view;
        sheet.popoverPresentationController.sourceRect = [tableView rectForRowAtIndexPath:indexPath];
        [self presentViewController:sheet animated:YES completion:nil];
        return;
    }
    if (row.actionTag == 10) {
        W00TRezaRefreshAllWindows();
        self.navigationItem.prompt = @"Đã làm mới giao diện.";
        dispatch_after(dispatch_time(DISPATCH_TIME_NOW, 2 * NSEC_PER_SEC), dispatch_get_main_queue(), ^{
            self.navigationItem.prompt = nil;
        });
    } else if (row.actionTag == 11) {
        NSMutableArray *log = W00TRezaHookLog();
        NSString *body = nil;
        @synchronized (log) { body = [log componentsJoinedByString:@"\n"]; }
        UIAlertController *alert = [UIAlertController alertControllerWithTitle:@"Chẩn đoán Hook W00TReza"
                                                                       message:body.length ? body : @"(Chưa cài hook nào)"
                                                                preferredStyle:UIAlertControllerStyleAlert];
        [alert addAction:[UIAlertAction actionWithTitle:@"Sao chép" style:UIAlertActionStyleDefault handler:^(UIAlertAction *a) {
            (void)a;
            UIPasteboard.generalPasteboard.string = body ?: @"";
        }]];
        [alert addAction:[UIAlertAction actionWithTitle:@"Đóng" style:UIAlertActionStyleCancel handler:nil]];
        [self presentViewController:alert animated:YES completion:nil];
    } else if (row.actionTag == 12) {
        W00TRezaSaveConfig(kW00TRezaDefaultFlags, W00TRezaThemeDayClassic);
        W00TRezaRefreshAllWindows();
        [self buildSections];
        [self.tableView reloadData];
    }
}

+ (void)presentFromWindow:(UIWindow *)window {
    UIViewController *host = window.rootViewController;
    while (host.presentedViewController) host = host.presentedViewController;
    if (!host.viewIfLoaded.window || host.isBeingDismissed || host.isBeingPresented ||
        [host isKindOfClass:UIAlertController.class]) return;
    if ([host isKindOfClass:UINavigationController.class] &&
        [((UINavigationController *)host).topViewController isKindOfClass:self]) return;
    W00TRezaSettingsController *vc = [[self alloc] initWithStyle:UITableViewStyleInsetGrouped];
    UINavigationController *nav = [[UINavigationController alloc] initWithRootViewController:vc];
    [host presentViewController:nav animated:YES completion:nil];
}

@end
