// QPBatteryGlass v0.0.11 — 锁屏底部「电池状态」胶囊液态玻璃背景（去日志精简版）。
//
// 参照 Liquid-state：私有 CABackdropLayer 渲染层 + gaussianBlur 磨砂 + 浅色白 tint
// + 对角高光渐变 + 细描边 mask。压淡本体 effectView 的原生磨砂叠层（保留文字容器），
// 让外挂玻璃层成为可见背景；原生叠层仅在挂载时压淡一次，后续只同步 frame。
// 双向生效：偏好关闭时反挂载并恢复原生叠层；监听 Darwin 通知
// com.mtac.vitreux/preferences.changed 触发 reconcile。
//
// 真机层级（probe 实证）：
//   CSQuickActionsView
//     CSQuickActionsButton  手电/相机  ← 隔离，不碰
//     CSQuickPowerButton   电池胶囊  ← 目标
//       UIVisualEffectView  圆角25 背景容器(_effectView)
//         UILabel 电池状态:xx% / 已断开电源
//
// 隔离闸：只认类名 CSQuickPowerButton；CSQuickActionsButton 绝不匹配。
// 非 ARC，纯 ObjC runtime，不链 Substrate；thin arm64e。异常静默，不写盘。

#import <UIKit/UIKit.h>
#import <QuartzCore/QuartzCore.h>
#import <objc/runtime.h>
#include <CoreFoundation/CoreFoundation.h>
#include <stdlib.h>

#pragma mark - 外观参数（v0.0.3 基线）

static const CGFloat kBlurRadius    = 5.0f;
static const CGFloat kTintAlpha      = 0.12f;
static const CGFloat kCapsuleRadius  = 25.0f;
static const CGFloat kSpecularMin    = 0.22f;
static const CGFloat kSpecularBoost  = 0.40f;
static const CGFloat kBorderWidth    = 0.75f;
static const CGFloat kMinWidth       = 20.0f;
static const CGFloat kMinHeight      = 10.0f;

static const char kGlassTagKey;
static const char kGlassViewKey;
static const char kTintViewKey;
static const char kOrigEffectKey;
static const char kOrigBgKey;
static const char kOrigAlphasKey;   // NSValue(子视图指针) -> NSNumber 原始 alpha
static const char kStrippedVVEKey;  // NSValue(被 Strip 的 VVE 指针)，身份核对用

#pragma mark - 偏好 / 窗口

// 偏好值短时缓存：setText/布局这类高频回调不会每帧重读 CFPreferences；
// 开关切换后最多 0.5s 生效。
static BOOL gEffectsCached = NO;
static CFAbsoluteTime gEffectsAt = 0;
static BOOL EffectsOn(void) {
    @try {
        CFAbsoluteTime now = CFAbsoluteTimeGetCurrent();
        if (now - gEffectsAt < 0.5) return gEffectsCached;
        CFPropertyListRef v = CFPreferencesCopyAppValue(CFSTR("quickActionEffects"),
                                                         CFSTR("com.mtac.vitreux"));
        gEffectsCached = NO;
        if (v && CFGetTypeID(v) == CFBooleanGetTypeID()) {
            gEffectsCached = CFBooleanGetValue((CFBooleanRef)v);
        }
        if (v) CFRelease(v);
        gEffectsAt = now;
        return gEffectsCached;
    } @catch (id e) { return NO; }
}

static NSArray<UIWindow *> *AllWindows(void) {
    NSMutableArray *a = [NSMutableArray array];
    NSMutableSet *seen = [NSMutableSet set];
    @try {
        for (id scene in [UIApplication sharedApplication].connectedScenes) {
            if ([scene respondsToSelector:@selector(windows)]) {
                for (UIWindow *w in [scene performSelector:@selector(windows)]) {
                    if (w && ![seen containsObject:w]) { [seen addObject:w]; [a addObject:w]; }
                }
            }
        }
        for (UIWindow *w in [UIApplication sharedApplication].windows) {
            if (w && ![seen containsObject:w]) { [seen addObject:w]; [a addObject:w]; }
        }
    } @catch (id e) {}
    return a;
}

#pragma mark - 视图定位

static Class gPowerButtonCls = Nil;
static Class PowerButtonClass(void) {
    // 类尚未加载时不取缓存，每次重试；取到非 Nil 后才冻结。
    if (!gPowerButtonCls) gPowerButtonCls = objc_getClass("CSQuickPowerButton");
    return gPowerButtonCls;
}

