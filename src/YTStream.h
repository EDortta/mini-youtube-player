#import <Foundation/Foundation.h>

/// Obtém o manifesto HLS de um vídeo e o reduz a uma única variante H.264.
@interface YTStream : NSObject
@property (nonatomic, copy, readonly) NSString *title;
@property (nonatomic, copy, readonly) NSString *master;   // manifesto original
/// O bloco é chamado na fila principal.
+ (void)resolve:(NSString *)videoID completion:(void (^)(YTStream *stream, NSString *error))done;
/// Só a melhor variante avc1 com altura <= maxHeight (ou a menor disponível) e o áudio dela.
+ (NSString *)playlistFromMaster:(NSString *)master maxHeight:(NSInteger)maxHeight;
@end
