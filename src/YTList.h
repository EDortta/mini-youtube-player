#import <Foundation/Foundation.h>

@interface YTItem : NSObject
@property (nonatomic, copy, readonly) NSString *videoID, *title, *channel, *length;
- (instancetype)initWithID:(NSString *)videoID title:(NSString *)title channel:(NSString *)channel;
@end

/// Vídeos de uma lista ou de uma pesquisa. Blocos chamados na fila principal.
@interface YTList : NSObject
/// videoID pode ser nil (URL só da lista). O YouTube devolve até ~200 itens em torno do vídeo.
+ (void)playlist:(NSString *)listID around:(NSString *)videoID completion:(void (^)(NSArray<YTItem *> *items, NSString *error))done;
+ (void)search:(NSString *)query completion:(void (^)(NSArray<YTItem *> *items, NSString *error))done;
+ (NSArray<YTItem *> *)itemsIn:(id)json key:(NSString *)renderer;
@end
