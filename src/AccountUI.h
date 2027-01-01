#import <Cocoa/Cocoa.h>
#import "YTList.h"

/// Menu e diálogos da conta Google. Nenhum contato com a conta antes de o usuário escolher "Entrar".
@interface AccountUI : NSObject
- (instancetype)initWithWindow:(NSWindow *)window;
@property (nonatomic, copy) void (^onStatus)(NSString *text);
@property (nonatomic, copy) void (^onItems)(NSArray<YTItem *> *items);
- (void)showMenuFrom:(NSView *)view;
#ifdef TESTING
- (void)signIn:(id)sender;
- (void)liked:(id)sender;
- (NSMenu *)menu;
- (NSWindow *)sheet;
#endif
@end
