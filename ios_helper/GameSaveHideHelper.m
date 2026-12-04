/*
 * GameSaveHideHelper.dylib
 *
 * 配套辅助动态库（配合 游戏存档工具_2.0.dylib 一起侧载注入）：
 *   1. 在存档工具主弹窗顶部导航栏添加「隐藏」按钮（不覆盖原有关闭按钮）
 *   2. 点击「隐藏」后收起悬浮球并关闭弹窗，弹出简短提示
 *   3. 任意界面「三指双击」切换显示 / 隐藏悬浮球（不拦截游戏双指操作）
 *   4. 隐藏状态持久化保存，重启游戏后依然保持清爽界面
 *
 * 编译（macOS / GitHub Actions macos-latest）：
 *   clang -arch arm64 -isysroot $(xcrun --sdk iphoneos --show-sdk-path) \
 *     -miphoneos-version-min=13.0 -fobjc-arc -dynamiclib \
 *     -install_name @rpath/GameSaveHideHelper.dylib \
 *     -framework UIKit -framework Foundation \
 *     GameSaveHideHelper.m -o GameSaveHideHelper.dylib
 */

#import <Foundation/Foundation.h>
#import <UIKit/UIKit.h>
#import <objc/message.h>
#import <objc/runtime.h>

static NSString *const kHiddenPrefKey = @"GameSaveHideHelper.ballHidden";
static const void *kGestureAttachedKey = &kGestureAttachedKey;
static const void *kHideItemTagKey = &kHideItemTagKey;

static __weak UIButton *gFloatingButton = nil;
static __weak UIViewController *gCurrentMenuVC = nil;
static BOOL gBallHidden = NO;
static BOOL gHooksInstalled = NO;

#pragma mark - 辅助：获取窗口与悬浮球

static UIWindow *GSHActiveWindow(void) {
    UIApplication *app = [UIApplication sharedApplication];
    if (@available(iOS 13.0, *)) {
        for (UIScene *scene in app.connectedScenes) {
            if (![scene isKindOfClass:[UIWindowScene class]]) continue;
            UIWindowScene *ws = (UIWindowScene *)scene;
            if (ws.activationState != UISceneActivationStateForegroundActive) continue;
            for (UIWindow *w in ws.windows) {
                if (w.isKeyWindow && !w.hidden) return w;
            }
            for (UIWindow *w in ws.windows) {
                if (!w.hidden && w.windowLevel == UIWindowLevelNormal) return w;
            }
        }
    }
#pragma clang diagnostic push
#pragma clang diagnostic ignored "-Wdeprecated-declarations"
    if (app.keyWindow) return app.keyWindow;
    return app.windows.firstObject;
#pragma clang diagnostic pop
}

static NSArray<UIWindow *> *GSHAllWindows(void) {
    NSMutableArray<UIWindow *> *result = [NSMutableArray array];
    UIApplication *app = [UIApplication sharedApplication];
    if (@available(iOS 13.0, *)) {
        for (UIScene *scene in app.connectedScenes) {
            if (![scene isKindOfClass:[UIWindowScene class]]) continue;
            for (UIWindow *w in ((UIWindowScene *)scene).windows) {
                if (w && ![result containsObject:w]) [result addObject:w];
            }
        }
    }
#pragma clang diagnostic push
#pragma clang diagnostic ignored "-Wdeprecated-declarations"
    for (UIWindow *w in app.windows) {
        if (w && ![result containsObject:w]) [result addObject:w];
    }
#pragma clang diagnostic pop
    return result;
}

