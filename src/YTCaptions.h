#import <Foundation/Foundation.h>

/// Legenda de um vídeo, já interpretada. Estilos do autor são ignorados: vale o estilo escolhido no app.
@interface YTCaptions : NSObject
+ (instancetype)captionsFromJSON:(NSData *)json3;           // nil se não houver nenhum texto
- (NSString *)textAt:(double)seconds;                       // nil quando não há fala
@end
