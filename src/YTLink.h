#import <Foundation/Foundation.h>

/// Referência a um vídeo (id + posição inicial em segundos) e/ou a uma lista do YouTube.
@interface YTLink : NSObject
@property (nonatomic, copy, readonly) NSString *videoID; // nil quando a URL é só da lista
@property (nonatomic, copy, readonly) NSString *listID;  // nil quando não há lista
@property (nonatomic, readonly) NSInteger start;
/// Aceita URL do YouTube em qualquer forma comum, texto que contenha uma, ou só o id.
/// Um id solto precisa ter dígito, "-" ou "_", para não confundir com uma palavra pesquisada.
+ (instancetype)linkFromText:(NSString *)text;
/// seconds <= 0 gera a URL do início.
+ (NSString *)URLStringForID:(NSString *)videoID at:(NSInteger)seconds;
/// "90", "90s", "1m30s", "1h2m3s", "1:30" -> segundos.
+ (NSInteger)secondsFromString:(NSString *)s;
@end