static UIButton *GSHFindFloatingButton(void) {
    if (gFloatingButton) return gFloatingButton;
    // 通过 游戏存档工具_2.0.dylib 的悬浮球管理器单例 [qC6a42F9 qq8b4f2].button 查找
    Class mgrCls = NSClassFromString(@"qC6a42F9");
    if (mgrCls) {
        SEL sharedSel = NSSelectorFromString(@"qq8b4f2");
        SEL btnSel = NSSelectorFromString(@"button");
        if ([mgrCls respondsToSelector:sharedSel]) {
            id mgr = ((id (*)(id, SEL))objc_msgSend)(mgrCls, sharedSel);
            if (mgr && [mgr respondsToSelector:btnSel]) {
                id btn = ((id (*)(id, SEL))objc_msgSend)(mgr, btnSel);
                if ([btn isKindOfClass:[UIButton class]]) {
                    gFloatingButton = (UIButton *)btn;
                    return gFloatingButton;
                }
            }
        }
    }
    return nil;
}

static void GSHApplyHiddenState(void) {
    dispatch_async(dispatch_get_main_queue(), ^{
        UIButton *btn = GSHFindFloatingButton();
        if (!btn) return;
        btn.hidden = gBallHidden;
        btn.userInteractionEnabled = !gBallHidden;
        if (!gBallHidden) {
            btn.alpha = 1.0;
            if (btn.superview) {
                [btn.superview bringSubviewToFront:btn];
            }
        }
    });
}

#pragma mark - 顶部轻量提示条（Toast）

static void GSHShowToast(NSString *message) {
    dispatch_async(dispatch_get_main_queue(), ^{
        UIWindow *win = GSHActiveWindow();
        if (!win) return;

        UILabel *label = [[UILabel alloc] init];
        label.text = message;
        label.textColor = [UIColor whiteColor];
        label.font = [UIFont systemFontOfSize:13.5 weight:UIFontWeightMedium];
        label.textAlignment = NSTextAlignmentCenter;
        label.numberOfLines = 1;

        UIView *pill = [[UIView alloc] init];
        pill.backgroundColor = [[UIColor colorWithRed:0.16 green:0.15 blue:0.13 alpha:1.0] colorWithAlphaComponent:0.88];
        pill.layer.cornerRadius = 18.0;
        pill.layer.masksToBounds = YES;
        pill.userInteractionEnabled = NO;
        pill.alpha = 0.0;
        pill.translatesAutoresizingMaskIntoConstraints = NO;
        label.translatesAutoresizingMaskIntoConstraints = NO;

        [pill addSubview:label];
        [win addSubview:pill];

        CGFloat topOffset = 18.0;
        if (@available(iOS 11.0, *)) {
            topOffset += win.safeAreaInsets.top;
        }

        [NSLayoutConstraint activateConstraints:@[
            [label.leadingAnchor constraintEqualToAnchor:pill.leadingAnchor constant:16.0],
            [label.trailingAnchor constraintEqualToAnchor:pill.trailingAnchor constant:-16.0],
            [label.topAnchor constraintEqualToAnchor:pill.topAnchor constant:9.0],
            [label.bottomAnchor constraintEqualToAnchor:pill.bottomAnchor constant:-9.0],
            [pill.centerXAnchor constraintEqualToAnchor:win.centerXAnchor],
            [pill.topAnchor constraintEqualToAnchor:win.topAnchor constant:topOffset],
            [pill.widthAnchor constraintLessThanOrEqualToAnchor:win.widthAnchor constant:-32.0],
        ]];

        [UIView animateWithDuration:0.20 animations:^{
            pill.alpha = 1.0;
        } completion:^(BOOL finished) {
            (void)finished;
            dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(1.8 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
                [UIView animateWithDuration:0.25 animations:^{
                    pill.alpha = 0.0;
                } completion:^(BOOL done) {
                    (void)done;
                    [pill removeFromSuperview];
                }];
            });
        }];
    });
}

static void GSHSetBallHidden(BOOL hidden, BOOL showToast) {
    gBallHidden = hidden;
    [[NSUserDefaults standardUserDefaults] setBool:hidden forKey:kHiddenPrefKey];
    [[NSUserDefaults standardUserDefaults] synchronize];
    GSHApplyHiddenState();
    if (showToast) {
        if (hidden) {
            GSHShowToast(@"悬浮球已隐藏 · 三指双击屏幕重新呼出");
        } else {
            GSHShowToast(@"悬浮球已显示");
        }
    }
}

