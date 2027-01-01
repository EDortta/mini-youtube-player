#import <Foundation/Foundation.h>

/// Servidor HTTP do controle remoto. Só aceita clientes de endereços privados (rede local) e exige,
/// em toda chamada /api/, o segredo que o celular recebe pelo QR code.
@interface RemoteServer : NSObject
/// Arquivos públicos da página: caminho -> @[tipo, NSData]. Não contêm segredo.
@property (nonatomic, copy) NSDictionary<NSString *, NSArray *> *files;
@property (nonatomic, copy) NSDictionary *(^onState)(void);                 // chamados na fila principal
@property (nonatomic, copy) NSArray *(^onList)(void);
@property (nonatomic, copy) NSDictionary *(^onTracks)(void);                // faixas de áudio e legendas
@property (nonatomic, copy) void (^onCommand)(NSString *cmd, id value);
@property (nonatomic, copy) void (^onClient)(void);                         // um celular acabou de ler o QR code
@property (nonatomic, readonly) BOOL running;
@property (nonatomic, readonly) uint16_t port;
- (BOOL)startWithToken:(NSString *)token preferredPort:(uint16_t)port;
- (void)stop;
+ (NSString *)newToken;
/// IPv4 privados deste computador; o da rota principal vem primeiro.
+ (NSArray<NSString *> *)addresses;
+ (BOOL)isLocal:(uint32_t)ipv4HostOrder;
@end
