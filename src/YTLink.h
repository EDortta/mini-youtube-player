#import <Foundation/Foundation.h>

/// Referência a um vídeo do YouTube: id + posição inicial em segundos.
@interface YTLink : NSObject
@property (nonatomic, copy, readonly) NSString *videoID;
@property (nonatomic, readonly) NSInteger start;
/// Aceita URL do YouTube em qualquer forma comum, texto que contenha uma, ou só o id.
+ (instancetype)linkFromText:(NSString *)text;
/// seconds <= 0 gera a URL do início.
+ (NSString *)URLStringForID:(NSString *)videoID at:(NSInteger)seconds;
/// "90", "90s", "1m30s", "1h2m3s", "1:30" -> segundos.
+ (NSInteger)secondsFromString:(NSString *)s;
@end
