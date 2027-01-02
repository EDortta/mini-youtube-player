#import "YTStream.h"
#import "L10n.h"

// Este cliente devolve HLS com H.264 sem exigir execução de JavaScript.
// Se o YouTube deixar de responder, é aqui que se atualiza (ver INNERTUBE_CLIENTS no yt-dlp).
static NSString *const kClientName = @"VISIONOS";
static NSString *const kClientNumber = @"101";
static NSString *const kClientVersion = @"1.02";
static NSString *const kUserAgent = @"Mozilla/5.0 (Macintosh; Intel Mac OS X 15_7_3) AppleWebKit/605.1.15 (KHTML, like Gecko) Version/26.0 Safari/605.1.15";

static NSString *gVisitor; // identificador anônimo fornecido pelo YouTube; só em memória

static id Get(id obj, NSString *key, Class cls) {
    id v = [obj isKindOfClass:NSDictionary.class] ? obj[key] : nil;
    return [v isKindOfClass:cls] ? v : nil;
}

static NSString *Attr(NSString *line, NSString *name) {
    NSString *p = [NSString stringWithFormat:@"[:,]%@=(\"([^\"]*)\"|[^,]*)", name];
    NSRegularExpression *re = [NSRegularExpression regularExpressionWithPattern:p options:0 error:NULL];
    NSTextCheckingResult *m = [re firstMatchInString:line options:0 range:NSMakeRange(0, line.length)];
    if (!m) return nil;
    NSRange r = [m rangeAtIndex:2].location != NSNotFound ? [m rangeAtIndex:2] : [m rangeAtIndex:1];
    return [line substringWithRange:r];
}

static NSString *Base(NSString *language) { return [language componentsSeparatedByString:@"-"].firstObject.lowercaseString; }

@implementation YTTrack
+ (YTTrack *)in:(NSArray<YTTrack *> *)tracks language:(NSString *)language {
    if (!language.length) return nil;
    for (int automatic = 0; automatic < 2; automatic++) for (int exact = 1; exact >= 0; exact--) for (YTTrack *t in tracks)
        if (t.automatic == automatic && (exact ? [t.language isEqualToString:language] : [Base(t.language) isEqualToString:Base(language)])) return t;
    return nil;
}
+ (YTTrack *)in:(NSArray<YTTrack *> *)tracks ID:(NSString *)ID {
    for (YTTrack *t in tracks) if ([t.ID isEqualToString:ID]) return t;
    return nil;
}
@end

@implementation YTStream

// O nome vem como "Português - dubbed", no idioma da própria faixa; aqui vira "português · dublado".
+ (NSArray<YTTrack *> *)audioFromMaster:(NSString *)master {
    NSMutableArray<YTTrack *> *out = [NSMutableArray array];
    NSLocale *here = [NSLocale localeWithLocaleIdentifier:YTLanguage()];
    for (NSString *l in [master componentsSeparatedByCharactersInSet:NSCharacterSet.newlineCharacterSet]) {
        if (![l hasPrefix:@"#EXT-X-MEDIA:"] || ![Attr(l, @"TYPE") isEqualToString:@"AUDIO"]) continue;
        NSString *ID = Attr(l, @"YT-EXT-AUDIO-CONTENT-ID"), *name = Attr(l, @"NAME"), *lang = Attr(l, @"LANGUAGE");
        if (!ID || !lang || [YTTrack in:out ID:ID]) continue;
        NSRange dash = [name rangeOfString:@" - " options:NSBackwardsSearch];
        NSString *kind = dash.location == NSNotFound ? nil : [name substringFromIndex:NSMaxRange(dash)];
        YTTrack *t = [YTTrack new];
        t.ID = ID; t.language = lang; t.original = [kind isEqualToString:@"original"];
        NSString *shown = [here displayNameForKey:NSLocaleIdentifier value:lang] ?: name;
        if (t.original) kind = L(@"original"); else if ([kind hasPrefix:@"dubbed"]) kind = L(@"dubbed");
        t.name = kind ? [NSString stringWithFormat:@"%@ · %@", shown, kind] : shown;
        if (t.original || ([Attr(l, @"DEFAULT") isEqualToString:@"YES"] && ![out.firstObject original])) [out insertObject:t atIndex:0]; else [out addObject:t];
    }
    return out.count > 1 ? out : @[];
}

