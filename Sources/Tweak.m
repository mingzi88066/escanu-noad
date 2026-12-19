// SPDX-License-Identifier: MIT
// ESCanu 去广告：拦截易视看 (com.lieju.escanu) 的开屏/弹窗广告入口。
#import <UIKit/UIKit.h>
#import <os/log.h>
#import <substrate.h>

static os_log_t NoAdLog(void) {
    static os_log_t log;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        log = os_log_create("com.lieju.escanu.noad", "noad");
    });
    return log;
}

static os_log_t MarkerLog(void) {
    static os_log_t log;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        log = os_log_create(APELIN_PACKAGE_ID, "tweak");
    });
    return log;
}

// 各 hook 的原实现都不再调用；共用一个占位指针。
static IMP g_orig = NULL;

// 直接吞掉调用。返回 0 对 void/BOOL/id 都安全（我们只 hook 返回对象或无返回值的入口）。
static id SwallowImp(id self, SEL _cmd) {
    os_log(NoAdLog(), "blocked %{public}s -[%{public}s %{public}s]",
           APELIN_BUILD_ID,
           class_getName(object_getClass(self)), sel_getName(_cmd));
    return nil;
}

static BOOL HookSelector(Class cls, SEL sel) {
    if (cls == Nil || sel == NULL) return NO;
    BOOL hit = NO;
    Method m = class_getInstanceMethod(cls, sel);
    if (m != NULL) {
        MSHookMessageEx(cls, sel, (IMP)SwallowImp, &g_orig);
        hit = YES;
    }
    Class meta = object_getClass(cls);
    if (meta != Nil && class_getInstanceMethod(meta, sel) != NULL) {
        MSHookMessageEx(meta, sel, (IMP)SwallowImp, &g_orig);
        hit = YES;
    }
    return hit;
}

static int HookClassSelectors(const char *className, const char * const *selectors, int count) {
    Class cls = objc_getClass(className);
    if (cls == Nil) return 0;
    int hit = 0;
    for (int i = 0; i < count; i++) {
        SEL sel = sel_registerName(selectors[i]);
        if (HookSelector(cls, sel)) {
            hit++;
            os_log(NoAdLog(), "hooked %{public}s %{public}s", className, selectors[i]);
        }
    }
    return hit;
}

// 广告管理器入口（开屏广告）
static const char * const kManagerClasses[] = {
    "JASuperADManager",
    "JASuperADBaseManager",
    "JANewLYADManager",
    "JALenovoADManager",
};
static const char * const kManagerSelectors[] = {
    "showSplashViewInViewController:",
    "p_showSplashViewInRootViewController:",
    "showAdInWindow:",
    "showAdInWindow:withBottomView:",
    "showAdInWindow:withBottomView:skipView:",
    "showAdFromRootViewController:",
    "loadSplashAD",
    "loadSplashAD:completion:",
    "loadHotSplashAD",
    "createAndShowSplashView:fromViewController:",
    "createAndShowSplashView:inWindow:",
    "loadAdWithContainerView:showAd:",
    "JASuperADManagerApplicationWillEnterForeground:",
};

// 第三方广告 SDK 的开屏展示入口（兜底）
static const char * const kSDKClasses[] = {
    "CSJSplashAd",
    "GDTSplashAd",
    "KSSplashAdView",
    "BUSplashAd",
    "LYIBGGHXSplashAd",
    "QYSplashController",
};
static const char * const kSDKSelectors[] = {
    "show",
    "startShow",
    "showAd",
    "showInWindow:",
    "presentFromController:",
    "presentFromViewController:",
};

// app 自带广告弹窗视图
static const char * const kAppAdViews[] = {
    "JAADView",
    "JAADLaunchView",
    "JALenovoADPopView",
    "ADViewController",
};

__attribute__((constructor)) static void TweakInitialize(void) {
    // Apelin's confirm_loaded looks for this exact marker and build id under
    // the package id's subsystem. Keep the line, and keep it public.
    os_log(MarkerLog(), "ApelinLoaded %{public}s in %{public}s", APELIN_BUILD_ID, getprogname());

    int total = 0;
    for (unsigned long i = 0; i < sizeof(kManagerClasses) / sizeof(*kManagerClasses); i++) {
        total += HookClassSelectors(kManagerClasses[i], kManagerSelectors,
                                    (int)(sizeof(kManagerSelectors) / sizeof(*kManagerSelectors)));
    }
    for (unsigned long i = 0; i < sizeof(kSDKClasses) / sizeof(*kSDKClasses); i++) {
        total += HookClassSelectors(kSDKClasses[i], kSDKSelectors,
                                    (int)(sizeof(kSDKSelectors) / sizeof(*kSDKSelectors)));
    }
    // app 自带广告视图：只拦"展示"入口，避免吞掉初始化
    for (unsigned long i = 0; i < sizeof(kAppAdViews) / sizeof(*kAppAdViews); i++) {
        total += HookClassSelectors(kAppAdViews[i], (const char * const []){"showInWindow:", "presentFromController:", "presentFromViewController:", "showInView:"}, 4);
    }
    os_log(NoAdLog(), "ESCanuNoAd %{public}s ready, %{public}d hooks installed", APELIN_BUILD_ID, total);
}
