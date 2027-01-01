#import "YTLink.h"

static BOOL IsID(NSString *s) {
    return s && [s rangeOfString:@"^[A-Za-z0-9_-]{11}$" options:NSRegularExpressionSearch].location != NSNotFound;
}

static NSDictionary *Params(NSString *query) {
    NSMutableDictionary *d = [NSMutableDictionary dictionary];
    for (NSString *pair in [query componentsSeparatedByString:@"&"]) {
        NSRange eq = [pair rangeOfString:@"="];
        if (eq.location == NSNotFound) continue;
        NSString *k = [pair substringToIndex:eq.location], *v = [pair substringFromIndex:eq.location + 1];
        if (!d[k]) d[k] = v.stringByRemovingPercentEncoding ?: v;
    }
    return d;
}

static BOOL HostIs(NSString *host, NSString *domain) {
    return [host isEqualToString:domain] || [host hasSuffix:[@"." stringByAppendingString:domain]];
}

@implementation YTLink

- (instancetype)initWithID:(NSString *)videoID start:(NSInteger)start {
    if ((self = [super init])) { _videoID = [videoID copy]; _start = MAX(0, start); }
    return self;
}

+ (NSInteger)secondsFromString:(NSString *)s {
    if (!s.length) return 0;
    if ([s rangeOfString:@":"].location != NSNotFound) {
        NSInteger total = 0;
        for (NSString *part in [s componentsSeparatedByString:@":"]) total = total * 60 + part.integerValue;
        return MAX(0, total);
    }
    NSScanner *sc = [NSScanner scannerWithString:s.lowercaseString];
    NSInteger total = 0, n = 0;
    while ([sc scanInteger:&n]) {
        if ([sc scanString:@"h" intoString:NULL]) total += n * 3600;
        else if ([sc scanString:@"m" intoString:NULL]) total += n * 60;
        else { [sc scanString:@"s" intoString:NULL]; total += n; }
    }
    return MAX(0, total);
}

+ (instancetype)linkFromURLString:(NSString *)s depth:(int)depth {
    if (depth > 3) return nil;
    if ([s rangeOfString:@"://"].location == NSNotFound) s = [@"https://" stringByAppendingString:s];
    NSURLComponents *u = [NSURLComponents componentsWithString:s];
    NSString *host = u.host.lowercaseString;
    if (!host) return nil;
    NSDictionary *q = Params(u.percentEncodedQuery);
    BOOL isShort = HostIs(host, @"youtu.be");

    if (isShort || HostIs(host, @"youtube.com") || HostIs(host, @"youtube-nocookie.com")) {
        NSMutableArray *path = [[u.path componentsSeparatedByString:@"/"] mutableCopy];
        [path removeObject:@""];
        NSString *vid = nil;
        if (isShort) vid = path.firstObject;
        else if (IsID(q[@"v"])) vid = q[@"v"];
        else if (path.count >= 2 && [@[@"shorts", @"embed", @"live", @"v", @"e"] containsObject:path[0]]) vid = path[1];
        if (IsID(vid)) {
            NSString *t = q[@"t"] ?: q[@"start"] ?: q[@"time_continue"] ?: Params(u.percentEncodedFragment)[@"t"];
            return [[self alloc] initWithID:vid start:[self secondsFromString:t]];
        }
    }
    // Redirecionadores (google.com/url?q=..., youtube.com/attribution_link?u=...)
    for (NSString *k in @[@"q", @"url", @"u"]) {
        NSString *v = q[k];
        if ([v hasPrefix:@"/"]) v = [@"https://www.youtube.com" stringByAppendingString:v];
        if ([v hasPrefix:@"http"]) {
            YTLink *l = [self linkFromURLString:v depth:depth + 1];
            if (l) return l;
        }
    }
    return nil;
}

+ (instancetype)linkFromText:(NSString *)text {
    text = [text stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceAndNewlineCharacterSet];
    if (!text.length || text.length > 20000) return nil;
    if (IsID(text)) return [[self alloc] initWithID:text start:0];
    NSRegularExpression *re = [NSRegularExpression regularExpressionWithPattern:
        @"(?:https?://|(?:[a-z0-9-]+\\.)*(?:youtube\\.com|youtu\\.be|youtube-nocookie\\.com)/)[^\\s<>\"'\\)\\]]+"
        options:NSRegularExpressionCaseInsensitive error:NULL];
    for (NSTextCheckingResult *m in [re matchesInString:text options:0 range:NSMakeRange(0, text.length)]) {
        YTLink *l = [self linkFromURLString:[text substringWithRange:m.range] depth:0];
        if (l) return l;
    }
    return nil;
}

+ (NSString *)URLStringForID:(NSString *)videoID at:(NSInteger)seconds {
    NSString *base = [@"https://www.youtube.com/watch?v=" stringByAppendingString:videoID];
    return seconds > 0 ? [base stringByAppendingFormat:@"&t=%lds", (long)seconds] : base;
}
@end
