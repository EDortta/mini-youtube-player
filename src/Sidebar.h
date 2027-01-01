#import <Cocoa/Cocoa.h>
#import "YTList.h"

/// Coluna de miniaturas (lista ou resultados de pesquisa).
@interface Sidebar : NSScrollView
@property (nonatomic, copy) NSArray<YTItem *> *items;   // trocar zera current
@property (nonatomic) NSInteger current;                // -1 = nenhum
@property (nonatomic, copy) void (^onPick)(NSInteger index);
@property (nonatomic, readonly) NSUInteger thumbnailsShown; // miniaturas já carregadas (autoteste)
@end
