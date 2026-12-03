#import <AppKit/AppKit.h>

NS_ASSUME_NONNULL_BEGIN

/// Добавить кнопку в Control Strip (правая часть Touch Bar).
void TBAddSystemTrayItem(NSTouchBarItem *item);
/// Убрать кнопку из Control Strip.
void TBRemoveSystemTrayItem(NSTouchBarItem *item);
/// Показать/скрыть кнопку с этим идентификатором в Control Strip.
void TBSetControlStripPresence(NSString *identifier, BOOL present);
/// Показывать крестик закрытия слева на нашей панели.
void TBSetShowsCloseBox(BOOL shows);

/// Показать нашу панель поверх любых приложений.
/// hideControlStrip = YES — панель на всю ширину Touch Bar.
void TBPresentSystemModal(NSTouchBar *touchBar, NSString *trayIdentifier, BOOL hideControlStrip);
/// Убрать нашу панель.
void TBDismissSystemModal(NSTouchBar *touchBar);
/// Свернуть нашу панель (останется кнопка в Control Strip).
void TBMinimizeSystemModal(NSTouchBar *touchBar);

NS_ASSUME_NONNULL_END
