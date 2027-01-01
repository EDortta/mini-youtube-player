#import "YTCaptions.h"

@implementation YTCaptions {
    NSArray<NSDictionary *> *_cues; // s = início, e = fim (segundos), t = texto; em ordem de início
}

+ (instancetype)captionsFromJSON:(NSData *)json3 {
    id j = json3.length ? [NSJSONSerialization JSONObjectWithData:json3 options:0 error:NULL] : nil;
    id events = [j isKindOfClass:NSDictionary.class] ? j[@"events"] : nil;
    if (![events isKindOfClass:NSArray.class]) return nil;
    NSMutableArray *cues = [NSMutableArray array];
    NSMutableCharacterSet *trim = [NSMutableCharacterSet whitespaceAndNewlineCharacterSet];
    [trim addCharactersInString:@"\u200B\uFEFF"];
    for (id e in events) {
        if (![e isKindOfClass:NSDictionary.class] || ![e[@"segs"] isKindOfClass:NSArray.class]) continue;
        id start = e[@"tStartMs"], dur = e[@"dDurationMs"];
        if (![start isKindOfClass:NSNumber.class] || ![dur isKindOfClass:NSNumber.class]) continue;
        NSMutableString *s = [NSMutableString string];
        for (id g in e[@"segs"]) if ([g isKindOfClass:NSDictionary.class] && [g[@"utf8"] isKindOfClass:NSString.class]) [s appendString:g[@"utf8"]];
        [s replaceOccurrencesOfString:@"\u200B" withString:@"" options:0 range:NSMakeRange(0, s.length)];
        NSString *t = [s stringByTrimmingCharactersInSet:trim];
        if (t.length) [cues addObject:@{@"s": @([start doubleValue] / 1000), @"e": @(([start doubleValue] + [dur doubleValue]) / 1000), @"t": t}];
    }
    if (!cues.count) return nil;
    [cues sortWithOptions:NSSortStable usingComparator:^NSComparisonResult(id a, id b) { return [a[@"s"] compare:b[@"s"]]; }];
    YTCaptions *c = [self new];
    c->_cues = cues;
    return c;
}

- (NSString *)textAt:(double)t {
    NSUInteger lo = 0, hi = _cues.count; // primeira que começa depois de t
    while (lo < hi) { NSUInteger m = (lo + hi) / 2; if ([_cues[m][@"s"] doubleValue] <= t) lo = m + 1; else hi = m; }
    // Falas simultâneas aparecem juntas; nas automáticas é isso que mantém a linha anterior na tela.
    NSMutableArray *lines = [NSMutableArray array];
    for (NSUInteger i = lo > 8 ? lo - 8 : 0; i < lo; i++) {
        if ([_cues[i][@"e"] doubleValue] <= t) continue;
        for (NSString *l in [_cues[i][@"t"] componentsSeparatedByCharactersInSet:NSCharacterSet.newlineCharacterSet])
            if (l.length && ![lines containsObject:l]) [lines addObject:l];
    }
    if (lines.count > 4) [lines removeObjectsInRange:NSMakeRange(0, lines.count - 4)];
    return lines.count ? [lines componentsJoinedByString:@"\n"] : nil;
}
@end
