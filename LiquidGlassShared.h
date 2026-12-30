// LiquidGlassShared — 电池胶囊与电源弹窗共用的液态玻璃视图/窗口扫描/外观常量。
// 合并前两份源码各有一份几乎逐字相同的实现，此处只保留一份，group 名参数化。
#import <UIKit/UIKit.h>

static const CGFloat kLGBlurRadius    = 5.0f;
static const CGFloat kLGTintAlpha     = 0.12f;
static const CGFloat kLGSpecularMin   = 0.22f;
static const CGFloat kLGSpecularBoost = 0.40f;
static const CGFloat kLGBorderWidth   = 0.75f;

@interface LGSharedGlassView : UIView
- (instancetype)initWithFrame:(CGRect)frame
                  groupPrefix:(NSString *)groupPrefix
               groupNamespace:(NSString *)groupNamespace;
@end

// 全部窗口（scene + app.windows + 私有 _windows），线性去重。
NSArray<UIWindow *> *LGAllWindows(void);

// 玻璃下垫的浅色 tint，缓存复用。
UIColor *LGGlassTintColor(void);

// 两模块入口，由共享 constructor 顺序调用。
void QPBatteryGlassInit(void);
void PopupGlassInit(void);
