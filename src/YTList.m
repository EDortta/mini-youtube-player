#import "YTList.h"
#import "L10n.h"

// Textos vêm como {"simpleText": "..."} ou {"runs": [{"text": "..."}, ...]}.
static NSString *Text(id o) {
    if (![o isKindOfClass:NSDictionary.class]) return @"";
    if ([o[@"simpleText"] isKindOfClass:NSString.class]) return o[@"simpleText"];
    NSMutableString *s = [NSMutableString string];
    if ([o[@"runs"] isKindOfClass:NSArray.class])
        for (id r in o[@"runs"])
            if ([r isKindOfClass:NSDictionary.class] && [r[@"text"] isKindOfClass:NSString.class]) [s appendString:r[@"text"]];
    return s;
}

@implementation YTItem
- (instancetype)initWithID:(NSString *)videoID title:(NSString *)title channel:(NSString *)channel {
    if ((self = [super init])) { _videoID = [videoID copy]; _title = [title copy] ?: @""; _channel = [channel copy] ?: @""; _length = @""; }
    return self;
}
- (instancetype)initWithRenderer:(NSDictionary *)r {
    if (![r isKindOfClass:NSDictionary.class] || ![r[@"videoId"] isKindOfClass:NSString.class]) return nil;
    if ((self = [super init])) {
        _videoID = [r[@"videoId"] copy];
        _title = [Text(r[@"title"]) copy];
        _channel = [Text(r[@"longBylineText"]) copy];
        _length = [Text(r[@"lengthText"]) copy];
    }
    return self;
}
@end

@implementation YTList

+ (void)collect:(id)o key:(NSString *)key into:(NSMutableArray *)out {
    if ([o isKindOfClass:NSArray.class]) { for (id v in o) [self collect:v key:key into:out]; return; }
    if (![o isKindOfClass:NSDictionary.class]) return;
    if (o[key]) { YTItem *i = [[YTItem alloc] initWithRenderer:o[key]]; if (i) [out addObject:i]; return; }
    for (NSString *k in o) [self collect:o[k] key:key into:out];
}

+ (NSArray<YTItem *> *)itemsIn:(id)json key:(NSString *)renderer {
    NSMutableArray *a = [NSMutableArray array];
    [self collect:json key:renderer into:a];
    return a;
}

+ (void)post:(NSString *)endpoint body:(NSDictionary *)extra key:(NSString *)key empty:(NSString *)empty completion:(void (^)(NSArray<YTItem *> *, NSString *))done {
    NSMutableDictionary *body = [extra mutableCopy];
    body[@"context"] = @{@"client": @{@"clientName": @"WEB", @"clientVersion": @"2.20261210.01.00", @"hl": YTLanguage(), @"gl": YTCountry()}};
    NSString *url = [NSString stringWithFormat:@"https://www.youtube.com/youtubei/v1/%@?prettyPrint=false", endpoint];
    NSMutableURLRequest *req = [NSMutableURLRequest requestWithURL:[NSURL URLWithString:url]
                                                       cachePolicy:NSURLRequestReloadIgnoringLocalCacheData timeoutInterval:20];
    req.HTTPMethod = @"POST";
    [req setValue:@"application/json" forHTTPHeaderField:@"Content-Type"];
    [req setValue:@"https://www.youtube.com" forHTTPHeaderField:@"Origin"];
    req.HTTPBody = [NSJSONSerialization dataWithJSONObject:body options:0 error:NULL];
    [[NSURLSession.sharedSession dataTaskWithRequest:req completionHandler:^(NSData *d, NSURLResponse *r, NSError *e) {
        // A resposta passa de 1 MB: interpretar fora da fila principal para não travar a janela.
        NSInteger code = [r isKindOfClass:NSHTTPURLResponse.class] ? ((NSHTTPURLResponse *)r).statusCode : 0;
        NSArray *items = nil;
        NSString *err = e.localizedDescription;
        if (!err && code != 200) err = [NSString stringWithFormat:L(@"YouTube replied HTTP %ld"), (long)code];
        if (!err) {
            items = [self itemsIn:[NSJSONSerialization JSONObjectWithData:d options:0 error:NULL] key:key];
            if (!items.count) err = empty;
        }
        dispatch_async(dispatch_get_main_queue(), ^{ done(err ? nil : items, err); });
    }] resume];
}

+ (void)playlist:(NSString *)listID around:(NSString *)videoID completion:(void (^)(NSArray<YTItem *> *, NSString *))done {
    NSMutableDictionary *b = [@{@"playlistId": listID} mutableCopy];
    if (videoID) b[@"videoId"] = videoID;
    [self post:@"next" body:b key:@"playlistPanelVideoRenderer" empty:L(@"Empty or private list") completion:done];
}

+ (void)search:(NSString *)query completion:(void (^)(NSArray<YTItem *> *, NSString *))done {
    // params: filtro "somente vídeos"
    [self post:@"search" body:@{@"query": query, @"params": @"EgIQAQ=="} key:@"videoRenderer" empty:L(@"Nothing found") completion:done];
}
@end
