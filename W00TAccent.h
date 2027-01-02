#pragma once

#import <UIKit/UIKit.h>
#import <objc/runtime.h>

// Keep these rows in storage order. Both apps use zero for the default color.
static NSString * const W00TFacebookAccentKey = @"SRLLocalAccent_v1";
static const struct { __unsafe_unretained NSString *name; unsigned rgb; } SRLAccents[] = {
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

static NSURL *W00TPresetsBackupURL(void) {
    NSURL *library = [NSFileManager.defaultManager URLsForDirectory:NSLibraryDirectory
                                                          inDomains:NSUserDomainMask].firstObject;
    return [library URLByAppendingPathComponent:@"W00TPresets.plist"];
}

static void W00TSavePreset(NSString *key, id value) {
    if (!key.length || !value) return;
    NSUserDefaults *defaults = [NSUserDefaults standardUserDefaults];
    [defaults setObject:value forKey:key];
    [defaults synchronize];
    NSURL *url = W00TPresetsBackupURL();
    if (!url) return;
    NSMutableDictionary *dict = [NSMutableDictionary dictionaryWithContentsOfURL:url] ?: [NSMutableDictionary dictionary];
    dict[key] = value;
    NSData *data = [NSPropertyListSerialization dataWithPropertyList:dict
                                                              format:NSPropertyListBinaryFormat_v1_0
                                                             options:0
                                                               error:nil];
    if (data.length) [data writeToURL:url options:NSDataWritingAtomic error:nil];
}

static id W00TRestorePreset(NSString *key) {
    if (!key.length) return nil;
    NSUserDefaults *defaults = [NSUserDefaults standardUserDefaults];
    id val = [defaults objectForKey:key];
    if (val) return val;
    NSDictionary *dict = [NSDictionary dictionaryWithContentsOfURL:W00TPresetsBackupURL()];
    val = dict[key];
    if (val) {
        [defaults setObject:val forKey:key];
        [defaults synchronize];
    }
    return val;
}

static NSInteger W00TAccentRow(NSString *key) {
    id raw = W00TRestorePreset(key);
    NSInteger value = [raw respondsToSelector:@selector(integerValue)] ? [raw integerValue] : 0;
    return value > 0 && value <= SRLAccentCount ? value - 1 : -1;
}

static UIColor *W00TPickerTint(NSInteger row) {
    if (row < 0) return UIColor.systemBlueColor;
    // The white swatch needs a contrasting checkmark and Done button in light mode.
    if (SRLAccents[row].rgb == 0xFFFFFF) return UIColor.labelColor;
    return SRLAccentColor(row);
}

static UITableViewCell *W00TAccentCell(UITableView *tableView, NSIndexPath *path, NSInteger selectedRow) {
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
    cell.accessoryType = row == selectedRow ? UITableViewCellAccessoryCheckmark : UITableViewCellAccessoryNone;
    return cell;
}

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

static BOOL W00TIsAppThemeTouch(UITouch *touch) {
    for (UIView *view = touch.view; view; view = view.superview) {
        if ([view isKindOfClass:UITableViewCell.class] || [view isKindOfClass:UICollectionViewCell.class]) {
            return SRLIsThemeTitle(view.accessibilityLabel) || SRLHasThemeTitle(view);
        }
    }
    return NO;
}

static void W00TPresentAccentPicker(UIGestureRecognizer *gesture, Class pickerClass) {
    UIGestureRecognizerState trigger = [gesture isKindOfClass:UITapGestureRecognizer.class]
        ? UIGestureRecognizerStateRecognized : UIGestureRecognizerStateBegan;
    if (gesture.state != trigger) return;
    UIViewController *host = ((UIWindow *)gesture.view).rootViewController;
    while (host.presentedViewController) host = host.presentedViewController;
    if (!host.viewIfLoaded.window || host.isBeingDismissed || host.isBeingPresented ||
        [host isKindOfClass:UIAlertController.class]) return;
    if ([host isKindOfClass:UINavigationController.class] &&
        [((UINavigationController *)host).topViewController isKindOfClass:pickerClass]) return;
    UITableViewController *picker = [(UITableViewController *)[pickerClass alloc] initWithStyle:UITableViewStyleInsetGrouped];
    UINavigationController *nav = [[UINavigationController alloc] initWithRootViewController:picker];
    [host presentViewController:nav animated:YES completion:nil];
#if !__has_feature(objc_arc)
    [nav release];
    [picker release];
#endif
}

// Selectors have process-wide identity, including when both dylibs are present.
static void W00TApplyFacebookTint(UIView *view, NSInteger row) {
    const void *key = sel_registerName("w00tOriginalFacebookTint");
    UIColor *original = objc_getAssociatedObject(view, key);
    if (row < 0) {
        if (original) {
            view.tintColor = original;
            objc_setAssociatedObject(view, key, nil, OBJC_ASSOCIATION_ASSIGN);
        }
        return;
    }
    UIColor *accent = SRLAccentColor(row);
    if ([view.tintColor isEqual:accent]) return;
    if (!original) objc_setAssociatedObject(view, key, view.tintColor, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    view.tintColor = accent;
}

static void W00TAttachFacebookGestures(UIWindow *window, Class pickerClass) {
    const void *key = sel_registerName("w00tFacebookAccentGesture");
    if (objc_getAssociatedObject(window, key)) return;
    SEL open = sel_registerName("openPicker:");
    UITapGestureRecognizer *tap = [[UITapGestureRecognizer alloc] initWithTarget:pickerClass action:open];
    tap.delegate = (id<UIGestureRecognizerDelegate>)pickerClass;
    tap.cancelsTouchesInView = YES;
    [window addGestureRecognizer:tap];

    UILongPressGestureRecognizer *press = [[UILongPressGestureRecognizer alloc] initWithTarget:pickerClass action:open];
    press.numberOfTouchesRequired = 2;
    press.minimumPressDuration = 0.8;
    press.cancelsTouchesInView = NO;
    [window addGestureRecognizer:press];
    objc_setAssociatedObject(window, key, press, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
#if !__has_feature(objc_arc)
    [tap release];
    [press release];
#endif
}
