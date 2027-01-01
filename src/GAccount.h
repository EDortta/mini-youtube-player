#import <Foundation/Foundation.h>
#import "YTList.h"

@interface GEntry : NSObject
@property (nonatomic, copy, readonly) NSString *playlistID, *title;
@end

/// Conta Google opcional, só leitura (youtube.readonly), pelo fluxo oficial "TV e dispositivos de entrada limitada":
/// o usuário autoriza em google.com/device; o app nunca vê a senha. Nada é contatado antes de startLogin.
/// O refresh token fica no chaveiro de login; o access token, só em memória. Blocos na fila principal.
@interface GAccount : NSObject
@property (nonatomic, readonly) BOOL configured;  // há um cliente OAuth importado
@property (nonatomic, readonly) BOOL signedIn;
/// Importa o JSON de cliente OAuth baixado do Google Cloud. Devolve nil ou a mensagem de erro.
- (NSString *)importClient:(NSURL *)file;
- (void)startLogin:(void (^)(NSString *code, NSURL *page))showCode completion:(void (^)(NSString *error))done;
- (void)cancelLogin;
- (void)signOut:(void (^)(void))done;
- (void)library:(void (^)(NSString *name, NSArray<GEntry *> *playlists, NSArray<GEntry *> *channels, NSString *error))done;
- (void)videosIn:(NSString *)playlistID completion:(void (^)(NSArray<YTItem *> *items, NSString *error))done;
@end
