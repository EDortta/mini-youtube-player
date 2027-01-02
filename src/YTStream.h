#import <Foundation/Foundation.h>

/// Faixa de áudio ou de legenda.
@interface YTTrack : NSObject
@property (nonatomic, copy) NSString *ID, *language, *name;
@property (nonatomic, copy) NSURL *url;         // só legendas
@property (nonatomic) BOOL original;            // áudio: a faixa original do vídeo
@property (nonatomic) BOOL automatic;           // legenda gerada automaticamente
/// Idioma exato ou, na falta, o mesmo idioma de outra região; legendas feitas à mão têm preferência. nil se não houver.
+ (YTTrack *)in:(NSArray<YTTrack *> *)tracks language:(NSString *)language;
+ (YTTrack *)in:(NSArray<YTTrack *> *)tracks ID:(NSString *)ID;
@end

/// Obtém o manifesto HLS de um vídeo e o reduz a uma única variante H.264.
@interface YTStream : NSObject
@property (nonatomic, copy, readonly) NSString *title, *channel;
@property (nonatomic, copy, readonly) NSString *master;   // manifesto original
@property (nonatomic, copy, readonly) NSArray<YTTrack *> *audio;    // vazio quando só há uma faixa
@property (nonatomic, copy, readonly) NSArray<YTTrack *> *captions;
/// O bloco é chamado na fila principal.
+ (void)resolve:(NSString *)videoID completion:(void (^)(YTStream *stream, NSString *error))done;
/// Só a melhor variante avc1 com altura <= maxHeight (ou a menor disponível) e uma faixa de áudio (nil = a original).
+ (NSString *)playlistFromMaster:(NSString *)master maxHeight:(NSInteger)maxHeight audio:(NSString *)audioID;
+ (NSArray<YTTrack *> *)audioFromMaster:(NSString *)master;
+ (NSArray<YTTrack *> *)captionsFromPlayer:(id)json;
+ (void)loadCaption:(YTTrack *)track completion:(void (^)(NSData *json3, NSString *error))done;
@end