+ (NSArray<YTTrack *> *)captionsFromPlayer:(id)json {
    NSMutableArray *out = [NSMutableArray array];
    id r = Get(Get(json, @"captions", NSDictionary.class), @"playerCaptionsTracklistRenderer", NSDictionary.class);
    for (id c in Get(r, @"captionTracks", NSArray.class)) {
        NSString *base = Get(c, @"baseUrl", NSString.class), *lang = Get(c, @"languageCode", NSString.class), *ID = Get(c, @"vssId", NSString.class);
        NSURL *u = base ? [NSURL URLWithString:[base stringByAppendingString:@"&fmt=json3"]] : nil;
        if (!lang || !ID || ![u.scheme isEqualToString:@"https"] || ![u.host isEqualToString:@"www.youtube.com"] || [YTTrack in:out ID:ID]) continue;
        id name = Get(c, @"name", NSDictionary.class), run = [Get(name, @"runs", NSArray.class) firstObject];
        YTTrack *t = [YTTrack new];
        t.ID = ID; t.language = lang; t.url = u;
        t.name = Get(run, @"text", NSString.class) ?: Get(name, @"simpleText", NSString.class) ?: lang;
        t.automatic = [Get(c, @"kind", NSString.class) isEqualToString:@"asr"];
        [out addObject:t];
    }
    return out;
}

+ (void)loadCaption:(YTTrack *)track completion:(void (^)(NSData *, NSString *))done {
    NSMutableURLRequest *r = [NSMutableURLRequest requestWithURL:track.url];
    r.timeoutInterval = 20;
    [r setValue:kUserAgent forHTTPHeaderField:@"User-Agent"];
    [self send:r completion:done];
}

+ (NSString *)playlistFromMaster:(NSString *)master maxHeight:(NSInteger)maxHeight audio:(NSString *)audioID {
    NSArray *lines = [master componentsSeparatedByCharactersInSet:NSCharacterSet.newlineCharacterSet];
    NSString *best = nil, *bestURI = nil;
    NSInteger bestH = 0, bestBW = 0;
    for (NSUInteger i = 0; i + 1 < lines.count; i++) {
        NSString *l = lines[i];
        if (![l hasPrefix:@"#EXT-X-STREAM-INF:"] || ![Attr(l, @"CODECS") hasPrefix:@"avc1"]) continue;
        NSInteger h = [[Attr(l, @"RESOLUTION") componentsSeparatedByString:@"x"].lastObject integerValue];
        NSInteger bw = Attr(l, @"BANDWIDTH").integerValue;
        BOOL fits = h <= maxHeight, bestFits = bestH <= maxHeight, better;
        if (!best) better = YES;
        else if (fits != bestFits) better = fits;
        else if (h != bestH) better = fits ? h > bestH : h < bestH;
        else better = bw > bestBW;
        if (better) { best = l; bestURI = lines[i + 1]; bestH = h; bestBW = bw; }
    }
    if (!best) return nil;

    NSMutableArray *out = [NSMutableArray arrayWithObjects:@"#EXTM3U", @"#EXT-X-INDEPENDENT-SEGMENTS", nil];
    NSString *group = Attr(best, @"AUDIO");
    // Uma faixa só: com várias, e nenhuma marcada como padrão, o OS X escolheria a dublagem no idioma do sistema.
    NSArray<YTTrack *> *tracks = [self audioFromMaster:master];
    NSString *want = ([YTTrack in:tracks ID:audioID] ?: tracks.firstObject).ID;
    if (group) for (NSString *l in lines)
        if ([l hasPrefix:@"#EXT-X-MEDIA:"] && [Attr(l, @"TYPE") isEqualToString:@"AUDIO"] && [Attr(l, @"GROUP-ID") isEqualToString:group]
            && (!want || [Attr(l, @"YT-EXT-AUDIO-CONTENT-ID") isEqualToString:want]))
            [out addObject:[l stringByReplacingOccurrencesOfString:@"DEFAULT=NO" withString:@"DEFAULT=YES"]];
    [out addObject:[best stringByReplacingOccurrencesOfString:@",SUBTITLES=\"[^\"]*\"" withString:@""
                                                     options:NSRegularExpressionSearch range:NSMakeRange(0, best.length)]];
    [out addObject:bestURI];
    return [[out componentsJoinedByString:@"\n"] stringByAppendingString:@"\n"];
}

