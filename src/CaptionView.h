#import <Cocoa/Cocoa.h>

/// Texto da legenda sobre o vídeo; ocupa só o espaço do texto e não recebe cliques.
@interface CaptionView : NSView
@property (nonatomic, copy) NSString *text;
/// size 0-3, color 0-3 (branco, amarelo, verde, ciano), back 0-2 (contorno, translúcido, sólido), top 0-1.
@property (nonatomic, copy) NSDictionary<NSString *, NSNumber *> *style;
/// Posiciona dentro da imagem, fora das margens cobertas pelas barras; a letra acompanha a altura da imagem.
- (void)layoutInRect:(NSRect)picture insetBottom:(CGFloat)bottom top:(CGFloat)top;
@end
