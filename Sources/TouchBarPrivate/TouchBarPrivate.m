#import "TouchBarPrivate.h"
#import <dlfcn.h>

// Скрытые методы AppKit. Объявляем их сами, вызываем только после respondsToSelector.
@interface NSTouchBarItem (TBPrivate)
+ (void)addSystemTrayItem:(NSTouchBarItem *)item;
+ (void)removeSystemTrayItem:(NSTouchBarItem *)item;
@end

@interface NSTouchBar (TBPrivate)
+ (void)presentSystemModalTouchBar:(NSTouchBar *)touchBar placement:(long long)placement systemTrayItemIdentifier:(NSString *)identifier;
+ (void)presentSystemModalTouchBar:(NSTouchBar *)touchBar systemTrayItemIdentifier:(NSString *)identifier;
+ (void)presentSystemModalFunctionBar:(NSTouchBar *)touchBar placement:(long long)placement systemTrayItemIdentifier:(NSString *)identifier;
+ (void)presentSystemModalFunctionBar:(NSTouchBar *)touchBar systemTrayItemIdentifier:(NSString *)identifier;
+ (void)dismissSystemModalTouchBar:(NSTouchBar *)touchBar;
+ (void)dismissSystemModalFunctionBar:(NSTouchBar *)touchBar;
+ (void)minimizeSystemModalTouchBar:(NSTouchBar *)touchBar;
+ (void)minimizeSystemModalFunctionBar:(NSTouchBar *)touchBar;
@end

// Функции DFRFoundation грузим через dlsym: приватного фреймворка нет в SDK.
static void *TBDFRHandle(void) {
    static void *handle = NULL;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        handle = dlopen("/System/Library/PrivateFrameworks/DFRFoundation.framework/DFRFoundation", RTLD_LAZY);
        if (!handle) NSLog(@"[TachBar] Не удалось загрузить DFRFoundation: %s", dlerror());
    });
    return handle;
}

static void *TBDFRSymbol(const char *name) {
    void *handle = TBDFRHandle();
    if (!handle) return NULL;
    void *sym = dlsym(handle, name);
    if (!sym) NSLog(@"[TachBar] В DFRFoundation нет %s", name);
    return sym;
}

void TBAddSystemTrayItem(NSTouchBarItem *item) {
    if ([NSTouchBarItem respondsToSelector:@selector(addSystemTrayItem:)]) {
        [NSTouchBarItem addSystemTrayItem:item];
    }
}

void TBRemoveSystemTrayItem(NSTouchBarItem *item) {
    if ([NSTouchBarItem respondsToSelector:@selector(removeSystemTrayItem:)]) {
        [NSTouchBarItem removeSystemTrayItem:item];
    }
}

void TBSetControlStripPresence(NSString *identifier, BOOL present) {
    typedef void (*Fn)(NSString *, BOOL);
    Fn fn = (Fn)TBDFRSymbol("DFRElementSetControlStripPresenceForIdentifier");
    if (fn) fn(identifier, present);
}

void TBSetShowsCloseBox(BOOL shows) {
    typedef void (*Fn)(BOOL);
    Fn fn = (Fn)TBDFRSymbol("DFRSystemModalShowsCloseBoxWhenFrontMost");
    if (fn) fn(shows);
}

void TBPresentSystemModal(NSTouchBar *touchBar, NSString *trayIdentifier, BOOL hideControlStrip) {
    Class cls = [NSTouchBar class];
    if (hideControlStrip) {
        if ([cls respondsToSelector:@selector(presentSystemModalTouchBar:placement:systemTrayItemIdentifier:)]) {
            [NSTouchBar presentSystemModalTouchBar:touchBar placement:1 systemTrayItemIdentifier:trayIdentifier];
            return;
        }
        if ([cls respondsToSelector:@selector(presentSystemModalFunctionBar:placement:systemTrayItemIdentifier:)]) {
            [NSTouchBar presentSystemModalFunctionBar:touchBar placement:1 systemTrayItemIdentifier:trayIdentifier];
            return;
        }
    }
    if ([cls respondsToSelector:@selector(presentSystemModalTouchBar:systemTrayItemIdentifier:)]) {
        [NSTouchBar presentSystemModalTouchBar:touchBar systemTrayItemIdentifier:trayIdentifier];
    } else if ([cls respondsToSelector:@selector(presentSystemModalFunctionBar:systemTrayItemIdentifier:)]) {
        [NSTouchBar presentSystemModalFunctionBar:touchBar systemTrayItemIdentifier:trayIdentifier];
    } else {
        NSLog(@"[TachBar] Эта версия macOS не поддерживает system modal Touch Bar");
    }
}

void TBDismissSystemModal(NSTouchBar *touchBar) {
    Class cls = [NSTouchBar class];
    if ([cls respondsToSelector:@selector(dismissSystemModalTouchBar:)]) {
        [NSTouchBar dismissSystemModalTouchBar:touchBar];
    } else if ([cls respondsToSelector:@selector(dismissSystemModalFunctionBar:)]) {
        [NSTouchBar dismissSystemModalFunctionBar:touchBar];
    }
}

void TBMinimizeSystemModal(NSTouchBar *touchBar) {
    Class cls = [NSTouchBar class];
    if ([cls respondsToSelector:@selector(minimizeSystemModalTouchBar:)]) {
        [NSTouchBar minimizeSystemModalTouchBar:touchBar];
    } else if ([cls respondsToSelector:@selector(minimizeSystemModalFunctionBar:)]) {
        [NSTouchBar minimizeSystemModalFunctionBar:touchBar];
    }
}