static BOOL IsBatteryCapsule(UIView *v) {
    if (!v) return NO;
    @try { Class c = PowerButtonClass(); return c && [v class] == c; }
    @catch (id e) { return NO; }
}

static UIView *FindCapsule(UIView *v, int *budget) {
    if (!v || !budget || *budget <= 0) return nil;
    (*budget)--;
    @try {
        if (IsBatteryCapsule(v)) return v;
        for (UIView *s in v.subviews) {
            UIView *r = FindCapsule(s, budget);
            if (r) return r;
        }
    } @catch (id e) {}
    return nil;
}

static UIVisualEffectView *FindBgVVE(UIView *v) {
    @try {
        for (UIView *s in v.subviews)
            if ([s isKindOfClass:[UIVisualEffectView class]]) return (UIVisualEffectView *)s;
    } @catch (id e) {}
    return nil;
}

static CGRect CapsuleGlassFrame(UIView *capsule) {
    @try {
        UIVisualEffectView *vve = FindBgVVE(capsule);
        return vve ? vve.frame : capsule.bounds;
    } @catch (id e) { return capsule.bounds; }
}

static BOOL GeometryReady(CGRect f) {
    return f.size.width > kMinWidth && f.size.height > kMinHeight;
}

// 压淡本体 effectView 的原生磨砂/白色叠层，保留 contentView（文字容器）；
// 原 effect、背景色与每个子视图的原始 alpha 一并留档（连同 VVE 身份），
// 供反挂载时原样恢复——不再一律写 alpha=1.0 覆盖系统原始值。
static void StripNativeEffect(UIVisualEffectView *vve, UIView *capsule) {
    if (!vve) return;
    @try {
        objc_setAssociatedObject(capsule, &kOrigEffectKey, vve.effect,
                                 OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        objc_setAssociatedObject(capsule, &kOrigBgKey, vve.backgroundColor,
                                 OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        objc_setAssociatedObject(capsule, &kStrippedVVEKey,
                                 [NSValue valueWithPointer:(const void *)vve],
                                 OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        vve.effect = nil;
        vve.backgroundColor = [UIColor clearColor];
        Class contentCls = objc_getClass("_UIVisualEffectContentView");
        NSMutableDictionary *alphas = [NSMutableDictionary dictionary];
        for (UIView *s in vve.subviews) {
            if (contentCls && [s class] == contentCls) continue;
            alphas[[NSValue valueWithPointer:(const void *)s]] = @(s.alpha);
            s.alpha = 0.0;
        }
        objc_setAssociatedObject(capsule, &kOrigAlphasKey, alphas,
                                 OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    } @catch (id e) {}
}

#pragma mark - 玻璃视图（CABackdropLayer + 高光描边）

@interface QPGlassView : UIView {
    CAGradientLayer *_specular;
    CALayer         *_specularMask;
    CAGradientLayer *_specularBoost;
    CALayer         *_boostMask;
}
@end

@implementation QPGlassView

+ (Class)layerClass {
    return NSClassFromString(@"CABackdropLayer") ?: [CALayer class];
}

- (instancetype)initWithFrame:(CGRect)frame {
    self = [super initWithFrame:frame];
    if (!self) return nil;
    @try {
        self.userInteractionEnabled = NO;
        self.backgroundColor = [UIColor clearColor];
        self.opaque = NO;
        self.autoresizingMask = UIViewAutoresizingFlexibleWidth |
                                UIViewAutoresizingFlexibleHeight;

        CALayer *layer = self.layer;
        [layer setValue:@NO  forKey:@"layerUsesCoreImageFilters"];
        [layer setValue:@YES forKey:@"windowServerAware"];
        [layer setValue:[NSString stringWithFormat:@"dylv.battglass.p%d.g%u",
                         (int)getpid(), (unsigned)arc4random()] forKey:@"groupName"];
        [layer setValue:@"dylv.liqlite.battglass" forKey:@"groupNamespace"];
        [layer setValue:@YES forKey:@"ignoresScreenClip"];
        [layer setValue:@1.0 forKey:@"scale"];

        [self attachGaussian];
        [self setupSpecular];
    } @catch (NSException *e) {}
    return self;
}

- (void)attachGaussian {
    @try {
        Class filterCls = NSClassFromString(@"CAFilter");
        if (!filterCls) return;
        id blur = nil;
        if ([filterCls respondsToSelector:@selector(filterWithType:)])
            blur = [filterCls performSelector:@selector(filterWithType:) withObject:@"gaussianBlur"];
        if (!blur && [filterCls respondsToSelector:@selector(filterWithName:)])
            blur = [filterCls performSelector:@selector(filterWithName:) withObject:@"gaussianBlur"];
        if (!blur) return;
        [blur setValue:@(kBlurRadius) forKey:@"inputRadius"];
        [blur setValue:@YES forKey:@"inputNormalizeEdges"];
        self.layer.filters = @[blur];
    } @catch (NSException *e) {}
}

// 对角高光渐变层（-45°：右上 → 左下），可选 overlay 叠加。
- (CAGradientLayer *)makeSpecularWithAlpha:(CGFloat)alpha overlay:(BOOL)overlay {
    CAGradientLayer *g = [CAGradientLayer layer];
    g.colors = @[(id)[UIColor colorWithWhite:1.0 alpha:alpha].CGColor,
                 (id)[UIColor clearColor].CGColor,
                 (id)[UIColor colorWithWhite:1.0 alpha:alpha].CGColor];
    g.locations = @[@0.0, @0.5, @1.0];
    g.startPoint = CGPointMake(0.8535, 0.1465);
    g.endPoint   = CGPointMake(0.1465, 0.8535);
    if (overlay) g.compositingFilter = @"overlayBlendMode";
    return g;
}

- (void)setupSpecular {
    @try {
        _specular = [self makeSpecularWithAlpha:kSpecularMin overlay:NO];
        _specularMask = [CALayer layer];
        _specularMask.backgroundColor = [UIColor clearColor].CGColor;
        _specularMask.borderColor = [UIColor blackColor].CGColor;
        _specular.mask = _specularMask;
        [self.layer addSublayer:_specular];

        _specularBoost = [self makeSpecularWithAlpha:kSpecularBoost overlay:YES];
        _boostMask = [CALayer layer];
        _boostMask.backgroundColor = [UIColor clearColor].CGColor;
        _boostMask.borderColor = [UIColor blackColor].CGColor;
        _specularBoost.mask = _boostMask;
        [self.layer addSublayer:_specularBoost];
    } @catch (NSException *e) {}
}

- (void)layoutSubviews {
    [super layoutSubviews];
    @try {
        [CATransaction begin];
        [CATransaction setDisableActions:YES];
        for (CALayer *g in @[_specular, _specularBoost]) g.frame = self.bounds;
        for (CALayer *m in @[_specularMask, _boostMask]) {
            m.frame = self.bounds;
            m.cornerRadius = self.layer.cornerRadius;
            m.borderWidth = kBorderWidth;
        }
        [CATransaction commit];
    } @catch (id e) {}
}

@end

#pragma mark - 注入

static void SyncGlassFrame(UIView *capsule) {
    @try {
        CGRect f = CapsuleGlassFrame(capsule);
        if (!GeometryReady(f)) return;
        QPGlassView *glass = objc_getAssociatedObject(capsule, &kGlassViewKey);
        UIView *tint = objc_getAssociatedObject(capsule, &kTintViewKey);
        if (glass && !CGRectEqualToRect(glass.frame, f)) glass.frame = f;
        if (tint && !CGRectEqualToRect(tint.frame, f)) tint.frame = f;
    } @catch (id e) {}
}

static void AttachGlass(UIView *capsule) {
    if (!capsule) return;
    @try {
        if (objc_getAssociatedObject(capsule, &kGlassTagKey)) {
            // 系统重建了 effectView（身份变化）时新 VVE 未 Strip，原生叠层会与玻璃叠加：补 Strip。
            UIVisualEffectView *vve = FindBgVVE(capsule);
            NSValue *stripped = objc_getAssociatedObject(capsule, &kStrippedVVEKey);
            if (vve && (!stripped || [stripped pointerValue] != (const void *)vve)) {
                StripNativeEffect(vve, capsule);
            }
            SyncGlassFrame(capsule);
            return;
        }

        CGRect frame = CapsuleGlassFrame(capsule);
        if (!GeometryReady(frame)) return; // 未布局完成，由三拍有限兜底扫描重试。

        objc_setAssociatedObject(capsule, &kGlassTagKey,
                                 (__bridge id)kCFBooleanTrue, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        StripNativeEffect(FindBgVVE(capsule), capsule);

        UIView *tint = [[UIView alloc] initWithFrame:frame];
        tint.autoresizingMask = UIViewAutoresizingFlexibleWidth |
                                UIViewAutoresizingFlexibleHeight;
        tint.backgroundColor = [UIColor colorWithWhite:1.0 alpha:kTintAlpha];
        tint.layer.cornerRadius = kCapsuleRadius;
        tint.clipsToBounds = YES;

        QPGlassView *glass = [[QPGlassView alloc] initWithFrame:frame];
        glass.layer.cornerRadius = kCapsuleRadius;
        glass.layer.masksToBounds = YES;

        [capsule insertSubview:tint  atIndex:0];
        [capsule insertSubview:glass atIndex:0];
        objc_setAssociatedObject(capsule, &kGlassViewKey, glass, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        objc_setAssociatedObject(capsule, &kTintViewKey, tint,  OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        [tint release];
        [glass release];
    } @catch (id e) {
        // 置 tag 后中途异常会半挂载（后续只 Sync 不重建）：玻璃没建成则清 tag 允许重试。
        if (!objc_getAssociatedObject(capsule, &kGlassViewKey)) {
            objc_setAssociatedObject(capsule, &kGlassTagKey, nil,
                                     OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        }
    }
}

// 反挂载：移除外挂 tint/玻璃层，恢复原生磨砂叠层，清掉全部关联标记。
static void DetachGlass(UIView *capsule) {
    if (!capsule) return;
    @try {
        if (!objc_getAssociatedObject(capsule, &kGlassTagKey)) return;

        UIView *glass = objc_getAssociatedObject(capsule, &kGlassViewKey);
        UIView *tint  = objc_getAssociatedObject(capsule, &kTintViewKey);
        if (glass) [glass removeFromSuperview];
        if (tint)  [tint removeFromSuperview];

        UIVisualEffectView *vve = FindBgVVE(capsule);
        NSValue *stripped = objc_getAssociatedObject(capsule, &kStrippedVVEKey);
        // 只恢复当初 Strip 的那个 VVE：身份已变说明系统重建过，新 VVE 的
        // effect/alpha 是系统现值，写旧留档反而会覆盖它。
        if (vve && stripped && [stripped pointerValue] == (const void *)vve) {
            UIVisualEffect *origEffect = objc_getAssociatedObject(capsule, &kOrigEffectKey);
            UIColor *origBg = objc_getAssociatedObject(capsule, &kOrigBgKey);
            NSDictionary *alphas = objc_getAssociatedObject(capsule, &kOrigAlphasKey);
            vve.effect = origEffect;
            vve.backgroundColor = origBg;
            for (UIView *s in vve.subviews) {
                NSNumber *orig = alphas[[NSValue valueWithPointer:(const void *)s]];
                if (orig) s.alpha = [orig doubleValue];  // 无留档（Strip 后新增）不动
            }
        }

        objc_setAssociatedObject(capsule, &kGlassTagKey,   nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        objc_setAssociatedObject(capsule, &kGlassViewKey,  nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        objc_setAssociatedObject(capsule, &kTintViewKey,  nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        objc_setAssociatedObject(capsule, &kOrigEffectKey, nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        objc_setAssociatedObject(capsule, &kOrigBgKey,     nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        objc_setAssociatedObject(capsule, &kOrigAlphasKey, nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        objc_setAssociatedObject(capsule, &kStrippedVVEKey, nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    } @catch (id e) {}
}

// 按当前偏好双向 reconcile：开 → 挂载；关 → 反挂载。
static void ReconcileCapsules(void) {
    BOOL on = EffectsOn();
    @try {
        for (UIWindow *w in AllWindows()) {
            if (!w) continue;
            int budget = 2000;
            UIView *capsule = FindCapsule(w, &budget);
            if (!capsule) continue;
            if (on) AttachGlass(capsule);
            else DetachGlass(capsule);
        }
    } @catch (id e) {}
}

// Darwin 偏好变更回调：可能不在主线程，投递主线程再 reconcile；顺带失效偏好缓存。
static void PrefsChangedDarwinObserver(CFNotificationCenterRef center, void *observer,
                                       CFStringRef name, const void *object,
                                       CFDictionaryRef userInfo) {
    gEffectsAt = 0;
    dispatch_async(dispatch_get_main_queue(), ^{ ReconcileCapsules(); });
}

#pragma mark - 方法挂钩

static IMP g_o_didMoveWin = NULL;
static IMP g_o_didMoveSup = NULL;
static IMP g_o_layout     = NULL;

// 钩子只挂 CSQuickPowerButton 自身三方法，不再 hook 全体 UIView：
// SpringBoard 每个视图每次布局都不再进判定。方法若是继承来的
// （UIView / CSQuickActionsButton），用 class_addMethod 在胶囊类上垫一层，
// 不污染父类与手电/相机按钮。
static void CommonHook(id self, SEL _cmd, IMP orig) {
    // orig 先行：系统布局完成后再同步玻璃 frame，不再早一拍。
    if (orig) ((void (*)(id, SEL))orig)(self, _cmd);
    UIView *view = (__bridge UIView *)self;
    @try {
        if (IsBatteryCapsule(view)) {
            if (EffectsOn()) AttachGlass(view);
            else DetachGlass(view);
        }
    }
    @catch (id e) {}
}

static void H_didMoveWin(id s, SEL c) { CommonHook(s, c, g_o_didMoveWin); }
static void H_didMoveSup(id s, SEL c) { CommonHook(s, c, g_o_didMoveSup); }
static void H_layout    (id s, SEL c) { CommonHook(s, c, g_o_layout); }

static BOOL InstallHookOnCapsule(Class cls, SEL sel, IMP hook, IMP *origOut) {
    Method m = class_getInstanceMethod(cls, sel);
    if (!m) return NO;
    IMP cur = method_getImplementation(m);
    if (cur == hook) return YES;   // 已装（重试路径）：保留先前记录的 orig，勿覆盖成钩子自身
    // cls 自身是否定义了该方法
    BOOL own = NO;
    unsigned int count = 0;
    Method *list = class_copyMethodList(cls, &count);
    for (unsigned int i = 0; i < count; i++) {
        if (method_getName(list[i]) == sel) { own = YES; break; }
    }
    if (list) free(list);
    if (own) {
        *origOut = method_setImplementation(m, hook);
        return YES;
    }
    *origOut = cur;   // 继承实现
    return class_addMethod(cls, sel, hook, method_getTypeEncoding(m));
}

static BOOL gHooksInstalled = NO;

// 类未加载时有限重试补装（0.5s 一拍，最多 20 拍），成功才置标志。
static void InstallHooks(int attempt) {
    if (gHooksInstalled) return;
    Class cls = PowerButtonClass();
    BOOL ok = NO;
    if (cls) {
        ok = InstallHookOnCapsule(cls, @selector(didMoveToWindow), (IMP)H_didMoveWin, &g_o_didMoveWin)
          && InstallHookOnCapsule(cls, @selector(didMoveToSuperview), (IMP)H_didMoveSup, &g_o_didMoveSup)
          && InstallHookOnCapsule(cls, @selector(layoutSubviews), (IMP)H_layout, &g_o_layout);
    }
    if (ok) {
        gHooksInstalled = YES;
        ReconcileCapsules();
        return;
    }
    if (attempt < 20) {
        dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.5 * NSEC_PER_SEC)),
                       dispatch_get_main_queue(), ^{ InstallHooks(attempt + 1); });
    }
}

__attribute__((constructor)) static void QPBatteryGlassInit(void) {
    @try {
        dispatch_async(dispatch_get_main_queue(), ^{
            @try {
                CFNotificationCenterAddObserver(CFNotificationCenterGetDarwinNotifyCenter(), NULL,
                    PrefsChangedDarwinObserver, CFSTR("com.mtac.vitreux/preferences.changed"), NULL,
                    CFNotificationSuspensionBehaviorDeliverImmediately);
                InstallHooks(0);
                ReconcileCapsules();
                dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.6 * NSEC_PER_SEC)),
                               dispatch_get_main_queue(), ^{ ReconcileCapsules(); });
                dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(1.6 * NSEC_PER_SEC)),
                               dispatch_get_main_queue(), ^{ ReconcileCapsules(); });
            } @catch (id e) {}
        });
    } @catch (id e) {}
}
