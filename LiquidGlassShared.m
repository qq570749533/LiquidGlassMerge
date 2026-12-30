// LiquidGlassShared 实现 — CABackdropLayer 磨砂 + 对角高光渐变 + 细描边 mask。
#import "LiquidGlassShared.h"
#import <QuartzCore/QuartzCore.h>
#include <stdlib.h>

NSArray<UIWindow *> *LGAllWindows(void) {
    NSMutableArray *a = [NSMutableArray array];
    @try {
        UIApplication *app = [UIApplication sharedApplication];
        for (id scene in app.connectedScenes) {
            if ([scene respondsToSelector:@selector(windows)]) {
                for (UIWindow *w in [scene performSelector:@selector(windows)]) {
                    if (w) [a addObject:w];
                }
            }
        }
        [a addObjectsFromArray:app.windows];
        if ([app respondsToSelector:@selector(_windows)]) {
            NSArray *priv = [app performSelector:@selector(_windows)];
            for (id w in priv) { if (w) [a addObject:w]; }
        }
    } @catch (id e) {}
    NSMutableArray *out = [NSMutableArray arrayWithCapacity:a.count];
    for (id w in a) { // 窗口数个位数，线性去重免 NSValue/NSSet 分配
        if (![out containsObject:w]) [out addObject:w];
    }
    return out;
}

UIColor *LGGlassTintColor(void) {
    static UIColor *tintColor = nil;
    if (!tintColor) tintColor = [[UIColor colorWithWhite:1.0 alpha:kLGTintAlpha] retain];
    return tintColor;
}

@interface LGSharedGlassView () {
    CAGradientLayer *_specular;
    CALayer         *_specularMask;
    CAGradientLayer *_specularBoost;
    CALayer         *_boostMask;
}
@end

@implementation LGSharedGlassView

+ (Class)layerClass {
    static Class backdropCls = Nil;
    if (!backdropCls) backdropCls = NSClassFromString(@"CABackdropLayer") ?: [CALayer class];
    return backdropCls;
}

- (instancetype)initWithFrame:(CGRect)frame
                  groupPrefix:(NSString *)groupPrefix
               groupNamespace:(NSString *)groupNamespace {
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
        [layer setValue:[NSString stringWithFormat:@"%@.p%d.g%u", groupPrefix,
                         (int)getpid(), (unsigned)arc4random()] forKey:@"groupName"];
        [layer setValue:groupNamespace forKey:@"groupNamespace"];
        [layer setValue:@YES forKey:@"ignoresScreenClip"];
        [layer setValue:@1.0 forKey:@"scale"];

        [self attachGaussian];
        [self setupSpecular];
    } @catch (NSException *e) {}
    return self;
}

- (void)attachGaussian {
    @try {
        static Class filterCls = Nil;
        if (!filterCls) filterCls = NSClassFromString(@"CAFilter");
        if (!filterCls) return;
        id blur = nil;
        if ([filterCls respondsToSelector:@selector(filterWithType:)])
            blur = [filterCls performSelector:@selector(filterWithType:) withObject:@"gaussianBlur"];
        if (!blur && [filterCls respondsToSelector:@selector(filterWithName:)])
            blur = [filterCls performSelector:@selector(filterWithName:) withObject:@"gaussianBlur"];
        if (!blur) return;
        [blur setValue:@(kLGBlurRadius) forKey:@"inputRadius"];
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
        _specular = [self makeSpecularWithAlpha:kLGSpecularMin overlay:NO];
        _specularMask = [CALayer layer];
        _specularMask.backgroundColor = [UIColor clearColor].CGColor;
        _specularMask.borderColor = [UIColor blackColor].CGColor;
        _specular.mask = _specularMask;
        [self.layer addSublayer:_specular];

        _specularBoost = [self makeSpecularWithAlpha:kLGSpecularBoost overlay:YES];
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
        CGRect b = self.bounds;
        CGFloat radius = self.layer.cornerRadius;
        [CATransaction begin];
        [CATransaction setDisableActions:YES];
        _specular.frame = b; // 直接赋值，免每次布局建数组
        _specularBoost.frame = b;
        _specularMask.frame = b;
        _specularMask.cornerRadius = radius;
        _specularMask.borderWidth = kLGBorderWidth;
        _boostMask.frame = b;
        _boostMask.cornerRadius = radius;
        _boostMask.borderWidth = kLGBorderWidth;
        [CATransaction commit];
    } @catch (id e) {}
}

@end

// 单一 constructor 入口：顺序初始化两模块（各自内部仍 dispatch 主队列）。
__attribute__((constructor)) static void LiquidGlassMergeInit(void) {
    QPBatteryGlassInit();
    PopupGlassInit();
}
