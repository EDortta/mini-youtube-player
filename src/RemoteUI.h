#import <Cocoa/Cocoa.h>
#import "RemoteServer.h"

/// Liga/desliga o controle remoto e mostra o QR code de pareamento. Desligado até o usuário ativar;
/// depois a escolha e o pareamento são lembrados.
@interface RemoteUI : NSObject
@property (nonatomic, readonly) RemoteServer *server;
@property (nonatomic, copy) void (^onChange)(BOOL on);
@property (nonatomic, copy) void (^onStatus)(NSString *text);
- (instancetype)initWithWindow:(NSWindow *)window;
- (void)resume;           // religa se estava ligado na última vez
- (void)show:(id)sender;  // liga, se preciso, e mostra o QR
- (NSString *)link;
@end