#pragma mark - 手势代理与事件分发（三指双击呼出）

@interface GSHGestureController : NSObject <UIGestureRecognizerDelegate>
+ (instancetype)shared;
- (void)attachToAllWindows;
- (void)attachToWindow:(UIWindow *)window;
- (void)handleThreeFingerDoubleTap:(UITapGestureRecognizer *)gr;
- (void)handleHideBarButtonTap:(UIBarButtonItem *)sender;
@end

@implementation GSHGestureController

+ (instancetype)shared {
    static GSHGestureController *inst = nil;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{
        inst = [[GSHGestureController alloc] init];
    });
    return inst;
}

- (void)attachToAllWindows {
    for (UIWindow *w in GSHAllWindows()) {
        [self attachToWindow:w];
    }
}

- (void)attachToWindow:(UIWindow *)window {
    if (!window) return;
    if (objc_getAssociatedObject(window, kGestureAttachedKey)) return;

    UITapGestureRecognizer *tap = [[UITapGestureRecognizer alloc]
        initWithTarget:self
                action:@selector(handleThreeFingerDoubleTap:)];
    tap.numberOfTouchesRequired = 3;
    tap.numberOfTapsRequired = 2;
    tap.cancelsTouchesInView = NO;
    tap.delaysTouchesBegan = NO;
    tap.delaysTouchesEnded = NO;
    tap.delegate = self;

    [window addGestureRecognizer:tap];
    objc_setAssociatedObject(window, kGestureAttachedKey, tap, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
}

- (BOOL)gestureRecognizer:(UIGestureRecognizer *)gestureRecognizer
    shouldRecognizeSimultaneouslyWithGestureRecognizer:(UIGestureRecognizer *)other {
    (void)gestureRecognizer;
    (void)other;
    // 绝不拦截游戏内原有的双指/摇杆/攻击触控
    return YES;
}

- (void)handleThreeFingerDoubleTap:(UITapGestureRecognizer *)gr {
    if (gr.state != UIGestureRecognizerStateEnded) return;
    GSHSetBallHidden(!gBallHidden, YES);
}

- (void)handleHideBarButtonTap:(UIBarButtonItem *)sender {
    (void)sender;
    UIViewController *vc = gCurrentMenuVC;
    GSHSetBallHidden(YES, YES);
    if (vc) {
        UIViewController *presenter = vc.presentingViewController ?: vc.navigationController.presentingViewController;
        if (presenter) {
            [presenter dismissViewControllerAnimated:YES completion:nil];
        } else {
            [vc dismissViewControllerAnimated:YES completion:nil];
        }
    }
}

@end

#pragma mark - Runtime Swizzle（挂钩主弹窗导航栏与悬浮球）

static void (*orig_MenuViewDidLoad)(id, SEL) = NULL;
static void (*orig_SetButton)(id, SEL, UIButton *) = NULL;
static void (*orig_EnsureButton)(id, SEL) = NULL;

static void swizzled_MenuViewDidLoad(UIViewController *self, SEL _cmd) {
    if (orig_MenuViewDidLoad) {
        orig_MenuViewDidLoad(self, _cmd);
    }
    gCurrentMenuVC = self;
    if (!self.navigationItem) return;

    // 防止重复添加
    for (UIBarButtonItem *item in self.navigationItem.leftBarButtonItems) {
        if (objc_getAssociatedObject(item, kHideItemTagKey)) return;
    }
    for (UIBarButtonItem *item in self.navigationItem.rightBarButtonItems) {
        if (objc_getAssociatedObject(item, kHideItemTagKey)) return;
    }

    UIBarButtonItem *hideBtn = [[UIBarButtonItem alloc]
        initWithTitle:@"隐藏"
                style:UIBarButtonItemStylePlain
               target:[GSHGestureController shared]
               action:@selector(handleHideBarButtonTap:)];
    objc_setAssociatedObject(hideBtn, kHideItemTagKey, @YES, OBJC_ASSOCIATION_RETAIN_NONATOMIC);

    if (self.navigationItem.leftBarButtonItem == nil && self.navigationItem.leftBarButtonItems.count == 0) {
        self.navigationItem.leftBarButtonItem = hideBtn;
    } else {
        NSMutableArray<UIBarButtonItem *> *rights = [NSMutableArray array];
        if (self.navigationItem.rightBarButtonItems.count > 0) {
            [rights addObjectsFromArray:self.navigationItem.rightBarButtonItems];
        } else if (self.navigationItem.rightBarButtonItem) {
            [rights addObject:self.navigationItem.rightBarButtonItem];
        }
        [rights addObject:hideBtn];
        self.navigationItem.rightBarButtonItems = rights;
    }
}

static void swizzled_SetButton(id self, SEL _cmd, UIButton *button) {
    if (orig_SetButton) {
        orig_SetButton(self, _cmd, button);
    }
    if ([button isKindOfClass:[UIButton class]]) {
        gFloatingButton = button;
        GSHApplyHiddenState();
    }
}

static void swizzled_EnsureButton(id self, SEL _cmd) {
    if (orig_EnsureButton) {
        orig_EnsureButton(self, _cmd);
    }
    GSHApplyHiddenState();
}

static void GSHInstallHooksIfNeeded(void) {
    if (gHooksInstalled) return;

    Class menuCls = NSClassFromString(@"qB3d80E1");
    Class mgrCls = NSClassFromString(@"qC6a42F9");
    if (!menuCls && !mgrCls) return;

    gHooksInstalled = YES;

    if (menuCls) {
        Method m = class_getInstanceMethod(menuCls, @selector(viewDidLoad));
        if (m) {
            orig_MenuViewDidLoad = (void (*)(id, SEL))method_setImplementation(m, (IMP)swizzled_MenuViewDidLoad);
        }
    }

    if (mgrCls) {
        Method mSet = class_getInstanceMethod(mgrCls, NSSelectorFromString(@"setButton:"));
        if (mSet) {
            orig_SetButton = (void (*)(id, SEL, UIButton *))method_setImplementation(mSet, (IMP)swizzled_SetButton);
        }
        Method mEnsure = class_getInstanceMethod(mgrCls, NSSelectorFromString(@"qr3e7c1"));
        if (mEnsure) {
            orig_EnsureButton = (void (*)(id, SEL))method_setImplementation(mEnsure, (IMP)swizzled_EnsureButton);
        }
    }

    GSHApplyHiddenState();
}

#pragma mark - 入口

__attribute__((constructor))
static void GSHInitialize(void) {
    gBallHidden = [[NSUserDefaults standardUserDefaults] boolForKey:kHiddenPrefKey];

    NSNotificationCenter *nc = [NSNotificationCenter defaultCenter];
    [nc addObserverForName:UIApplicationDidFinishLaunchingNotification
                    object:nil
                     queue:[NSOperationQueue mainQueue]
                usingBlock:^(NSNotification *note) {
                    (void)note;
                    GSHInstallHooksIfNeeded();
                    [[GSHGestureController shared] attachToAllWindows];
                }];

    [nc addObserverForName:UIApplicationDidBecomeActiveNotification
                    object:nil
                     queue:[NSOperationQueue mainQueue]
                usingBlock:^(NSNotification *note) {
                    (void)note;
                    GSHInstallHooksIfNeeded();
                    [[GSHGestureController shared] attachToAllWindows];
                    GSHApplyHiddenState();
                }];

    [nc addObserverForName:UIWindowDidBecomeVisibleNotification
                    object:nil
                     queue:[NSOperationQueue mainQueue]
                usingBlock:^(NSNotification *note) {
                    UIWindow *w = [note.object isKindOfClass:[UIWindow class]] ? (UIWindow *)note.object : nil;
                    if (w) [[GSHGestureController shared] attachToWindow:w];
                    GSHInstallHooksIfNeeded();
                }];

    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.8 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
        GSHInstallHooksIfNeeded();
        [[GSHGestureController shared] attachToAllWindows];
    });
}