+ (void)send:(NSURLRequest *)req completion:(void (^)(NSData *data, NSString *error))done {
    [[NSURLSession.sharedSession dataTaskWithRequest:req completionHandler:^(NSData *d, NSURLResponse *r, NSError *e) {
        NSInteger code = [r isKindOfClass:NSHTTPURLResponse.class] ? ((NSHTTPURLResponse *)r).statusCode : 0;
        NSString *err = e ? e.localizedDescription : code != 200 ? [NSString stringWithFormat:L(@"YouTube replied HTTP %ld"), (long)code] : nil;
        dispatch_async(dispatch_get_main_queue(), ^{ done(d, err); });
    }] resume];
}

+ (void)resolve:(NSString *)videoID completion:(void (^)(YTStream *, NSString *))done {
    [self resolve:videoID retry:YES completion:done];
}

+ (void)resolve:(NSString *)videoID retry:(BOOL)retry completion:(void (^)(YTStream *, NSString *))done {
    NSMutableDictionary *client = [@{@"clientName": kClientName, @"clientVersion": kClientVersion, @"deviceMake": @"Apple",
        @"deviceModel": @"RealityDevice17,1", @"osName": @"visionOS", @"osVersion": @"26.5.23O471", @"userAgent": kUserAgent,
        @"hl": YTLanguage(), @"gl": YTCountry()} mutableCopy];
    NSMutableURLRequest *req = [NSMutableURLRequest requestWithURL:
        [NSURL URLWithString:@"https://www.youtube.com/youtubei/v1/player?prettyPrint=false"]
        cachePolicy:NSURLRequestReloadIgnoringLocalCacheData timeoutInterval:20];
    if (gVisitor) { client[@"visitorData"] = gVisitor; [req setValue:gVisitor forHTTPHeaderField:@"X-Goog-Visitor-Id"]; }
    req.HTTPMethod = @"POST";
    [req setValue:@"application/json" forHTTPHeaderField:@"Content-Type"];
    [req setValue:kUserAgent forHTTPHeaderField:@"User-Agent"];
    [req setValue:kClientNumber forHTTPHeaderField:@"X-YouTube-Client-Name"];
    [req setValue:kClientVersion forHTTPHeaderField:@"X-YouTube-Client-Version"];
    [req setValue:@"https://www.youtube.com" forHTTPHeaderField:@"Origin"];
    req.HTTPBody = [NSJSONSerialization dataWithJSONObject:@{@"context": @{@"client": client}, @"videoId": videoID,
        @"contentCheckOk": @YES, @"racyCheckOk": @YES} options:0 error:NULL];

    [self send:req completion:^(NSData *data, NSString *error) {
        if (error) { done(nil, error); return; }
        id json = [NSJSONSerialization JSONObjectWithData:data options:0 error:NULL];
        NSString *visitor = Get(Get(json, @"responseContext", NSDictionary.class), @"visitorData", NSString.class);
        NSString *hls = Get(Get(json, @"streamingData", NSDictionary.class), @"hlsManifestUrl", NSString.class);
        if (!hls) {
            // A primeira chamada pode ser recusada por falta do identificador de visitante que ela mesma devolve.
            if (retry && visitor) { gVisitor = visitor; [self resolve:videoID retry:NO completion:done]; return; }
            NSString *reason = Get(Get(json, @"playabilityStatus", NSDictionary.class), @"reason", NSString.class);
            done(nil, reason ?: L(@"YouTube did not provide a compatible format for this video."));
            return;
        }
        if (!gVisitor) gVisitor = visitor;
        NSString *title = Get(Get(json, @"videoDetails", NSDictionary.class), @"title", NSString.class);
        NSMutableURLRequest *m = [NSMutableURLRequest requestWithURL:[NSURL URLWithString:hls]];
        m.timeoutInterval = 20;
        [self send:m completion:^(NSData *md, NSString *merr) {
            NSString *text = merr ? nil : [[NSString alloc] initWithData:md encoding:NSUTF8StringEncoding];
            if (![text hasPrefix:@"#EXTM3U"]) { done(nil, merr ?: L(@"Invalid video manifest.")); return; }
            YTStream *s = [YTStream new];
            s->_title = [title copy] ?: videoID;
            s->_channel = [Get(Get(json, @"videoDetails", NSDictionary.class), @"author", NSString.class) copy] ?: @"";
            s->_master = text;
            s->_audio = [self audioFromMaster:text];
            s->_captions = [self captionsFromPlayer:json];
            done(s, nil);
        }];
    }];
}
@end
